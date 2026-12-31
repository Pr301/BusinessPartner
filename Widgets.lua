local _, ns = ...

-- Building blocks shared by the pages.

-- In the order of Enum.TradeskillRelativeDifficulty: orange, yellow, green, gray.
local DIFFICULTY_COLORS = { [0] = { 1, 0.5, 0.25 }, { 1, 1, 0 }, { 0.25, 0.75, 0.25 }, { 0.6, 0.6, 0.6 } }
local UNKNOWN_COLOR = { 0.7, 0.35, 0.35 }
local ALT_COLOR = { 0.45, 0.65, 0.9 }

ns.MET_COLOR = { 0.25, 0.85, 0.25 }
ns.MISSING_COLOR = { 1, 0.4, 0.35 }

-- Shows how many of a reagent you have, bags and bank together, out of how many are needed.
function ns.SetStock(text, total, need)
  text:SetText(total .. " / " .. need)
  text:SetTextColor(unpack(total >= need and ns.MET_COLOR or ns.MISSING_COLOR))
end

-- For tooltips: where they are, if some have to be fetched before crafting.
function ns.BankHint(have, bank)
  if bank > 0 then return string.format("%d in your bags, %d in your bank", have, bank) end
end

function ns.RecipeColor(id)
  if ns.IsPlainItem(id) then return { 1, 1, 1 } end
  local difficulty = ns.Difficulty(id)
  if difficulty then return DIFFICULTY_COLORS[difficulty] or DIFFICULTY_COLORS[3] end
  return ns.IsKnownByAnyone(id) and ALT_COLOR or UNKNOWN_COLOR
end

function ns.CreateText(parent, font, justify)
  local text = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlightSmall")
  text:SetJustifyH(justify or "LEFT")
  text:SetWordWrap(false)
  return text
end

function ns.CreateButton(parent, text, width, onClick)
  local button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
  button:SetSize(width, 22)
  button:SetText(text)
  button:SetScript("OnClick", onClick)
  return button
end

function ns.CreateCheckbox(parent, text, onClick)
  local box = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
  box:SetSize(24, 24)
  local label = ns.CreateText(box)
  label:SetPoint("LEFT", box, "RIGHT", 2, 0)
  label:SetText(text)
  box:SetHitRectInsets(0, -label:GetStringWidth() - 4, 0, 0)
  box:SetScript("OnClick", function(self) onClick(self:GetChecked()) end)
  return box
end

-- A flat text button for list rows.
function ns.CreateRowButton(row, text, tooltip, onClick)
  local button = CreateFrame("Button", nil, row)
  button:SetSize(20, 20)
  button:SetNormalFontObject("GameFontNormal")
  button:SetHighlightFontObject("GameFontHighlight")
  button:SetText(text)
  button:SetScript("OnClick", function() onClick(row) end)
  button:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(tooltip)
    GameTooltip:Show()
  end)
  button:SetScript("OnLeave", GameTooltip_Hide)
  return button
end

local editing -- the number box being typed in

-- Lists are rebuilt on every refresh, which would interrupt typing, so pages wait while this is true.
function ns.IsEditing() return editing ~= nil end

-- A number box with - and + buttons. onChange(n) is called when a number has been entered.
function ns.CreateCountBox(parent, onChange)
  local box = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
  box:SetSize(36, 20)
  box:SetAutoFocus(false)
  box:SetNumeric(true)
  box:SetMaxLetters(4)
  box:SetJustifyH("CENTER")
  box.count = 1

  function box:SetCount(n)
    self.count = n
    self:SetText(tostring(n))
  end
  local function Commit(n)
    n = math.max(1, n)
    local changed = n ~= box.count
    box:SetCount(n)
    if changed and onChange then onChange(n) end
  end

  box:SetScript("OnEditFocusGained", function(self)
    editing = self
    self:HighlightText()
  end)
  box:SetScript("OnEditFocusLost", function(self)
    editing = nil
    self:HighlightText(0, 0)
    Commit(tonumber(self:GetText()) or self.count)
    ns.Refresh()
  end)
  box:SetScript("OnEnterPressed", box.ClearFocus)
  box:SetScript("OnEscapePressed", function(self)
    self:SetText(tostring(self.count))
    self:ClearFocus()
  end)

  local function Step(delta)
    return function()
      if box:HasFocus() then box:ClearFocus() end
      Commit(box.count + delta * (IsShiftKeyDown() and 10 or 1))
    end
  end
  box.minus = ns.CreateRowButton(parent, "-", "One less (Shift: 10)", Step(-1))
  box.minus:SetPoint("RIGHT", box, "LEFT", -6, 0)
  box.plus = ns.CreateRowButton(parent, "+", "One more (Shift: 10)", Step(1))
  box.plus:SetPoint("LEFT", box, "RIGHT", 1, 0)
  box:SetCount(1)
  return box
end

-- A scrolling list of same-height rows. build(row) runs once per row, update(row, data) whenever it
-- shows other data. Call list:SetItems with an array of tables.
function ns.CreateList(parent, rowHeight, build, update)
  local list = CreateFrame("Frame", nil, parent, "WowScrollBoxList")
  local bar = CreateFrame("EventFrame", nil, parent, "MinimalScrollBar")
  bar:SetPoint("TOPLEFT", list, "TOPRIGHT", 6, -2)
  bar:SetPoint("BOTTOMLEFT", list, "BOTTOMRIGHT", 6, 2)

  local view = CreateScrollBoxListLinearView()
  view:SetElementExtent(rowHeight)
  view:SetElementInitializer("Button", function(row, data)
    if not row.built then
      row.built = true
      row.selected = row:CreateTexture(nil, "BACKGROUND")
      row.selected:SetAllPoints()
      row.selected:SetColorTexture(1, 0.82, 0, 0.18)
      row.selected:Hide()
      local highlight = row:CreateTexture(nil, "HIGHLIGHT")
      highlight:SetAllPoints()
      highlight:SetColorTexture(1, 1, 1, 0.08)
      build(row)
    end
    row.data = data
    update(row, data)
  end)
  ScrollUtil.InitScrollBoxListWithScrollBar(list, bar, view)

  function list:SetItems(items)
    self:SetDataProvider(CreateDataProvider(items), ScrollBoxConstants.RetainScrollPosition)
  end
  return list
end

-- A dark box behind part of a page.
function ns.CreatePanel(parent)
  local panel = CreateFrame("Frame", nil, parent, "InsetFrameTemplate")
  local shade = panel:CreateTexture(nil, "BACKGROUND", nil, 1)
  shade:SetPoint("TOPLEFT", 3, -3)
  shade:SetPoint("BOTTOMRIGHT", -3, 3)
  shade:SetColorTexture(0, 0, 0, 0.35)
  return panel
end

---------------------------------------------------------------------------
-- Tooltips and links
---------------------------------------------------------------------------

function ns.ShowItemTooltip(owner, itemID, hint)
  GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
  GameTooltip:SetItemByID(itemID)
  if hint then GameTooltip:AddLine(hint, 0.25, 0.85, 0.25, true) end
  GameTooltip:Show()
end

function ns.ShowRecipeTooltip(owner, id, hint)
  local item = ns.ItemOf(id)
  if item then return ns.ShowItemTooltip(owner, item, hint) end
  if not ns.Recipe(id) then return end
  GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
  GameTooltip:SetSpellByID(id)
  if hint then GameTooltip:AddLine(hint, 0.25, 0.85, 0.25, true) end
  GameTooltip:Show()
end

-- Shift-click links the item in chat, Ctrl-click tries it on. Returns true if it did either.
function ns.HandleItemClick(itemID)
  if not itemID or not IsModifiedClick() then return false end
  local _, link = C_Item.GetItemInfo(itemID)
  return link ~= nil and HandleModifiedItemClick(link)
end

function ns.MaterialHint(material)
  local id, hint = ns.ProducerOf(material.itemID), ns.BankHint(material.have, material.bank)
  local price, missing = ns.Price(material.itemID), ns.MissingMaterial(material)
  if price then
    hint = (hint and hint .. "\n" or "") .. "Price for one: " .. ns.MoneyText(price)
    if missing > 0 then
      hint = string.format("%s\nThe %d you don't have: %s", hint, missing, ns.MoneyText(price * missing))
    end
  end
  if ns.MissingMaterial(material) > 0 and id and ns.IsKnown(id) then
    hint = (hint and hint .. "\n" or "") .. "Click to put the missing ones on your shopping list."
  end
  return hint
end

-- The item being dragged, from your bags, bank, equipment or a merchant.
local function DraggedItem()
  local kind, id = GetCursorInfo()
  if kind == "item" then return id end
  if kind == "merchant" then return GetMerchantItemID(id) end
end

-- Covers a panel while an item is being dragged. onDrop(itemID) is called if it's dropped there.
-- Call Update to show or hide it; text() gives its label, or nil if nothing can be dropped now.
function ns.CreateDropTarget(panel, text, onDrop)
  local target = CreateFrame("Button", nil, panel)
  target:SetAllPoints()
  target:SetFrameLevel(panel:GetFrameLevel() + 100) -- above the rows, so they don't catch the drop
  target:Hide()
  local shade = target:CreateTexture(nil, "BACKGROUND")
  shade:SetAllPoints()
  shade:SetColorTexture(0.05, 0.15, 0.05, 0.85)
  local label = ns.CreateText(target, "GameFontNormalLarge", "CENTER")
  label:SetPoint("CENTER")

  local function Drop()
    local itemID = DraggedItem()
    ClearCursor() -- puts it back where it came from
    target:Hide()
    if itemID then onDrop(itemID) end
  end
  target:SetScript("OnReceiveDrag", Drop)
  target:SetScript("OnClick", Drop) -- picked up with a click instead of dragged

  function target:Update()
    local caption = not ns.IsMovingItems() and DraggedItem() and text()
    label:SetText(caption or "")
    self:SetShown(caption ~= nil and caption ~= false)
  end
  return target
end

---------------------------------------------------------------------------
-- Dialogs and menus
---------------------------------------------------------------------------

local function EditBoxOf(dialog) return dialog.GetEditBox and dialog:GetEditBox() or dialog.editBox end

local function AcceptName(dialog, data)
  local name = strtrim(EditBoxOf(dialog):GetText())
  if name ~= "" then data.accept(name) end
end

StaticPopupDialogs.BUSINESSPARTNER_LIST_NAME = {
  text = "Name of the list:",
  button1 = ACCEPT,
  button2 = CANCEL,
  hasEditBox = true,
  maxLetters = 40,
  OnShow = function(dialog, data)
    local box = EditBoxOf(dialog)
    box:SetText(data.name)
    box:HighlightText()
    box:SetFocus()
  end,
  OnAccept = AcceptName,
  EditBoxOnEnterPressed = function(box, data)
    AcceptName(box:GetParent(), data)
    box:GetParent():Hide()
  end,
  EditBoxOnEscapePressed = function(box) box:GetParent():Hide() end,
  timeout = 0,
  whileDead = true,
  hideOnEscape = true,
  preferredIndex = 3,
}

function ns.AskListName(name, accept)
  StaticPopup_Show("BUSINESSPARTNER_LIST_NAME", nil, nil, { name = name, accept = accept })
end

-- Tick the lists the recipe should be on.
function ns.ShowListMenu(owner, id)
  MenuUtil.CreateContextMenu(owner, function(_, root)
    root:CreateTitle("Lists")
    for _, list in ipairs(ns.db.lists) do
      root:CreateCheckbox(list.name,
        function() return ns.ListContains(list, id) end,
        function() ns.ToggleInList(list, id) end)
    end
    root:CreateButton("New list...", function()
      ns.AskListName("", function(name) ns.ToggleInList(ns.CreateRecipeList(name), id) end)
    end)
  end)
end
