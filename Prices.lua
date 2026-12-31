local _, ns = ...

-- Prices from Auctionator, if it's installed.

local CALLER = "BusinessPartner"

local function API() return Auctionator and Auctionator.API and Auctionator.API.v1 end

function ns.HasPrices() return API() ~= nil end

-- What one costs in copper: the last seen auction price, or a vendor's price if that's lower.
-- Can be a fraction, for vendor items sold in stacks. Nil if Auctionator hasn't seen the item.
function ns.Price(itemID)
  local api = API()
  if not api or not itemID then return end
  local auction, vendor = api.GetAuctionPriceByItemID(CALLER, itemID), api.GetVendorPriceByItemID(CALLER, itemID)
  return auction and vendor and math.min(auction, vendor) or auction or vendor
end

function ns.Cost(itemID, n)
  local price = ns.Price(itemID)
  return price and price * n
end

function ns.MoneyText(copper) return GetMoneyString(math.ceil(copper), true) end

-- Adds up costs. Its text ends in "+ ?" if some prices weren't known.
local function CreateSum()
  local sum = { copper = 0, unknown = false }
  function sum:Add(itemID, n)
    if n <= 0 then return end
    local cost = ns.Cost(itemID, n)
    self.copper = self.copper + (cost or 0)
    self.unknown = self.unknown or not cost
  end
  function sum:Text()
    if not self.unknown then return ns.MoneyText(self.copper) end
    return self.copper > 0 and ns.MoneyText(self.copper) .. " + ?" or "?"
  end
  return sum
end

-- The materials for one entry of the shopping list, whether you have them or not.
function ns.MaterialCostText(recipe, n)
  local sum = CreateSum()
  for _, reagent in ipairs(recipe.reagents) do sum:Add(reagent[2], reagent[1] * ns.CraftsNeeded(recipe, n)) end
  return sum:Text()
end

-- Returns the cost of buying the items on the shopping list, of all materials, and of the materials you
-- don't have. If something on the list is also a material for something else on it, it's made rather than
-- bought: it doesn't count as a material, and as an item only what's left over counts.
function ns.ShoppingCostTexts(materials)
  local made, needed = {}, {}
  for _, entry in ipairs(ns.charDB.shopping) do
    local item = not ns.IsPlainItem(entry.id) and ns.ItemOf(entry.id)
    if item then made[item] = (made[item] or 0) + entry.n end
  end

  local items, all, missing = CreateSum(), CreateSum(), CreateSum()
  for _, material in ipairs(materials) do
    local id, making = material.itemID, made[material.itemID] or 0
    needed[id] = material.need
    all:Add(id, material.need - making)
    missing:Add(id, ns.MissingMaterial(material) - making)
  end
  for _, entry in ipairs(ns.charDB.shopping) do
    local item = ns.ItemOf(entry.id)
    local used = item and made[item] and math.min(entry.n, needed[item] or 0) or 0
    if used > 0 then needed[item] = needed[item] - used end
    items:Add(item, entry.n - used)
  end
  return items:Text(), all:Text(), missing:Text()
end

ns.On("PLAYER_LOGIN", function()
  local api = API()
  if api and api.RegisterForDBUpdate then api.RegisterForDBUpdate(CALLER, function() ns.Refresh() end) end
end)
ns.On("MERCHANT_CLOSED", ns.Refresh) -- Auctionator notes vendor prices while you're there
