local _, ns = ...

-- The recipe browser: professions along the top, their recipes on the left, the selected one on the right.

local ROW_HEIGHT, REAGENT_HEIGHT, MAX_REAGENTS = 20, 30, 8

local page, list, details, searchBox, emptyText
local professionButtons, reagentRows = {}, {}
local shownSkill     -- nil shows all professions
local selectedRecipe
local collapsed = {} -- heading key -> true

---------------------------------------------------------------------------
-- Recipe list
---------------------------------------------------------------------------

local function Matches(recipe, search)
  if search == "" then return true end
  if recipe.name:lower():find(search, 1, true) then return true end
  for _, reagent in ipairs(recipe.reagents) do
    local name = C_Item.GetItemNameByID(reagent[2])
    if name and name:lower():find(search, 1, true) then return true end
  end
  return false
end

-- Headings with the recipes under them: categories within a profession, or professions if all are shown.
local function BuildItems()
  local search = strtrim(searchBox:GetText()):lower()
  local groups, byKey = {}, {}
  for skill, profession in pairs(ns.db.professions) do
    if not shownSkill or shownSkill == skill then
      for id, recipe in pairs(profession.recipes) do
        local shown = ns.ExistsInForever(id) and (not ns.charDB.knownOnly or ns.IsKnownByAnyone(id))
          and (not ns.charDB.starredOnly or ns.IsStarred(id)) and Matches(recipe, search)
        local craftable = shown and ns.CraftableCount(recipe)
        if craftable and (not ns.charDB.makeableOnly or (craftable > 0 and ns.IsKnown(id))) then
          local category = profession.categories[recipe.category]
          local key = shownSkill and skill .. ":" .. recipe.category or tostring(skill)
          local group = byKey[key]
          if not group then
            group = { key = key, recipes = {} }
            group.name = not shownSkill and profession.name or category and category.name or OTHER
            group.order = not shownSkill and profession.name or category and category.order or "~"
            byKey[key] = group
            table.insert(groups, group)
          end
          table.insert(group.recipes, { id = id, name = recipe.name, craftable = craftable,
            difficulty = ns.Difficulty(id) or 9 })
        end
      end
    end
  end

  table.sort(groups, function(a, b)
    if a.order ~= b.order then return a.order < b.order end
    return a.key < b.key
  end)
  local items = {}
  for _, group in ipairs(groups) do
    local isCollapsed = collapsed[group.key] and search == ""
    table.insert(items, { heading = group.name, key = group.key, collapsed = isCollapsed, count = #group.recipes })
    if not isCollapsed then
      table.sort(group.recipes, function(a, b)
        if a.difficulty ~= b.difficulty then return a.difficulty < b.difficulty end
        if a.name ~= b.name then return a.name < b.name end
        return a.id < b.id
      end)
      tAppendAll(items, group.recipes)
    end
  end
  return items
end

local function BuildRow(row)
  row.icon = row:CreateTexture(nil, "ARTWORK")
  row.icon:SetSize(16, 16)
  row.icon:SetPoint("LEFT", 16, 0)
  row.count = ns.CreateText(row, nil, "RIGHT")
  row.count:SetPoint("RIGHT", -26, 0)
  row.text = ns.CreateText(row, "GameFontHighlight")
  row.star = ns.CreateRowButton(row, ns.IconText("star", 14), "Star or unstar this recipe", function()
    ns.SetStarred(row.data.id, not ns.IsStarred(row.data.id))
  end)
  row.star:SetPoint("RIGHT", -2, 0)

  row:SetScript("OnClick", function(self)
    local data = self.data
    if data.heading then
      collapsed[data.key] = not collapsed[data.key] or nil
      ns.Refresh()
    elseif not ns.HandleItemClick(ns.Recipe(data.id).item) then
      ns.ShowRecipe(data.id)
    end
  end)
  row:SetScript("OnEnter", function(self)
    if self.data.id then ns.ShowRecipeTooltip(self, self.data.id) end
  end)
  row:SetScript("OnLeave", GameTooltip_Hide)
end

local function UpdateRow(row, data)
  local isHeading = data.heading ~= nil
  row.icon:SetShown(not isHeading)
  row.star:SetShown(not isHeading)
  row.selected:SetShown(not isHeading and data.id == selectedRecipe)
  row.text:ClearAllPoints()
  row.text:SetPoint("LEFT", isHeading and 6 or 38, 0)
  row.text:SetPoint("RIGHT", row.count, "LEFT", -6, 0)
  if isHeading then
    row.text:SetText((data.collapsed and "+ " or "- ") .. data.heading)
    row.text:SetTextColor(1, 0.82, 0)
    row.count:SetText(tostring(data.count))
  else
    row.icon:SetTexture(ns.Recipe(data.id).icon)
    row.text:SetText(data.name)
    row.text:SetTextColor(unpack(ns.RecipeColor(data.id)))
    local show = data.craftable > 0 and data.craftable < math.huge
    row.count:SetText(show and "[" .. data.craftable .. "]" or "")
    row.star:SetAlpha(ns.IsStarred(data.id) and 1 or 0.2)
  end
end

---------------------------------------------------------------------------
-- Details of the selected recipe
---------------------------------------------------------------------------

local function CreateReagentRow(index)
  local row = CreateFrame("Button", nil, details)
  row:SetHeight(REAGENT_HEIGHT - 2)
  row:SetPoint("TOPLEFT", 14, -122 - (index - 1) * REAGENT_HEIGHT)
  row:SetPoint("RIGHT", -14, 0)
  local highlight = row:CreateTexture(nil, "HIGHLIGHT")
  highlight:SetAllPoints()
  highlight:SetColorTexture(1, 1, 1, 0.08)
  row.icon = row:CreateTexture(nil, "ARTWORK")
  row.icon:SetSize(24, 24)
  row.icon:SetPoint("LEFT", 2, 0)
  row.count = ns.CreateText(row, "GameFontHighlight")
  row.count:SetPoint("LEFT", 34, 0)
  row.count:SetWidth(64)
  row.name = ns.CreateText(row, "GameFontHighlight")
  row.name:SetPoint("LEFT", 102, 0)
  row.name:SetPoint("RIGHT", -4, 0)

  row:SetScript("OnClick", function(self)
    if ns.HandleItemClick(self.itemID) then return end
    local producer = ns.ProducerOf(self.itemID)
    if producer then ns.ShowRecipe(producer) end
  end)
  row:SetScript("OnEnter", function(self)
    local hint = self.bankHint
    if ns.ProducerOf(self.itemID) then hint = (hint and hint .. "\n" or "") .. "Click to see how it's made." end
    ns.ShowItemTooltip(self, self.itemID, hint)
  end)
  row:SetScript("OnLeave", GameTooltip_Hide)
  return row
end

local function CreateDetails()
  details = ns.CreatePanel(page)
  details:SetPoint("TOPLEFT", list, "TOPRIGHT", 28, 4)
  details:SetPoint("BOTTOMRIGHT", -8, 8)

  details.icon = CreateFrame("Button", nil, details)
  details.icon:SetSize(44, 44)
  details.icon:SetPoint("TOPLEFT", 16, -16)
  details.icon:SetScript("OnEnter", function(self) ns.ShowRecipeTooltip(self, selectedRecipe) end)
  details.icon:SetScript("OnLeave", GameTooltip_Hide)
  details.icon:SetScript("OnClick", function() ns.HandleItemClick(ns.Recipe(selectedRecipe).item) end)

  details.name = ns.CreateText(details, "GameFontNormalLarge")
  details.name:SetPoint("TOPLEFT", 70, -18)
  details.name:SetPoint("RIGHT", -14, 0)
  details.info = ns.CreateText(details)
  details.info:SetPoint("TOPLEFT", 70, -42)
  details.info:SetPoint("RIGHT", -14, 0)
  details.status = ns.CreateText(details)
  details.status:SetPoint("TOPLEFT", 16, -72)
  details.status:SetPoint("RIGHT", -14, 0)
  local heading = ns.CreateText(details, "GameFontNormal")
  heading:SetPoint("TOPLEFT", 16, -100)
  heading:SetText("Reagents (have / needed)")

  details.count = ns.CreateCountBox(details)
  details.count:SetPoint("BOTTOMLEFT", 40, 44)
  details.shop = ns.CreateButton(details, "Add to shopping list", 150, function()
    if details.count:HasFocus() then details.count:ClearFocus() end
    ns.AddToShopping(selectedRecipe, details.count.count)
  end)
  details.shop:SetPoint("LEFT", details.count, "RIGHT", 28, 0)
  details.lists = ns.CreateButton(details, "Lists...", 80, function(self) ns.ShowListMenu(self, selectedRecipe) end)
  details.lists:SetPoint("LEFT", details.shop, "RIGHT", 6, 0)

  -- These two act on the click itself: the game doesn't let addons craft at any other time.
  details.create = ns.CreateButton(details, "Create", 150, function()
    if details.count:HasFocus() then details.count:ClearFocus() end
    local recipe = ns.Recipe(selectedRecipe)
    if recipe.targeted then
      C_TradeSkillUI.OpenRecipe(selectedRecipe)
    else
      local count = ns.CraftStatus(selectedRecipe, ns.CraftsNeeded(recipe, details.count.count))
      if count > 0 then ns.Craft(selectedRecipe, count) end
    end
  end)
  details.create:SetPoint("BOTTOMLEFT", 14, 14)
  details.createAll = ns.CreateButton(details, "Create all", 120, function()
    local count = ns.CraftStatus(selectedRecipe, 9999)
    if count > 0 then ns.Craft(selectedRecipe, count) end
  end)
  details.createAll:SetPoint("LEFT", details.create, "RIGHT", 6, 0)
end

local function StatusText(id, recipe)
  if not ns.IsKnown(id) then
    local names = ns.KnownBy(id)
    return #names > 0 and "Known by " .. table.concat(names, ", ") or "None of your characters know this recipe"
  end
  local parts = {}
  local requirement = ns.MissingRequirement(id)
  if requirement then table.insert(parts, "Needs " .. requirement) end
  if ns.IsOnCooldown(id) then table.insert(parts, "On cooldown") end
  if recipe.targeted then table.insert(parts, "Crafted in the game's own window") end
  local wanted = ns.ShoppingCount(id)
  if wanted > 0 then table.insert(parts, wanted .. " on your shopping list") end
  return table.concat(parts, ", ")
end

local function RefreshDetails()
  local id = selectedRecipe
  local recipe = id and ns.Recipe(id)
  details:SetShown(recipe ~= nil)
  if not recipe then return end

  details.icon:SetNormalTexture(recipe.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
  details.name:SetText(recipe.name)
  details.name:SetTextColor(unpack(ns.RecipeColor(id)))
  local skill = ns.SkillOf(id)
  local category = ns.db.professions[skill].categories[recipe.category]
  local info = ns.db.professions[skill].name .. (category and ", " .. category.name or "")
  if recipe.max > 1 then
    info = info .. ", makes " .. (recipe.min == recipe.max and recipe.min or recipe.min .. "-" .. recipe.max)
  end
  details.info:SetText(info)
  details.status:SetText(StatusText(id, recipe))

  for i = 1, MAX_REAGENTS do
    local reagent = recipe.reagents[i]
    reagentRows[i] = reagentRows[i] or CreateReagentRow(i)
    local row = reagentRows[i]
    row:SetShown(reagent ~= nil)
    if reagent then
      local have, bank = ns.CountItems(reagent), ns.CountToFetch(reagent)
      row.itemID = reagent[2]
      row.icon:SetTexture(C_Item.GetItemIconByID(reagent[2]))
      row.name:SetText(ns.ItemName(reagent[2]))
      row.bankHint = ns.BankHint(have, bank)
      ns.SetStock(row.count, have + bank, reagent[1])
    end
  end

  local idle = ns.CraftingLeft() == nil
  local craftable = ns.CraftStatus(id, 9999)
  local isOpen = ns.OpenSkillLine() == skill
  if recipe.targeted then
    details.create:SetText("Open in game")
    details.create:SetEnabled(ns.IsKnown(id))
  else
    details.create:SetText(not idle and "Crafting..." or (isOpen or craftable == 0) and "Create"
      or "Open " .. ns.db.professions[skill].name)
    details.create:SetEnabled(idle and craftable > 0)
  end
  details.createAll:SetShown(isOpen and not recipe.targeted and not recipe.single)
  details.createAll:SetText(craftable > 0 and craftable < 9999 and "Create all (" .. craftable .. ")" or "Create all")
  details.createAll:SetEnabled(idle and craftable > 0 and craftable < 9999)
end

---------------------------------------------------------------------------
-- Profession buttons
---------------------------------------------------------------------------

local function ShowProfession(skill)
  shownSkill = skill
  page:Refresh()
end

local function CreateProfessionButton(index)
  local button = CreateFrame("Button", nil, page)
  button:SetSize(30, 30)
  button:SetPoint("TOPLEFT", 66 + (index - 1) * 36, 32)
  button.selected = button:CreateTexture(nil, "BACKGROUND")
  button.selected:SetPoint("TOPLEFT", -2, 2)
  button.selected:SetPoint("BOTTOMRIGHT", 2, -2)
  button.selected:SetColorTexture(1, 0.82, 0)
  button.icon = button:CreateTexture(nil, "ARTWORK")
  button.icon:SetAllPoints()
  button:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
  button:SetScript("OnClick", function(self)
    local profession = self.profession
    ShowProfession(profession.skill)
    -- Loads the recipes the first time, and gets everything ready for crafting.
    if profession.skill and profession.own and not ns.CraftingLeft() then ns.OpenProfession(profession.skill) end
  end)
  button:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    GameTooltip:SetText(self.profession.name)
    if self.profession.skill and not self.profession.own then
      GameTooltip:AddLine("From your other characters", 1, 1, 1)
    end
    GameTooltip:Show()
  end)
  button:SetScript("OnLeave", GameTooltip_Hide)
  return button
end

local function RefreshProfessions()
  local professions = ns.AllProfessions()
  table.insert(professions, 1, { name = "All professions", icon = "Interface\\Icons\\INV_Misc_Book_09" })
  for i, profession in ipairs(professions) do
    professionButtons[i] = professionButtons[i] or CreateProfessionButton(i)
    local button = professionButtons[i]
    button.profession = profession
    button.icon:SetTexture(profession.icon)
    button.icon:SetDesaturated(profession.skill ~= nil and not ns.db.professions[profession.skill])
    button.selected:SetShown(profession.skill == shownSkill)
    button:Show()
  end
  for i = #professions + 1, #professionButtons do professionButtons[i]:Hide() end
end

---------------------------------------------------------------------------
-- Page
---------------------------------------------------------------------------

local function EmptyText()
  if shownSkill and not ns.db.professions[shownSkill] then return "Loading recipes..." end
  if not next(ns.db.professions) then return "Click a profession above to load its recipes." end
  return "No recipes found."
end

-- Selects a recipe and switches to its profession if another one is shown.
function ns.ShowRecipe(id)
  if not ns.Recipe(id) then return end
  selectedRecipe = id
  if shownSkill and shownSkill ~= ns.SkillOf(id) then shownSkill = ns.SkillOf(id) end
  details.count:SetCount(1)
  ns.ShowPage(ns.RECIPES_PAGE)
end

function ns.CreateRecipesPage(parent)
  page = CreateFrame("Frame", nil, parent)

  searchBox = CreateFrame("EditBox", nil, page, "SearchBoxTemplate")
  searchBox:SetSize(300, 20)
  searchBox:SetPoint("TOPLEFT", 18, -8)
  searchBox:HookScript("OnTextChanged", function() ns.Refresh() end)

  local known = ns.CreateCheckbox(page, "Known only", function(checked)
    ns.charDB.knownOnly = checked
    ns.Refresh()
  end)
  known:SetPoint("TOPLEFT", 12, -30)
  known:SetChecked(ns.charDB.knownOnly)
  local makeable = ns.CreateCheckbox(page, "Have materials", function(checked)
    ns.charDB.makeableOnly = checked
    ns.Refresh()
  end)
  makeable:SetPoint("LEFT", known, "RIGHT", 100, 0)
  makeable:SetChecked(ns.charDB.makeableOnly or false)
  local starred = ns.CreateCheckbox(page, ns.IconText("star", 14) .. " Starred", function(checked)
    ns.charDB.starredOnly = checked
    ns.Refresh()
  end)
  starred:SetPoint("LEFT", makeable, "RIGHT", 104, 0)
  starred:SetChecked(ns.charDB.starredOnly or false)

  list = ns.CreateList(page, ROW_HEIGHT, BuildRow, UpdateRow)
  list:SetPoint("TOPLEFT", 12, -58)
  list:SetPoint("BOTTOMLEFT", 12, 12)
  list:SetWidth(340)
  emptyText = ns.CreateText(page, "GameFontHighlight", "CENTER")
  emptyText:SetPoint("CENTER", list)
  CreateDetails()

  function page:Refresh()
    RefreshProfessions()
    local items = BuildItems()
    list:SetItems(items)
    emptyText:SetText(EmptyText())
    emptyText:SetShown(#items == 0)
    RefreshDetails()
  end
  return page
end
