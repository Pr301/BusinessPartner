local _, ns = ...

-- Your own recipe lists, e.g. "Damage" with elixirs and food. A list can mix professions.

local page, listNames, recipeList, countBox, title, emptyText
local listButtons = {} -- shown only while a list is selected
local selectedList

StaticPopupDialogs.BUSINESSPARTNER_DELETE_LIST = {
  text = "Delete the list %s?",
  button1 = YES,
  button2 = NO,
  OnAccept = function(_, list) ns.DeleteRecipeList(list) end,
  timeout = 0,
  whileDead = true,
  hideOnEscape = true,
  preferredIndex = 3,
}

local function CreateNamePanel()
  local panel = ns.CreatePanel(page)
  panel:SetPoint("TOPLEFT", 8, -8)
  panel:SetPoint("BOTTOMLEFT", 8, 40)
  panel:SetWidth(230)
  listNames = ns.CreateList(panel, 24, function(row)
    row.count = ns.CreateText(row, nil, "RIGHT")
    row.count:SetPoint("RIGHT", -6, 0)
    row.name = ns.CreateText(row, "GameFontNormal")
    row.name:SetPoint("LEFT", 8, 0)
    row.name:SetPoint("RIGHT", row.count, "LEFT", -6, 0)
    row:SetScript("OnClick", function(self)
      selectedList = self.data.list
      ns.Refresh()
    end)
  end, function(row, data)
    row.name:SetText(data.list.name)
    row.count:SetText(tostring(#data.list.recipes))
    row.selected:SetShown(data.list == selectedList)
  end)
  listNames:SetPoint("TOPLEFT", 6, -6)
  listNames:SetPoint("BOTTOMRIGHT", -22, 6)

  local new = ns.CreateButton(page, "New list", 110, function()
    ns.AskListName("", function(name) selectedList = ns.CreateRecipeList(name) end)
  end)
  new:SetPoint("BOTTOMLEFT", 10, 12)
end

local function BuildRecipeRow(row)
  row.icon = row:CreateTexture(nil, "ARTWORK")
  row.icon:SetSize(24, 24)
  row.icon:SetPoint("LEFT", 6, 0)
  row.name = ns.CreateText(row, "GameFontHighlight")
  row.name:SetPoint("LEFT", 38, 0)
  row.name:SetWidth(240)
  row.profession = ns.CreateText(row, "GameFontDisableSmall")
  row.profession:SetPoint("LEFT", 284, 0)
  row.profession:SetWidth(110)
  row.remove = ns.CreateRowButton(row, "x", "Remove from this list", function(self)
    ns.ToggleInList(selectedList, self.data.id)
  end)
  row.remove:SetPoint("RIGHT", -4, 0)
  row.shop = ns.CreateRowButton(row, "+", "Add to the shopping list", function(self)
    ns.AddToShopping(self.data.id, countBox.count)
  end)
  row.shop:SetPoint("RIGHT", row.remove, "LEFT", -4, 0)
  row.wanted = ns.CreateText(row, nil, "RIGHT")
  row.wanted:SetPoint("RIGHT", row.shop, "LEFT", -4, 0)

  row:SetScript("OnClick", function(self)
    local recipe = ns.Recipe(self.data.id)
    if recipe and not ns.HandleItemClick(recipe.item) then ns.ShowRecipe(self.data.id) end
  end)
  row:SetScript("OnEnter", function(self) ns.ShowRecipeTooltip(self, self.data.id) end)
  row:SetScript("OnLeave", GameTooltip_Hide)
end

local function UpdateRecipeRow(row, data)
  local recipe, wanted = ns.Recipe(data.id), ns.ShoppingCount(data.id)
  row.icon:SetTexture(recipe and recipe.icon)
  row.name:SetText(recipe and recipe.name or "Recipe " .. data.id)
  row.name:SetTextColor(unpack(ns.RecipeColor(data.id)))
  row.profession:SetText(recipe and ns.db.professions[ns.SkillOf(data.id)].name or "")
  row.shop:SetShown(recipe ~= nil)
  row.wanted:SetText(wanted > 0 and wanted .. " to make" or "")
end

local function CreateRecipePanel()
  title = ns.CreateText(page, "GameFontNormalLarge")
  title:SetPoint("TOPLEFT", 254, -14)
  title:SetWidth(340)

  local delete = ns.CreateButton(page, "Delete", 80, function()
    StaticPopup_Show("BUSINESSPARTNER_DELETE_LIST", selectedList.name, nil, selectedList)
  end)
  delete:SetPoint("TOPRIGHT", -10, -10)
  local rename = ns.CreateButton(page, "Rename", 80, function()
    local list = selectedList
    ns.AskListName(list.name, function(name)
      list.name = name
      ns.Refresh()
    end)
  end)
  rename:SetPoint("RIGHT", delete, "LEFT", -4, 0)

  local panel = ns.CreatePanel(page)
  panel:SetPoint("TOPLEFT", 246, -38)
  panel:SetPoint("BOTTOMRIGHT", -8, 40)
  recipeList = ns.CreateList(panel, 30, BuildRecipeRow, UpdateRecipeRow)
  recipeList:SetPoint("TOPLEFT", 6, -6)
  recipeList:SetPoint("BOTTOMRIGHT", -22, 6)
  emptyText = ns.CreateText(panel, "GameFontDisable", "CENTER")
  emptyText:SetPoint("CENTER")

  local addAll = ns.CreateButton(page, "Add all to shopping list", 180, function()
    if countBox:HasFocus() then countBox:ClearFocus() end
    for _, id in ipairs(selectedList.recipes) do
      if ns.Recipe(id) then ns.AddToShopping(id, countBox.count) end
    end
  end)
  addAll:SetPoint("BOTTOMRIGHT", -10, 12)
  countBox = ns.CreateCountBox(page)
  countBox:SetPoint("RIGHT", addAll, "LEFT", -28, 0)
  local label = ns.CreateText(page)
  label:SetPoint("RIGHT", countBox.minus, "LEFT", -4, 0)
  label:SetText("How many of each:")
  listButtons = { delete, rename, addAll, countBox, countBox.minus, countBox.plus, label }
end

function ns.CreateListsPage(parent)
  page = CreateFrame("Frame", nil, parent)
  CreateNamePanel()
  CreateRecipePanel()

  function page:Refresh()
    if not tContains(ns.db.lists, selectedList) then selectedList = ns.db.lists[1] end
    local names, recipes = {}, {}
    for i, list in ipairs(ns.db.lists) do names[i] = { list = list } end
    for i, id in ipairs(selectedList and selectedList.recipes or {}) do recipes[i] = { id = id } end
    listNames:SetItems(names)
    recipeList:SetItems(recipes)

    title:SetText(selectedList and selectedList.name or "")
    for _, region in ipairs(listButtons) do region:SetShown(selectedList ~= nil) end
    emptyText:SetText(selectedList and "Select a recipe and press Lists... to add it here."
      or "Make a list for recipes you use together, like Damage or Healing.")
    emptyText:SetShown(#recipes == 0)
  end
  return page
end
