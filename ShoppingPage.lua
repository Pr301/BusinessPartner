local _, ns = ...

-- The shopping list: what to make on the left, the materials it takes on the right.

local page, entryList, materialList, craftButton, status, clearButton, trackerBox, emptyText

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

local function BuildEntryRow(row)
  row.icon = row:CreateTexture(nil, "ARTWORK")
  row.icon:SetSize(28, 28)
  row.icon:SetPoint("LEFT", 6, 0)
  row.name = ns.CreateText(row, "GameFontHighlight")
  row.name:SetPoint("TOPLEFT", 42, -5)
  row.name:SetWidth(270)
  row.status = ns.CreateText(row, "GameFontDisableSmall")
  row.status:SetPoint("TOPLEFT", 42, -21)
  row.status:SetWidth(270)
  row.remove = ns.CreateRowButton(row, "x", "Remove", function(self) ns.SetShoppingCount(self.data.id, 0) end)
  row.remove:SetPoint("RIGHT", -4, 0)
  row.count = ns.CreateCountBox(row, function(n) ns.SetShoppingCount(row.data.id, n) end)
  row.count:SetPoint("RIGHT", row.remove, "LEFT", -28, 0)

  row:SetScript("OnClick", function(self)
    local recipe = ns.Recipe(self.data.id)
    if recipe and not ns.HandleItemClick(recipe.item) then ns.ShowRecipe(self.data.id) end
  end)
  row:SetScript("OnEnter", function(self) ns.ShowRecipeTooltip(self, self.data.id) end)
  row:SetScript("OnLeave", GameTooltip_Hide)
end

local function UpdateEntryRow(row, data)
  local recipe = ns.Recipe(data.id)
  row.icon:SetTexture(recipe and recipe.icon)
  row.name:SetText(recipe and recipe.name or "Recipe " .. data.id)
  row.name:SetTextColor(unpack(ns.RecipeColor(data.id)))
  local count, text = ns.CraftStatus(data.id, recipe and ns.CraftsNeeded(recipe, data.n) or 0)
  row.status:SetText((recipe and ns.db.professions[ns.SkillOf(data.id)].name .. ": " or "") .. text)
  row.status:SetTextColor(unpack(count > 0 and ns.MET_COLOR or { 0.6, 0.6, 0.6 }))
  row.count:SetCount(data.n)
end

local function BuildMaterialRow(row)
  row.icon = row:CreateTexture(nil, "ARTWORK")
  row.icon:SetSize(20, 20)
  row.icon:SetPoint("LEFT", 6, 0)
  row.count = ns.CreateText(row, "GameFontHighlight", "RIGHT")
  row.count:SetPoint("RIGHT", -6, 0)
  row.name = ns.CreateText(row, "GameFontHighlight")
  row.name:SetPoint("LEFT", 32, 0)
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
  row.count:SetText(ns.StockText(material.have, material.bank, material.need))
  row.count:SetTextColor(unpack(ns.StockColor(material.have, material.bank, material.need)))
end

local function CreateHeading(text, x)
  local heading = ns.CreateText(page, "GameFontNormal")
  heading:SetPoint("TOPLEFT", x, -14)
  heading:SetText(text)
end

function ns.CreateShoppingPage(parent)
  page = CreateFrame("Frame", nil, parent)

  CreateHeading("Items to make", 14)
  local entries = ns.CreatePanel(page)
  entries:SetPoint("TOPLEFT", 8, -32)
  entries:SetPoint("BOTTOMLEFT", 8, 48)
  entries:SetWidth(500)
  entryList = ns.CreateList(entries, 38, BuildEntryRow, UpdateEntryRow)
  entryList:SetPoint("TOPLEFT", 6, -6)
  entryList:SetPoint("BOTTOMRIGHT", -22, 6)
  emptyText = ns.CreateText(entries, "GameFontDisable", "CENTER")
  emptyText:SetPoint("CENTER")
  emptyText:SetText("Add recipes from the Recipes or Lists tab.")

  CreateHeading("Materials (have / needed)", 522)
  local materials = ns.CreatePanel(page)
  materials:SetPoint("TOPLEFT", 516, -32)
  materials:SetPoint("BOTTOMRIGHT", -8, 48)
  materialList = ns.CreateList(materials, 26, BuildMaterialRow, UpdateMaterialRow)
  materialList:SetPoint("TOPLEFT", 6, -6)
  materialList:SetPoint("BOTTOMRIGHT", -22, 6)

  craftButton = ns.CreateButton(page, "Craft all", 130, function() ns.CraftNext() end)
  craftButton:SetHeight(28)
  craftButton:SetPoint("BOTTOMLEFT", 10, 12)
  status = ns.CreateText(page)
  status:SetPoint("LEFT", craftButton, "RIGHT", 10, 0)
  status:SetWidth(360)
  clearButton = ns.CreateButton(page, "Clear", 80, function() StaticPopup_Show("BUSINESSPARTNER_CLEAR") end)
  clearButton:SetPoint("BOTTOMRIGHT", -10, 14)
  trackerBox = ns.CreateCheckbox(page, "Show tracker", function(checked) ns.SetTrackerShown(checked) end)
  trackerBox:SetPoint("BOTTOMLEFT", 520, 13)

  function page:Refresh()
    local items = {}
    for i, entry in ipairs(ns.charDB.shopping) do items[i] = { id = entry.id, n = entry.n } end
    entryList:SetItems(items)
    materialList:SetItems(ns.Materials())
    emptyText:SetShown(#items == 0)
    clearButton:SetEnabled(#items > 0)
    trackerBox:SetChecked(ns.charDB.showTracker)
    ns.UpdateCraftButton(craftButton, status)
  end
  return page
end
