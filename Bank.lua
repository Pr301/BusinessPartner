local _, ns = ...

-- Moves the items of a recipe list, or the reagents for the shopping list, between the bags and the bank.
--
-- Items are picked up and dropped into a slot, never "used": away from the bank, using an elixir would
-- drink it. The server needs a moment per move, so this runs in passes until everything has moved.
-- Then the game sorts the bags and the bank.

local Container = C_Container
local BAGS, BANK = {}, {}
for bag = Enum.BagIndex.Backpack, Enum.BagIndex.ReagentBag do table.insert(BAGS, bag) end
for bag = Enum.BagIndex.CharacterBankTab_1, Enum.BagIndex.CharacterBankTab_9 do table.insert(BANK, bag) end

local PASS_DELAY, MAX_IDLE_PASSES = 0.2, 15 -- gives up after 3 seconds without any item moving
local SORT_TIME = 2 -- no moving while the game sorts

local atBank = false
-- While moving: { keep, rank, from, to, start, left, idle }
--   keep: item ID -> how many stay where they are
--   rank: item ID -> its place on the list; lower ones go first
local job
local sorting = false

function ns.IsBankOpen() return atBank and C_Bank.CanViewBank(Enum.BankType.Character) end
function ns.IsMovingItems() return job ~= nil or sorting end

local function IsAnyItemLocked()
  for _, bags in ipairs({ BAGS, BANK }) do
    for _, bag in ipairs(bags) do
      for slot = 1, Container.GetContainerNumSlots(bag) do
        local info = Container.GetContainerItemInfo(bag, slot)
        if info and info.isLocked then return true end
      end
    end
  end
  return false
end

-- The same as the game's own cleanup buttons, so it follows the player's cleanup settings.
local function SortBagsAndBank()
  sorting = true
  local triesLeft = MAX_IDLE_PASSES
  local function Sort()
    triesLeft = triesLeft - 1
    local isLocked = IsAnyItemLocked() -- the last moves haven't landed yet
    if isLocked and triesLeft > 0 then return C_Timer.After(PASS_DELAY, Sort) end
    if not isLocked and not InCombatLockdown() then
      Container.SortBags()
      if ns.IsBankOpen() then Container.SortBank(Enum.BankType.Character) end
    end
    C_Timer.After(SORT_TIME, function()
      sorting = false
      ns.Refresh()
    end)
  end
  C_Timer.After(PASS_DELAY, Sort)
end

local function Finish(problem)
  local moved = job.start - job.left
  job = nil
  ClearCursor()
  ns.Print((moved == 1 and "Moved 1 item." or "Moved " .. moved .. " items.") .. (problem and " " .. problem or ""))
  SortBagsAndBank()
  ns.Refresh()
end

-- All stacks of the ranked items, and the total count of each. They're in list order, so the first ones go
-- first if there's little room. Of one item the smallest stacks come first, so few have to be split.
local function FindStacks(bags, rank)
  local stacks, counts = {}, {}
  for itemID in pairs(rank) do counts[itemID] = 0 end
  for _, bag in ipairs(bags) do
    for slot = 1, Container.GetContainerNumSlots(bag) do
      local info = Container.GetContainerItemInfo(bag, slot)
      if info and rank[info.itemID] then
        table.insert(stacks, { bag = bag, slot = slot, item = info.itemID, count = info.stackCount,
          locked = info.isLocked })
        counts[info.itemID] = counts[info.itemID] + info.stackCount
      end
    end
  end
  table.sort(stacks, function(a, b)
    if a.item ~= b.item then return rank[a.item] < rank[b.item] end
    if a.count ~= b.count then return a.count < b.count end
    if a.bag ~= b.bag then return a.bag < b.bag end
    return a.slot < b.slot
  end)
  return stacks, counts
end

-- Bags for one kind of item, such as quivers and reagent bags, are left alone.
local function FindEmptySlots(bags)
  local slots = {}
  for _, bag in ipairs(bags) do
    local free, family = Container.GetContainerNumFreeSlots(bag)
    if free > 0 and (family or 0) <= 0 and bag ~= Enum.BagIndex.ReagentBag then
      for _, slot in ipairs(Container.GetContainerFreeSlots(bag)) do table.insert(slots, { bag = bag, slot = slot }) end
    end
  end
  return slots
end

-- Tops up a stack that has room, or takes an empty slot. Each target is used once per pass.
-- Also returns how many fit there.
local function TakeTarget(stack, partial, empty)
  local size = C_Item.GetItemMaxStackSizeByID(stack.item) or 1
  for i, target in ipairs(partial) do
    if target.item == stack.item and not target.locked and target.count < size then
      table.remove(partial, i)
      return target, size - target.count
    end
  end
  return table.remove(empty, 1), size
end

local function Pass()
  if not job then return end
  if not ns.IsBankOpen() then return Finish("The bank was closed.") end
  if InCombatLockdown() then return Finish("Stopped because you're in combat.") end

  local stacks, surplus = FindStacks(job.from, job.rank)
  local left = 0
  for itemID, count in pairs(surplus) do
    surplus[itemID] = math.max(0, count - job.keep[itemID])
    left = left + surplus[itemID]
  end
  job.idle = left < job.left and 0 or job.idle + 1
  job.left = left
  if left == 0 then return Finish() end

  -- Until earlier moves have landed, their target slots still look empty. Wait, so none is used twice.
  local inTransit = false
  for _, stack in ipairs(stacks) do inTransit = inTransit or stack.locked end
  if not inTransit then
    local partial, empty = FindStacks(job.to, job.rank), FindEmptySlots(job.to)
    local anyTarget = false
    for _, stack in ipairs(stacks) do
      local target, room
      if surplus[stack.item] > 0 then target, room = TakeTarget(stack, partial, empty) end
      if target then
        anyTarget = true
        ClearCursor()
        if surplus[stack.item] >= stack.count then
          Container.PickupContainerItem(stack.bag, stack.slot) -- what doesn't fit stays behind
        else
          Container.SplitContainerItem(stack.bag, stack.slot, math.min(surplus[stack.item], room))
        end
        Container.PickupContainerItem(target.bag, target.slot)
        surplus[stack.item] = surplus[stack.item] - math.min(stack.count, surplus[stack.item])
      end
    end
    if not anyTarget then return Finish(job.to == BAGS and "Your bags are full." or "Your bank is full.") end
  end

  if job.idle >= MAX_IDLE_PASSES then return Finish("The rest couldn't be moved.") end
  C_Timer.After(PASS_DELAY, Pass)
end

-- For each of the list's items: how many to move at most (math.huge for the whole stock), and its rank.
local function ReadList(list, toBank)
  local wanted, rank = {}, {}
  -- Moving the keep list to the bank means moving everything beyond what's kept.
  local isSurplus = toBank and ns.IsKeepList(list)
  for i, id in ipairs(list.recipes) do
    local item = ns.ItemOf(id)
    if item then
      local n = (isSurplus or ns.MovesWholeStock(list, id)) and math.huge or ns.Target(list, id)
      wanted[item] = math.max(wanted[item] or 0, n)
      rank[item] = rank[item] or i
    end
  end
  return wanted, rank
end

-- moves: item ID -> how many to move, at most what's there. available: item ID -> how many that is.
local function StartMoving(moves, available, rank, toBank)
  local keep, total = {}, 0
  for itemID, n in pairs(moves) do
    keep[itemID] = available[itemID] - n
    total = total + n
  end
  job = { keep = keep, rank = rank, from = toBank and BAGS or BANK, to = toBank and BANK or BAGS,
    start = total, left = total, idle = 0 }
  Pass()
  ns.Refresh()
end

-- Moves the list's items. Those set to move the whole stock move completely. Of the others, the bags are
-- filled up to the target, and at most the target quantity goes to the bank. What's on the keep list
-- never goes to the bank.
function ns.MoveListItems(list, toBank)
  if ns.IsMovingItems() or not ns.IsBankOpen() then return end
  local from, to = toBank and BAGS or BANK, toBank and BANK or BAGS
  local wanted, rank = ReadList(list, toBank)
  local keepInBags = ns.KeepCounts()
  local _, available = FindStacks(from, rank)
  local _, present = FindStacks(to, rank)

  local moves, total, anyAvailable = {}, 0, false
  for itemID, n in pairs(wanted) do
    local movable = available[itemID]
    if toBank then
      movable = math.max(0, movable - (keepInBags[itemID] or 0))
    else
      n = math.max(0, n - present[itemID])
    end
    moves[itemID] = math.min(movable, n)
    total = total + moves[itemID]
    anyAvailable = anyAvailable or available[itemID] > 0
  end
  if total == 0 then
    local text = not anyAvailable and "Nothing from %s is in your " .. (toBank and "bags." or "bank.")
      or toBank and "Your bags only have what you want to keep there from %s."
      or "Your bags already have what %s needs."
    return ns.Print(text:format(list.name))
  end
  StartMoving(moves, available, rank, toBank)
end

-- Fills the bags up with the reagents for everything on the shopping list, as far as the bank has them.
function ns.FetchReagents()
  if ns.IsMovingItems() or not ns.IsBankOpen() then return end
  local moves, rank = ns.ReagentsToFetch()
  local _, available = FindStacks(BANK, rank)
  for itemID, n in pairs(moves) do moves[itemID] = math.min(n, available[itemID]) end
  StartMoving(moves, available, rank, false)
end

ns.On("BANKFRAME_OPENED", function()
  atBank = true
  ns.Refresh()
end)
ns.On("BANKFRAME_CLOSED", function()
  atBank = false
  ns.Refresh()
end)
