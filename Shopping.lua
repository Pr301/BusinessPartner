local _, ns = ...

-- Recipe lists, shared by all characters, and this character's shopping list.
--
-- lists = { { name, recipes = { id, ... }, targets = { [id] = n } }, ... }
--   targets: how many of each to keep in stock; 1 if not set
-- shopping = { { id, n }, ... }   n: items still to make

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
  if tDeleteItem(list.recipes, id) == 0 then
    table.insert(list.recipes, id)
  elseif list.targets then
    list.targets[id] = nil
  end
  ns.Refresh()
end

function ns.Target(list, id) return list.targets and list.targets[id] or 1 end

function ns.SetTarget(list, id, n)
  list.targets = list.targets or {}
  list.targets[id] = n
  ns.Refresh()
end

-- How many are still needed to reach the target. Enchants can't be in stock, so they always count in full.
function ns.MissingForTarget(list, id)
  local recipe = ns.Recipe(id)
  if not recipe then return 0 end
  local stock = recipe.item and ns.CountInBags(recipe.item) + ns.CountInBank(recipe.item) or 0
  return math.max(0, ns.Target(list, id) - stock)
end

---------------------------------------------------------------------------
-- Shopping list
---------------------------------------------------------------------------

local function FindEntry(id)
  for i, entry in ipairs(ns.charDB.shopping) do
    if entry.id == id then return entry, i end
  end
end

-- Sets how many items to make; 0 removes the recipe.
function ns.SetShoppingCount(id, n)
  local entry, index = FindEntry(id)
  if n <= 0 then
    if entry then table.remove(ns.charDB.shopping, index) end
  elseif entry then
    entry.n = n
  else
    table.insert(ns.charDB.shopping, { id = id, n = n })
  end
  ns.Refresh()
end

function ns.ShoppingCount(id)
  local entry = FindEntry(id)
  return entry and entry.n or 0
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

-- Some recipes make several items at once. Counts on the lowest yield, so you never end up short.
function ns.CraftsNeeded(recipe, n) return math.ceil(n / recipe.min) end

-- Everything needed for the shopping list, as { itemID, need, have, bank }, in the order first used.
-- have can be used now; bank has to be fetched first.
function ns.Materials()
  local materials, byItem = {}, {}
  for _, entry in ipairs(ns.charDB.shopping) do
    local recipe = ns.Recipe(entry.id)
    for _, reagent in ipairs(recipe and recipe.reagents or {}) do
      local itemID = reagent[2]
      local material = byItem[itemID]
      if not material then
        material = { itemID = itemID, need = 0, have = ns.CountItems(reagent), bank = ns.CountToFetch(reagent) }
        byItem[itemID] = material
        table.insert(materials, material)
      end
      material.need = material.need + reagent[1] * ns.CraftsNeeded(recipe, entry.n)
    end
  end
  return materials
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
