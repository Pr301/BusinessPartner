local _, ns = ...

-- Recipe lists, shared by all characters, and this character's shopping list.
--
-- lists = { { name, recipes = { id, ... }, targets = { [id] = n }, whole = { [id] = true } }, ... }
--   targets: how many of each to keep in stock; 1 if not set
--   whole: set if moving to or from the bank moves the whole stock instead of the target quantity
-- keepList: the same, but it can't be renamed or deleted. Its targets are how many always stay in the bags,
--   whichever list is moved to the bank.
-- shopping = { { id, n }, ... }
--
-- An ID is a recipe ID, or a negative item ID for an item that's bought or gathered instead of made.
-- On the shopping list, a recipe's n is how many are still to be made. An item's n is how many you'll have
-- in total once you've got them all: crafts can be counted as they happen, other ways of getting items
-- can't. ShoppingCount and SetShoppingCount hide this: for both, their count is how many are still to get.

---------------------------------------------------------------------------
-- Entries: recipes and plain items
---------------------------------------------------------------------------

function ns.IsPlainItem(id) return id < 0 end

-- The item you end up with; nil for enchants and recipes that aren't loaded.
function ns.ItemOf(id)
  if ns.IsPlainItem(id) then return -id end
  local recipe = ns.Recipe(id)
  return recipe and recipe.item
end

function ns.EntryName(id)
  if ns.IsPlainItem(id) then return ns.ItemName(-id) end
  local recipe = ns.Recipe(id)
  return recipe and recipe.name or "Recipe " .. id
end

function ns.EntryIcon(id)
  if ns.IsPlainItem(id) then return C_Item.GetItemIconByID(-id) end
  local recipe = ns.Recipe(id)
  return recipe and recipe.icon
end

function ns.CountOwned(itemID) return ns.CountInBags(itemID) + ns.CountInBank(itemID) end

-- The entry for an item: a recipe if one of your characters can make it, else the item itself.
function ns.EntryForItem(itemID) return ns.KnownProducerOf(itemID) or -itemID end

---------------------------------------------------------------------------
-- Lists
---------------------------------------------------------------------------

function ns.CreateRecipeList(name)
  local list = { name = name, recipes = {} }
  table.insert(ns.db.lists, list)
  ns.Refresh()
  return list
end

function ns.DeleteRecipeList(list)
  tDeleteItem(ns.db.lists, list)
  ns.Refresh()
end

function ns.ListContains(list, id) return tContains(list.recipes, id) end

function ns.ToggleInList(list, id)
  if ns.ListContains(list, id) then
    tDeleteItem(list.recipes, id)
    if list.targets then list.targets[id] = nil end
    if list.whole then list.whole[id] = nil end
  else
    table.insert(list.recipes, id)
  end
  ns.Refresh()
end

function ns.Target(list, id) return list.targets and list.targets[id] or 1 end

function ns.SetTarget(list, id, n)
  list.targets = list.targets or {}
  list.targets[id] = n
  ns.Refresh()
end

function ns.MovesWholeStock(list, id) return list.whole ~= nil and list.whole[id] == true end

function ns.SetMovesWholeStock(list, id, whole)
  list.whole = list.whole or {}
  list.whole[id] = whole or nil
  ns.Refresh()
end

function ns.IsKeepList(list) return list ~= nil and list == ns.db.keepList end

-- Item ID -> how many to keep in the bags.
function ns.KeepCounts()
  local counts, list = {}, ns.db.keepList
  for _, id in ipairs(list.recipes) do
    local item = ns.ItemOf(id)
    if item then counts[item] = math.max(counts[item] or 0, ns.Target(list, id)) end
  end
  return counts
end

function ns.SetUpKeepList()
  local keepList = ns.db.keepList or { recipes = {} }
  ns.db.keepList = keepList
  keepList.name = "Keep in Bags"
  keepList.targets = keepList.targets or {}
  -- Before 1.12 every list had its own numbers for this. Takes them over, the highest if there are several.
  for _, list in ipairs(ns.db.lists) do
    for _, id in ipairs(list.recipes) do
      local n = list.keep and list.keep[id]
      if n then
        if not ns.ListContains(keepList, id) then table.insert(keepList.recipes, id) end
        keepList.targets[id] = math.max(keepList.targets[id] or 0, n)
      end
    end
    list.keep = nil
  end
end

-- How many are still needed to reach the target. Enchants can't be in stock, so they always count in full.
-- target is only needed to try another one than the list has.
function ns.MissingForTarget(list, id, target)
  local item = ns.ItemOf(id)
  if not item and not ns.Recipe(id) then return 0 end
  return math.max(0, (target or ns.Target(list, id)) - (item and ns.CountOwned(item) or 0))
end

-- Puts what's missing on the shopping list. Returns false if nothing is.
function ns.ShopForTarget(list, id)
  local missing = ns.MissingForTarget(list, id)
  if missing == 0 then return false end
  ns.ShopForAtLeast(id, missing)
  return true
end

---------------------------------------------------------------------------
-- Shopping list
---------------------------------------------------------------------------

local function FindEntry(id)
  for i, entry in ipairs(ns.charDB.shopping) do
    if entry.id == id then return entry, i end
  end
end

-- Moves an entry before another one, or to the end. Crafting follows this order too.
function ns.MoveShoppingEntry(id, before)
  ns.MoveBefore(ns.charDB.shopping, FindEntry(id), before and FindEntry(before))
end

-- Sets how many are still to be made or bought; 0 removes the entry.
function ns.SetShoppingCount(id, n)
  local entry, index = FindEntry(id)
  local stored = ns.IsPlainItem(id) and ns.CountOwned(-id) + n or n
  if n <= 0 then
    if entry then table.remove(ns.charDB.shopping, index) end
  elseif entry then
    entry.n = stored
  else
    table.insert(ns.charDB.shopping, { id = id, n = stored })
  end
  ns.Refresh()
end

function ns.ShoppingCount(id)
  local entry = FindEntry(id)
  if not entry then return 0 end
  return ns.IsPlainItem(id) and math.max(0, entry.n - ns.CountOwned(-id)) or entry.n
end

function ns.AddToShopping(id, n) ns.SetShoppingCount(id, ns.ShoppingCount(id) + n) end

-- Makes sure at least n are on the list, so doing it twice doesn't double them.
function ns.ShopForAtLeast(id, n)
  if ns.ShoppingCount(id) < n then ns.SetShoppingCount(id, n) end
end

function ns.ClearShopping()
  wipe(ns.charDB.shopping)
  ns.Refresh()
end

-- Takes plain items off the list once you have enough of them.
local function RemoveObtained()
  if not ns.db then return end
  for i = #ns.charDB.shopping, 1, -1 do
    local entry = ns.charDB.shopping[i]
    if ns.IsPlainItem(entry.id) and ns.CountOwned(-entry.id) >= entry.n then
      ns.SetShoppingCount(entry.id, 0)
      if #ns.charDB.shopping == 0 then ns.Print("Everything on your shopping list is done.") end
    end
  end
end
ns.On("BAG_UPDATE_DELAYED", RemoveObtained)

-- Some recipes make several items at once. Counts on the lowest yield, so you never end up short.
function ns.CraftsNeeded(recipe, n) return math.ceil(n / recipe.min) end

-- Everything needed for the shopping list, as { itemID, need, have, bank, forCrafts, reagent }, in your order.
-- have can be used now; bank has to be fetched first. forCrafts is need without items you're only collecting.
function ns.Materials()
  local materials, byItem = {}, {}
  local function Need(reagent, n)
    local itemID = reagent[2]
    local material = byItem[itemID]
    if not material then
      material = { itemID = itemID, need = 0, have = ns.CountItems(reagent), bank = ns.CountToFetch(reagent),
        forCrafts = 0, reagent = reagent }
      byItem[itemID] = material
      table.insert(materials, material)
    end
    material.need = material.need + n
    return material
  end

  for _, entry in ipairs(ns.charDB.shopping) do
    if ns.IsPlainItem(entry.id) then Need({ 1, -entry.id }, entry.n) end
    local recipe = ns.Recipe(entry.id)
    for _, reagent in ipairs(recipe and recipe.reagents or {}) do
      local n = reagent[1] * ns.CraftsNeeded(recipe, entry.n)
      local material = Need(reagent, n)
      material.forCrafts = material.forCrafts + n
    end
  end

  -- Those you've put in order come first; any others follow in the order first used.
  local position = {}
  for i, itemID in ipairs(ns.charDB.materialOrder) do position[itemID] = i end
  local ordered = #ns.charDB.materialOrder
  for i, material in ipairs(materials) do
    position[material.itemID] = position[material.itemID] or ordered + i
  end
  table.sort(materials, function(a, b) return position[a.itemID] < position[b.itemID] end)
  return materials
end

-- What the crafts on the shopping list still need from the bank, as item ID -> count, and the rank of each
-- item in the order of the materials. Empty if there's nothing to fetch.
function ns.ReagentsToFetch()
  local moves, rank = {}, {}
  for i, material in ipairs(ns.Materials()) do
    local reagent, missing = material.reagent, material.forCrafts
    for j = 2, #reagent do missing = missing - ns.CountInBags(reagent[j]) end
    for j = 2, #reagent do -- any of these will do
      local itemID = reagent[j]
      local n = math.min(missing, ns.CountInBank(itemID) - (moves[itemID] or 0))
      if n > 0 then
        moves[itemID] = (moves[itemID] or 0) + n
        rank[itemID] = rank[itemID] or i
        missing = missing - n
      end
    end
  end
  return moves, rank
end

-- Moves a material before another one, or to the end. Materials that aren't needed now keep their order
-- among themselves for when they're needed again.
function ns.MoveMaterial(itemID, before)
  local order = {}
  for i, material in ipairs(ns.Materials()) do order[i] = material.itemID end
  for _, other in ipairs(ns.charDB.materialOrder) do
    if not tContains(order, other) then table.insert(order, other) end
  end
  if not before then before = order[#ns.Materials() + 1] end
  ns.charDB.materialOrder = order
  ns.MoveBefore(order, itemID, before)
end

-- How many you have in your bags and bank together.
function ns.MaterialTotal(material) return material.have + material.bank end

-- How many aren't in your bags or bank.
function ns.MissingMaterial(material) return math.max(0, material.need - ns.MaterialTotal(material)) end

-- For a missing material that can be crafted: puts enough of it on the shopping list.
-- Returns false if this character can't make it.
function ns.ShopForMaterial(material)
  local id, missing = ns.ProducerOf(material.itemID), ns.MissingMaterial(material)
  if missing <= 0 or not id or not ns.IsKnown(id) then return false end
  ns.ShopForAtLeast(id, missing)
  return true
end
