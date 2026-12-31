local _, ns = ...

-- Moves the items of a recipe list between the bags and the bank.
--
-- Items are picked up and dropped into a slot, never "used": away from the bank, using an elixir would
-- drink it. The server needs a moment per move, so this runs in passes until everything has moved.

local Container = C_Container
local BAGS, BANK = {}, {}
for bag = Enum.BagIndex.Backpack, Enum.BagIndex.ReagentBag do table.insert(BAGS, bag) end
for bag = Enum.BagIndex.CharacterBankTab_1, Enum.BagIndex.CharacterBankTab_9 do table.insert(BANK, bag) end

local PASS_DELAY, MAX_IDLE_PASSES = 0.2, 15 -- gives up after 3 seconds without any item moving

local atBank = false
local job -- { items, from, to, start, left, idle } while moving

function ns.IsBankOpen() return atBank and C_Bank.CanViewBank(Enum.BankType.Character) end
function ns.IsMovingItems() return job ~= nil end

local function Finish(problem)
  local moved = job.start - job.left
  job = nil
  ClearCursor()
  ns.Print((moved == 1 and "Moved 1 item." or "Moved " .. moved .. " items.") .. (problem and " " .. problem or ""))
  ns.Refresh()
end

-- All stacks of the job's items in the given bags, and how many items that is.
local function FindStacks(bags)
  local stacks, total = {}, 0
  for _, bag in ipairs(bags) do
    for slot = 1, Container.GetContainerNumSlots(bag) do
      local info = Container.GetContainerItemInfo(bag, slot)
      if info and job.items[info.itemID] then
        table.insert(stacks, { bag = bag, slot = slot, item = info.itemID, count = info.stackCount,
          locked = info.isLocked })
        total = total + info.stackCount
      end
    end
  end
  return stacks, total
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
local function TakeTarget(stack, partial, empty)
  local size = C_Item.GetItemMaxStackSizeByID(stack.item) or 1
  for i, target in ipairs(partial) do
    if target.item == stack.item and not target.locked and target.count < size then
      return table.remove(partial, i)
    end
  end
  return table.remove(empty, 1)
end

local function Pass()
  if not job then return end
  if not ns.IsBankOpen() then return Finish("The bank was closed.") end
  if InCombatLockdown() then return Finish("Stopped because you're in combat.") end

  local stacks, left = FindStacks(job.from)
  job.idle = left < job.left and 0 or job.idle + 1
  job.left = left
  if left == 0 then return Finish() end

  -- Until earlier moves have landed, their target slots still look empty. Wait, so none is used twice.
  local inTransit = false
  for _, stack in ipairs(stacks) do inTransit = inTransit or stack.locked end
  if not inTransit then
    local partial, empty = FindStacks(job.to), FindEmptySlots(job.to)
    local anyTarget = false
    for _, stack in ipairs(stacks) do
      local target = TakeTarget(stack, partial, empty)
      if target then
        anyTarget = true
        ClearCursor()
        Container.PickupContainerItem(stack.bag, stack.slot)
        Container.PickupContainerItem(target.bag, target.slot)
      end
    end
    if not anyTarget then return Finish(job.to == BAGS and "Your bags are full." or "Your bank is full.") end
  end

  if job.idle >= MAX_IDLE_PASSES then return Finish("The rest couldn't be moved.") end
  C_Timer.After(PASS_DELAY, Pass)
end

-- Moves everything the list's recipes make, however many there are.
function ns.MoveListItems(list, toBank)
  if job or not ns.IsBankOpen() then return end
  local items = {}
  for _, id in ipairs(list.recipes) do
    local recipe = ns.Recipe(id)
    if recipe and recipe.item then items[recipe.item] = true end
  end
  job = { items = items, from = toBank and BAGS or BANK, to = toBank and BANK or BAGS, idle = 0 }
  local _, total = FindStacks(job.from)
  if total == 0 then
    job = nil
    return ns.Print(string.format("Nothing from %s is in your %s.", list.name, toBank and "bags" or "bank"))
  end
  job.start, job.left = total, total
  Pass()
  ns.Refresh()
end

ns.On("BANKFRAME_OPENED", function()
  atBank = true
  ns.Refresh()
end)
ns.On("BANKFRAME_CLOSED", function()
  atBank = false
  ns.Refresh()
end)
