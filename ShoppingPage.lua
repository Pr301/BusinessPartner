local _, ns = ...

-- The shopping list: what to make on the left, the materials it takes on the right.

local page, entryList, materialList, fetchButton, craftButton, status, clearButton, trackerBox, emptyText
local itemTotal, materialTotal -- only with Auctionator

StaticPopupDialogs.BUSINESSPARTNER_CLEAR = {
  text = "Remove everything from the shopping list?",
  button1 = YES,
  button2 = NO,
  OnAccept = function() ns.ClearShopping() end,
  timeout = 0,
  whileDead = true,
  hideOnEscape = true,
  preferredIndex = 3,
}

-- Sets up the craft button and the line that says what it will do; also used by the tracker.
function ns.UpdateCraftButton(button, text)
  local left = ns.CraftingLeft()
  local step, reason = ns.NextStep()
  button:SetEnabled(step ~= nil and not left)
  if left then
    button:SetText("Crafting...")
    text:SetText(left .. " left in this batch")
  elseif step then
    local isOpen = ns.OpenSkillLine() == step.skill
    button:SetText("Craft all")
    text:SetText(isOpen and string.format("Next: %d x %s", step.count, ns.Recipe(step.id).name)
      or "Next: open " .. ns.db.professions[step.skill].name)
  else
    button:SetText("Craft all")
    text:SetText(reason)
  end
end

-- Empty without Auctionator, or if there's nothing to buy.
local function CostText(itemID, n)
  if not ns.HasPrices() or not itemID or n <= 0 then return "" end
  local cost = ns.Cost(itemID, n)
  return cost and ns.MoneyText(cost) or "|cff808080No price|r"
end

local function EntryHint(data)
  if not ns.HasPrices() then return end
  local lines, recipe, price = {}, ns.Recipe(data.id), ns.Price(ns.ItemOf(data.id))
  if price then table.insert(lines, "Price for one: " .. ns.MoneyText(price)) end
  if recipe then
    table.insert(lines, string.format("Materials for %d: %s", data.n, ns.MaterialCostText(recipe, data.n)))
  end
  return #lines > 0 and table.concat(lines, "\n") or nil
end

local function BuildEntryRow(row)
  row.icon = row:CreateTexture(nil, "ARTWORK")
  row.icon:SetSize(28, 28)
  row.icon:SetPoint("LEFT", 6, 0)
  row.name = ns.CreateText(row, "GameFontHighlight")
  row.name:SetPoint("TOPLEFT", 42, -5)
  row.name:SetWidth(ns.HasPrices() and 170 or 270)
  row.cost = ns.CreateText(row, nil, "RIGHT")
  row.cost:SetPoint("TOPRIGHT", row, "TOPLEFT", 340, -6)
  row.status = ns.CreateText(row, "GameFontDisableSmall")
  row.status:SetPoint("TOPLEFT", 42, -21)
  row.status:SetWidth(270)
  row.remove = ns.CreateRowButton(row, "x", "Remove", function(self) ns.SetShoppingCount(self.data.id, 0) end)
  row.remove:SetPoint("RIGHT", -4, 0)
  row.count = ns.CreateCountBox(row, function(n) ns.SetShoppingCount(row.data.id, n) end)
  row.count:SetPoint("RIGHT", row.remove, "LEFT", -28, 0)

  row:SetScript("OnClick", function(self)
    if not ns.HandleItemClick(ns.ItemOf(self.data.id)) then ns.ShowRecipe(self.data.id) end
  end)
  row:SetScript("OnEnter", function(self) ns.ShowRecipeTooltip(self, self.data.id, EntryHint(self.data)) end)
  row:SetScript("OnLeave", GameTooltip_Hide)
end

local function UpdateEntryRow(row, data)
  local recipe = ns.Recipe(data.id)
  row.icon:SetTexture(ns.EntryIcon(data.id))
  row.name:SetText(ns.EntryName(data.id))
  row.name:SetTextColor(unpack(ns.RecipeColor(data.id)))
  local count, text = ns.CraftStatus(data.id, recipe and ns.CraftsNeeded(recipe, data.n) or 0)
  if ns.IsPlainItem(data.id) then
    text = string.format("To buy or gather; you have %d", ns.CountOwned(-data.id))
  end
  row.status:SetText((recipe and ns.db.professions[ns.SkillOf(data.id)].name .. ": " or "") .. text)
  row.status:SetTextColor(unpack(count > 0 and ns.MET_COLOR or { 0.6, 0.6, 0.6 }))
  row.count:SetCount(data.n)
  row.cost:SetText(CostText(ns.ItemOf(data.id), data.n))
end

local function BuildMaterialRow(row)
  row.icon = row:CreateTexture(nil, "ARTWORK")
  row.icon:SetSize(20, 20)
  row.icon:SetPoint("LEFT", 6, 0)
  row.count = ns.CreateText(row, "GameFontHighlight", "RIGHT")
  row.count:SetPoint("RIGHT", -6, ns.HasPrices() and 7 or 0) -- the cost goes below
  row.cost = ns.CreateText(row, nil, "RIGHT")
  row.cost:SetPoint("RIGHT", -6, -8)
  row.name = ns.CreateText(row, "GameFontHighlight")
  row.name:SetPoint("LEFT", 32, ns.HasPrices() and 7 or 0)
  row.name:SetPoint("RIGHT", row.count, "LEFT", -6, 0)
  row:SetScript("OnClick", function(self)
    if not ns.HandleItemClick(self.data.itemID) then ns.ShopForMaterial(self.data) end
  end)
  row:SetScript("OnEnter", function(self)
    ns.ShowItemTooltip(self, self.data.itemID, ns.MaterialHint(self.data))
  end)
  row:SetScript("OnLeave", GameTooltip_Hide)
end

local function UpdateMaterialRow(row, material)
  row.icon:SetTexture(C_Item.GetItemIconByID(material.itemID))
  row.name:SetText(ns.ItemName(material.itemID))
  ns.SetStock(row.count, ns.MaterialTotal(material), material.need)
  row.cost:SetText(CostText(material.itemID, ns.MissingMaterial(material)))
end

local function CreateHeading(text, x)
  local heading = ns.CreateText(page, "GameFontNormal")
  heading:SetPoint("TOPLEFT", x, -14)
  heading:SetText(text)
end

local function CreateTotal(x, width)
  local total = ns.CreateText(page)
  total:SetPoint("BOTTOMLEFT", x, 50)
  total:SetWidth(width)
  return total
end

function ns.CreateShoppingPage(parent)
  page = CreateFrame("Frame", nil, parent)
  local bottom = 48
  if ns.HasPrices() then
    bottom = 68
    itemTotal, materialTotal = CreateTotal(14, 490), CreateTotal(522, 300)
  end

  CreateHeading("Items to make or get", 14)
  local entries = ns.CreatePanel(page)
  entries:SetPoint("TOPLEFT", 8, -32)
  entries:SetPoint("BOTTOMLEFT", 8, bottom)
  entries:SetWidth(500)
  entryList = ns.CreateList(entries, 38, BuildEntryRow, UpdateEntryRow, function(data, before)
    ns.MoveShoppingEntry(data.id, before and before.id)
  end)
  entryList:SetPoint("TOPLEFT", 6, -6)
  entryList:SetPoint("BOTTOMRIGHT", -22, 6)
  emptyText = ns.CreateText(entries, "GameFontDisable", "CENTER")
  emptyText:SetPoint("CENTER")
  emptyText:SetText("Add recipes from the Recipes or Lists tab.")

  CreateHeading("Materials (have / needed)", 522)
  local materials = ns.CreatePanel(page)
  materials:SetPoint("TOPLEFT", 516, -32)
  materials:SetPoint("BOTTOMRIGHT", -8, bottom)
  materialList = ns.CreateList(materials, ns.HasPrices() and 36 or 26, BuildMaterialRow, UpdateMaterialRow,
    function(data, before) ns.MoveMaterial(data.itemID, before and before.itemID) end)
  materialList:SetPoint("TOPLEFT", 6, -6)
  materialList:SetPoint("BOTTOMRIGHT", -22, 6)

  local caption = ns.ItemIconText("INV_Misc_Coin_01", 18) .. " " .. ns.IconText("arrow", 14) .. " "
    .. ns.ItemIconText("INV_Misc_Bag_08", 18)
  fetchButton = ns.CreateIconButton(page, caption, 84, "Reagents to bags",
    "Move the reagents that everything on this list still needs from the bank to your bags.",
    function() ns.FetchReagents() end, function()
      if not ns.IsBankOpen() then return "Open your bank first." end
      if not next((ns.ReagentsToFetch())) then return "Your bank has nothing you still need." end
    end)
  fetchButton:SetHeight(28)
  fetchButton:SetPoint("BOTTOMLEFT", 10, 12)
  craftButton = ns.CreateButton(page, "Craft all", 130, function() ns.CraftNext() end)
  craftButton:SetHeight(28)
  craftButton:SetPoint("LEFT", fetchButton, "RIGHT", 6, 0)
  status = ns.CreateText(page)
  status:SetPoint("LEFT", craftButton, "RIGHT", 10, 0)
  status:SetWidth(270)
  clearButton = ns.CreateButton(page, "Clear", 80, function() StaticPopup_Show("BUSINESSPARTNER_CLEAR") end)
  clearButton:SetPoint("BOTTOMRIGHT", -10, 14)
  trackerBox = ns.CreateCheckbox(page, "Show tracker", function(checked) ns.SetTrackerShown(checked) end)
  trackerBox:SetPoint("BOTTOMLEFT", 520, 13)

  function page:Refresh()
    local items = {}
    for i, entry in ipairs(ns.charDB.shopping) do items[i] = { id = entry.id, n = ns.ShoppingCount(entry.id) } end
    entryList:SetItems(items)
    local materials = ns.Materials()
    materialList:SetItems(materials)
    if itemTotal then
      local buying, missing = ns.ShoppingCostTexts(materials)
      itemTotal:SetText(#items > 0 and "Buying these instead: " .. buying or "")
      materialTotal:SetText(#items > 0 and "Missing materials: " .. missing or "")
    end
    emptyText:SetShown(#items == 0)
    clearButton:SetEnabled(#items > 0)
    trackerBox:SetChecked(ns.charDB.showTracker)
    fetchButton:SetEnabled(ns.IsBankOpen() and not ns.IsMovingItems() and next((ns.ReagentsToFetch())) ~= nil)
    ns.UpdateCraftButton(craftButton, status)
  end
  return page
end
