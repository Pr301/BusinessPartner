local _, ns = ...

-- Your own recipe lists, e.g. "Damage" with elixirs and food. A list can mix professions and
-- items that aren't crafted. Everything has a target: how many you want in your bags and bank.

local COINS, BAG = "INV_Misc_Coin_01", "INV_Misc_Bag_08" -- the bank and the bags

local page, listNames, recipeList, title, emptyText, dropTarget, hideMetBox, addAll, keepButton, targetHeading
local keepHint -- explains the keep list while it's selected
local bankButtons, bankIcons = {}, {} -- work only while the bank is open
local listButtons = {} -- shown only while a list is selected
local ownListButtons = {} -- not shown for the keep list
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

local function BuildNameRow(row)
  row.count = ns.CreateText(row, nil, "RIGHT")
  row.count:SetPoint("RIGHT", -6, 0)
  row.name = ns.CreateText(row, "GameFontNormal")
  row.name:SetPoint("LEFT", 8, 0)
  row.name:SetPoint("RIGHT", row.count, "LEFT", -6, 0)
end

local function CreateNamePanel()
  local panel = ns.CreatePanel(page)
  panel:SetPoint("TOPLEFT", 8, -34)
  panel:SetPoint("BOTTOMLEFT", 8, 54)
  panel:SetWidth(190)
  listNames = ns.CreateList(panel, 24, function(row)
    BuildNameRow(row)
    row:SetScript("OnClick", function(self)
      selectedList = self.data.list
      ns.Refresh()
    end)
  end, function(row, data)
    row.name:SetText(data.list.name)
    row.count:SetText(tostring(#data.list.recipes))
    row.selected:SetShown(data.list == selectedList)
  end, function(data, before) ns.MoveBefore(ns.db.lists, data.list, before and before.list) end)
  listNames:SetPoint("TOPLEFT", 6, -6)
  listNames:SetPoint("BOTTOMRIGHT", -22, 34)

  local add = ns.CreateButton(page, ns.IconText("plus", 14) .. " Add List", 190, function()
    ns.AskListName("", function(name) selectedList = ns.CreateRecipeList(name) end)
  end)
  add:SetPoint("TOPLEFT", 8, -8)
  -- Below the lists, but it doesn't scroll with them.
  keepButton = CreateFrame("Button", nil, panel)
  keepButton:SetPoint("BOTTOMLEFT", 6, 6)
  keepButton:SetPoint("BOTTOMRIGHT", -22, 6)
  keepButton:SetHeight(24)
  ns.StyleRow(keepButton)
  BuildNameRow(keepButton)
  local line = panel:CreateTexture(nil, "ARTWORK")
  line:SetPoint("BOTTOMLEFT", keepButton, "TOPLEFT", 0, 2)
  line:SetPoint("BOTTOMRIGHT", keepButton, "TOPRIGHT", 0, 2)
  line:SetHeight(1)
  line:SetColorTexture(1, 0.82, 0, 0.4)
  keepButton:SetScript("OnClick", function()
    selectedList = ns.db.keepList
    ns.Refresh()
  end)
  keepButton:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText("Keep in Bags")
    GameTooltip:AddLine("How many of an item always stay in your bags, whichever list you move to the bank.",
      1, 1, 1, true)
    GameTooltip:Show()
  end)
  keepButton:SetScript("OnLeave", GameTooltip_Hide)
end

-- Where the columns after the name are: their centers, but the left edge for the counts.
local COLUMN = { target = 327, shop = 396, all = 433, counts = 463 }

-- Shows how many items the button would add. While a target is being typed, that entry and target are given.
local function UpdateAddAll(typedID, typedTarget)
  local total = 0
  for _, id in ipairs(selectedList and selectedList.recipes or {}) do
    total = total + ns.MissingForTarget(selectedList, id, id == typedID and typedTarget or nil)
  end
  addAll:SetText(total .. " " .. ns.IconText("cart", 14) .. " Add All")
end

-- Shows how many are missing for a target on the row's cart button.
local function UpdateShopButton(row, target)
  local missing = ns.MissingForTarget(selectedList, row.data.id, target)
  row.shop:SetText(missing .. " " .. ns.IconText("cart", 14))
  row.shop:SetShown(missing > 0)
end

local function BuildRecipeRow(row)
  row.icon = row:CreateTexture(nil, "ARTWORK")
  row.icon:SetSize(24, 24)
  row.icon:SetPoint("LEFT", 6, 0)
  row.name = ns.CreateText(row, "GameFontHighlight")
  row.name:SetPoint("TOPLEFT", 38, -5)
  row.name:SetWidth(232)
  row.info = ns.CreateText(row, "GameFontDisableSmall")
  row.info:SetPoint("TOPLEFT", 38, -20)
  row.info:SetWidth(232)
  row.target = ns.CreateNumberBox(row, 1, function(n) ns.SetTarget(selectedList, row.data.id, n) end)
  row.target:SetPoint("RIGHT", row, "LEFT", COLUMN.target + 40, 0)
  row.target:HookScript("OnTextChanged", function(self, isTyping)
    if isTyping then
      local target = math.max(1, tonumber(self:GetText()) or self.count)
      UpdateShopButton(row, target)
      UpdateAddAll(row.data.id, target)
    end
  end)
  row.stock = ns.CreateText(row, "GameFontHighlight", "RIGHT")
  row.stock:SetPoint("RIGHT", row.target, "LEFT", -10, 0)
  row.stock:SetWidth(45)
  row.shop = ns.CreateIconButton(row, "", 50, "Put what's missing on the shopping list", function()
    local wanted = ns.ShoppingCount(row.data.id)
    return wanted > 0 and wanted .. " on the list already." or nil
  end, function() ns.ShopForTarget(selectedList, row.data.id) end)
  row.shop:SetPoint("CENTER", row, "LEFT", COLUMN.shop, 0)
  row.whole = ns.CreateCheckbox(row, "", function(checked)
    ns.SetMovesWholeStock(selectedList, row.data.id, checked)
  end)
  row.whole:SetSize(20, 20)
  row.whole:SetPoint("CENTER", row, "LEFT", COLUMN.all, 0)
  row.whole:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText("Move the whole stock")
    GameTooltip:AddLine("When moving this list between bank and bags. If not checked, only the target quantity moves.",
      1, 1, 1, true)
    GameTooltip:Show()
  end)
  row.whole:SetScript("OnLeave", GameTooltip_Hide)
  row.counts = ns.CreateText(row)
  row.counts:SetPoint("LEFT", COLUMN.counts, 0)
  row.remove = ns.CreateIconButton(row, ns.IconText("trash", 14), 28, "Remove from this list", nil, function()
    ns.ToggleInList(selectedList, row.data.id)
  end)
  row.remove:SetPoint("RIGHT", -4, 0)

  row:SetScript("OnClick", function(self)
    if not ns.HandleItemClick(ns.ItemOf(self.data.id)) then ns.ShowRecipe(self.data.id) end
  end)
  row:SetScript("OnEnter", function(self) ns.ShowRecipeTooltip(self, self.data.id) end)
  row:SetScript("OnLeave", GameTooltip_Hide)
end

-- Green with the target in stock, yellow if some are missing, red if more than two thirds are.
local function TargetColor(stock, target)
  local missing = target - stock
  return missing <= 0 and ns.MET_COLOR or missing * 3 > target * 2 and ns.MISSING_COLOR or { 1, 0.82, 0 }
end

local function UpdateRecipeRow(row, data)
  local recipe, item = ns.Recipe(data.id), ns.ItemOf(data.id)
  row.icon:SetTexture(ns.EntryIcon(data.id))
  row.name:SetText(ns.EntryName(data.id))
  local target = ns.Target(selectedList, data.id)
  row.target:SetCount(target)
  row.whole:SetShown(item ~= nil)
  row.whole:SetChecked(ns.MovesWholeStock(selectedList, data.id))
  UpdateShopButton(row, target)

  row.info:SetText(recipe and ns.db.professions[ns.SkillOf(data.id)].name
    or ns.IsPlainItem(data.id) and "Not crafted" or "")

  local stock, counts = "", ""
  local color = { 1, 1, 1 } -- enchants can't be in stock
  if item then
    local bags, bank = ns.CountInBags(item), ns.CountInBank(item)
    counts = string.format("%s %d   %s %d", ns.ItemIconText(BAG, 12), bags, ns.ItemIconText(COINS, 12), bank)
    stock = bags + bank .. " /"
    color = TargetColor(bags + bank, target)
  end
  row.name:SetTextColor(unpack(color))
  row.stock:SetTextColor(unpack(color))
  row.counts:SetText(counts)
  row.stock:SetText(stock)
end

local function CreateBankButton(arrow, title, description, toBank)
  local button = ns.CreateIconButton(page, ns.IconText(arrow, 14), 40, title, description, function()
    ns.MoveListItems(selectedList, toBank)
  end, function() return not ns.IsBankOpen() and "Open your bank first." or nil end)
  button:SetHeight(20)
  table.insert(bankButtons, button)
  return button
end

local function CreateBankIcon(name)
  local icon = page:CreateTexture(nil, "ARTWORK")
  icon:SetSize(40, 40)
  icon:SetTexture("Interface\\Icons\\" .. name)
  icon:SetTexCoord(0.08, 0.92, 0.08, 0.92) -- cuts off the border
  table.insert(bankIcons, icon)
  return icon
end

local function CreateRecipePanel()
  title = ns.CreateText(page, "GameFontNormalLarge")
  title:SetPoint("TOPLEFT", 214, -14)
  title:SetWidth(340)

  local delete = ns.CreateIconButton(page, ns.IconText("trash", 14), 30, "Delete this list", nil, function()
    StaticPopup_Show("BUSINESSPARTNER_DELETE_LIST", selectedList.name, nil, selectedList)
  end)
  delete:SetPoint("TOPRIGHT", -10, -10)
  local rename = ns.CreateIconButton(page, ns.IconText("pencil", 14), 30, "Rename this list", nil, function()
    local list = selectedList
    ns.AskListName(list.name, function(name)
      list.name = name
      ns.Refresh()
    end)
  end)
  rename:SetPoint("RIGHT", delete, "LEFT", -4, 0)

  local panel = ns.CreatePanel(page)
  panel:SetPoint("TOPLEFT", 206, -54)
  panel:SetPoint("BOTTOMRIGHT", -8, 40)
  recipeList = ns.CreateList(panel, 38, BuildRecipeRow, UpdateRecipeRow, function(data, before)
    ns.MoveBefore(selectedList.recipes, data.id, before and before.id)
  end)
  recipeList:SetPoint("TOPLEFT", 6, -6)
  recipeList:SetPoint("BOTTOMRIGHT", -22, 6)
  -- Column headings, centered above what they're for.
  local headings = {}
  for i, heading in ipairs({
    { "Target", COLUMN.target }, { "All", COLUMN.all }, { "Stock", COLUMN.counts + 40 },
  }) do
    headings[i] = ns.CreateText(page, "GameFontNormalSmall", "CENTER")
    headings[i]:SetPoint("BOTTOM", recipeList, "TOPLEFT", heading[2], 9)
    headings[i]:SetText(heading[1])
  end
  targetHeading = headings[1]
  keepHint = ns.CreateText(page, "GameFontDisableSmall", "RIGHT")
  keepHint:SetPoint("TOPRIGHT", -12, -17)
  keepHint:SetText("These stay in your bags, whichever list you move to the bank.")
  emptyText = ns.CreateText(panel, "GameFontDisable", "CENTER")
  emptyText:SetPoint("CENTER")
  dropTarget = ns.CreateDropTarget(panel, function()
    return selectedList and "Drop here to add to " .. selectedList.name
  end, function(itemID)
    local id = ns.EntryForItem(itemID)
    if ns.ListContains(selectedList, id) then
      ns.Print(ns.EntryName(id) .. " is already on " .. selectedList.name .. ".")
    else
      ns.ToggleInList(selectedList, id)
    end
  end)

  addAll = ns.CreateIconButton(page, "", 130,
    "Add missing to shopping list",
    "Puts what it takes to reach the targets on your shopping list.", function()
    local anyMissing = false
    for _, id in ipairs(selectedList.recipes) do
      anyMissing = ns.ShopForTarget(selectedList, id) or anyMissing
    end
    if not anyMissing then ns.Print("You already have everything on " .. selectedList.name .. ".") end
  end)
  addAll:SetPoint("BOTTOMRIGHT", -10, 12)
  -- Below the lists: the coins (bank) and the bag, with an arrow for each direction between them.
  local coins, bag = CreateBankIcon(COINS), CreateBankIcon(BAG)
  local toBags = CreateBankButton("arrow", "Bank to bags",
    "Fill your bags up to the targets, or with the whole stock where All is checked.", false)
  local toBank = CreateBankButton("arrow-left", "Bags to bank",
    "Move the target quantities to the bank, or the whole stock where All is checked.\n"
    .. "What's on Keep in Bags stays in your bags.", true)
  coins:SetPoint("BOTTOMLEFT", 39, 8)
  toBags:SetPoint("TOPLEFT", coins, "TOPRIGHT", 4, 0)
  toBank:SetPoint("BOTTOMLEFT", coins, "BOTTOMRIGHT", 4, 0)
  bag:SetPoint("LEFT", coins, "RIGHT", 48, 0)
  hideMetBox = ns.CreateCheckbox(page, ns.IconText("eye", 16) .. " Only Missing", function(checked)
    ns.charDB.hideTargetMet = checked
    ns.Refresh()
  end)
  hideMetBox:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText("Only Missing")
    GameTooltip:AddLine("Hides items if you have the target quantity in your bags and bank.", 1, 1, 1, true)
    GameTooltip:Show()
  end)
  hideMetBox:SetScript("OnLeave", GameTooltip_Hide)
  hideMetBox:SetSize(20, 20)
  hideMetBox:SetPoint("LEFT", recipeList, "TOPLEFT", 2, 17) -- where the items' column heading would be
  ownListButtons = { delete, rename }
  listButtons = { addAll, coins, toBags, toBank, bag, hideMetBox, unpack(headings) }
end

-- Enchants can't be in stock, so they never meet their target.
local function IsTargetMet(id) return ns.ItemOf(id) ~= nil and ns.MissingForTarget(selectedList, id) == 0 end

function ns.CreateListsPage(parent)
  page = CreateFrame("Frame", nil, parent)
  CreateNamePanel()
  CreateRecipePanel()

  function page:Refresh()
    local isKeepList = ns.IsKeepList(selectedList)
    if not isKeepList and not tContains(ns.db.lists, selectedList) then selectedList = ns.db.lists[1] end
    local names, recipes = {}, {}
    for i, list in ipairs(ns.db.lists) do names[i] = { list = list } end
    local all = selectedList and selectedList.recipes or {}
    for _, id in ipairs(all) do
      if not ns.charDB.hideTargetMet or not IsTargetMet(id) then table.insert(recipes, { id = id }) end
    end
    listNames:SetItems(names)
    recipeList:SetItems(recipes)

    title:SetText((isKeepList and ns.ItemIconText(BAG, 18) .. " " or "") .. (selectedList and selectedList.name or ""))
    keepButton.name:SetText(ns.ItemIconText(BAG, 14) .. " " .. ns.db.keepList.name)
    keepButton.count:SetText(tostring(#ns.db.keepList.recipes))
    keepButton.selected:SetShown(isKeepList)
    UpdateAddAll()
    keepHint:SetShown(isKeepList)
    targetHeading:SetText(isKeepList and "Keep" or "Target")
    for _, button in ipairs(ownListButtons) do button:SetShown(selectedList ~= nil and not isKeepList) end
    for _, region in ipairs(listButtons) do region:SetShown(selectedList ~= nil) end
    local canMove = ns.IsBankOpen() and not ns.IsMovingItems()
    for _, button in ipairs(bankButtons) do button:SetEnabled(canMove) end
    for _, icon in ipairs(bankIcons) do icon:SetAlpha(canMove and 1 or 0.5) end
    hideMetBox:SetChecked(ns.charDB.hideTargetMet == true)
    emptyText:SetText(#all > 0 and "You have the target of everything on this list."
      or isKeepList and "Drag items here that should always stay in your bags."
      or selectedList and "Drag items here, or press Lists... on a recipe."
      or "Make a list for recipes you use together, like Damage or Healing.")
    emptyText:SetShown(#recipes == 0)
    dropTarget:Update()
  end
  return page
end

-- Right away rather than with the next refresh, so it's there when a drag starts.
ns.On("CURSOR_CHANGED", function()
  if page and page:IsVisible() then dropTarget:Update() end
end)
