local _, ns = ...

-- Building blocks shared by the pages.

-- In the order of Enum.TradeskillRelativeDifficulty: orange, yellow, green, and white instead of gray.
local DIFFICULTY_COLORS = { [0] = { 1, 0.5, 0.25 }, { 1, 1, 0 }, { 0.25, 0.75, 0.25 }, { 1, 1, 1 } }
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

local editing -- the number box being typed in

-- Lists are rebuilt on every refresh, which would interrupt typing, so pages wait while this is true.
local dragging = false -- a row is being moved; see MakeSortable

function ns.IsEditing() return editing ~= nil or dragging end

-- Clicking elsewhere doesn't end typing by itself, so buttons do this first to use the number typed.
local function FinishEditing()
  if editing then editing:ClearFocus() end
end

function ns.CreateButton(parent, text, width, onClick)
  local button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
  button:SetSize(width, 22)
  button:SetText(text)
  button:SetScript("OnClick", function()
    FinishEditing()
    onClick(button)
  end)
  return button
end

-- An icon to use inside a text: one of the addon's own (see the Icons folder), or an item icon of the game,
-- which gets its border cut off.
function ns.IconText(name, size)
  return string.format("|TInterface\\AddOns\\BusinessPartner\\Icons\\%s:%d:%d|t", name, size, size)
end
function ns.ItemIconText(name, size)
  return string.format("|TInterface\\Icons\\%s:%d:%d:0:0:64:64:5:59:5:59|t", name, size, size)
end

-- A button with icons as its text, explained by a tooltip. hint() can return a second, red line. The
-- description can also be a function that returns it.
function ns.CreateIconButton(parent, text, width, title, description, onClick, hint)
  local button = ns.CreateButton(parent, text, width, onClick)
  button:SetMotionScriptsWhileDisabled(true)
  button:HookScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText(title)
    local text = type(description) == "function" and description() or description
    if type(text) == "string" then GameTooltip:AddLine(text, 1, 1, 1, true) end
    local warning = hint and hint()
    if warning then GameTooltip:AddLine(warning, 1, 0.4, 0.35) end
    GameTooltip:Show()
  end)
  button:HookScript("OnLeave", GameTooltip_Hide)
  -- Icons in a text don't turn gray by themselves.
  button:HookScript("OnDisable", function(self) self:SetAlpha(0.5) end)
  button:HookScript("OnEnable", function(self) self:SetAlpha(1) end)
  return button
end

function ns.CreateCheckbox(parent, text, onClick)
  local box = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
  box:SetSize(24, 24)
  local label = ns.CreateText(box)
  label:SetPoint("LEFT", box, "RIGHT", 2, 0)
  label:SetText(text)
  box:SetHitRectInsets(0, -label:GetStringWidth() - 4, 0, 0)
  box:SetScript("OnClick", function(self)
    FinishEditing()
    onClick(self:GetChecked())
  end)
  return box
end

-- A flat text button for list rows.
function ns.CreateRowButton(row, text, tooltip, onClick)
  local button = CreateFrame("Button", nil, row)
  button:SetSize(20, 20)
  button:SetNormalFontObject("GameFontNormal")
  button:SetHighlightFontObject("GameFontHighlight")
  button:SetText(text)
  button:SetScript("OnClick", function()
    FinishEditing()
    onClick(row)
  end)
  button:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(tooltip)
    GameTooltip:Show()
  end)
  button:SetScript("OnLeave", GameTooltip_Hide)
  return button
end

-- A box to type a number in. onChange(n) is called when a different number has been entered.
function ns.CreateNumberBox(parent, minimum, onChange)
  local box = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
  box:SetSize(36, 20)
  box:SetAutoFocus(false)
  box:SetNumeric(true)
  box:SetMaxLetters(4)
  box:SetJustifyH("CENTER")

  function box:SetCount(n)
    self.count = n
    self:SetText(tostring(n))
  end
  function box:Commit(n)
    n = math.max(minimum, n)
    local changed = n ~= self.count
    self:SetCount(n)
    if changed and onChange then onChange(n) end
  end

  box:SetScript("OnEditFocusGained", function(self)
    editing = self
    self:HighlightText()
  end)
  box:SetScript("OnEditFocusLost", function(self)
    editing = nil
    self:HighlightText(0, 0)
    self:Commit(tonumber(self:GetText()) or self.count)
    ns.Refresh()
  end)
  box:SetScript("OnEnterPressed", box.ClearFocus)
  box:SetScript("OnEscapePressed", function(self)
    self:SetText(tostring(self.count))
    self:ClearFocus()
  end)

  box:SetCount(minimum)
  return box
end

-- A number box with - and + buttons, for at least 1.
function ns.CreateCountBox(parent, onChange)
  local box = ns.CreateNumberBox(parent, 1, onChange)
  local function Step(delta)
    return function()
      box:Commit(box.count + delta * (IsShiftKeyDown() and 10 or 1))
    end
  end
  box.minus = ns.CreateRowButton(parent, "-", "One less (Shift: 10)", Step(-1))
  box.minus:SetPoint("RIGHT", box, "LEFT", -6, 0)
  box.plus = ns.CreateRowButton(parent, "+", "One more (Shift: 10)", Step(1))
  box.plus:SetPoint("LEFT", box, "RIGHT", 1, 0)
  return box
end

-- Gives a row its highlight and row.selected, a texture to show while it's selected.
function ns.StyleRow(row)
  row.selected = row:CreateTexture(nil, "BACKGROUND")
  row.selected:SetAllPoints()
  row.selected:SetColorTexture(1, 0.82, 0, 0.18)
  row.selected:Hide()
  local highlight = row:CreateTexture(nil, "HIGHLIGHT")
  highlight:SetAllPoints()
  highlight:SetColorTexture(1, 1, 1, 0.08)
  row:SetScript("PreClick", FinishEditing) -- before the click selects something else
end

local SCROLL_EDGE, SCROLL_DELAY = 14, 0.15 -- dragging this close to the edge scrolls
local DROP_MARGIN = 30 -- dropping further away than this cancels

-- Lets rows be dragged to another place. Returns a function to call for each new row.
--
-- The page isn't redrawn while dragging. Scrolling can hand the dragged row to other data, so the drop is
-- noticed by watching the mouse button instead of with the row's OnDragStop.
local function MakeSortable(list, onMove)
  local marker = CreateFrame("Frame", nil, list) -- shown while dragging
  marker:SetFrameLevel(list:GetFrameLevel() + 50)
  marker:SetHeight(2)
  marker:Hide()
  local line = marker:CreateTexture(nil, "OVERLAY")
  line:SetAllPoints()
  line:SetColorTexture(1, 0.82, 0)

  local dragged, target, scrollWait -- target: index to drop before, or nil if the cursor is elsewhere

  -- Finds the gap nearest to the cursor and puts the line there.
  local function UpdateTarget(y)
    local below, belowRow, last, lastRow
    for _, row in list:EnumerateFrames() do
      row:SetAlpha(row.data == dragged and 0.4 or 1)
      local index = tIndexOf(list.items, row.data)
      local _, center = row:GetCenter()
      if index and center then
        if center < y and (not below or index < below) then below, belowRow = index, row end
        if not last or index > last then last, lastRow = index, row end
      end
    end
    target = below or last and last + 1
    marker:ClearAllPoints()
    local row, edge = belowRow or lastRow, belowRow and "TOP" or "BOTTOM"
    if row then
      marker:SetPoint(edge .. "LEFT", row, edge .. "LEFT")
      marker:SetPoint(edge .. "RIGHT", row, edge .. "RIGHT")
    end
  end

  marker:SetScript("OnUpdate", function(self, elapsed)
    if not IsMouseButtonDown("LeftButton") then
      local data, index = dragged, target
      self:Hide()
      if index then onMove(data, list.items[index]) end
      return
    end
    local _, y = GetCursorPosition()
    y = y / list:GetEffectiveScale()
    local isOver = list:IsMouseOver(DROP_MARGIN, -DROP_MARGIN, -DROP_MARGIN, DROP_MARGIN)
    line:SetShown(isOver)
    UpdateTarget(y)
    if not isOver then
      target = nil
      return
    end
    scrollWait = scrollWait - elapsed
    if scrollWait <= 0 then
      scrollWait = SCROLL_DELAY
      if y > list:GetTop() - SCROLL_EDGE then
        list:ScrollDecrease()
      elseif y < list:GetBottom() + SCROLL_EDGE then
        list:ScrollIncrease()
      end
    end
  end)
  marker:SetScript("OnHide", function(self) -- dropped, or the window was closed
    self:Hide()
    dragged, target, dragging = nil, nil, false
    for _, row in list:EnumerateFrames() do row:SetAlpha(1) end
    ns.Refresh()
  end)

  return function(row)
    row:RegisterForDrag("LeftButton")
    row:SetScript("OnDragStart", function(self)
      FinishEditing()
      GameTooltip:Hide()
      dragged, target, scrollWait, dragging = self.data, nil, SCROLL_DELAY, true
      marker:Show()
    end)
  end
end

-- A scrolling list of same-height rows. build(row) runs once per row, update(row, data) whenever it
-- shows other data. Call list:SetItems with an array of tables.
-- With onMove, rows can be dragged; it's called with the data of the row and of the one it was dropped
-- before, which is nil at the end.
function ns.CreateList(parent, rowHeight, build, update, onMove)
  local list = CreateFrame("Frame", nil, parent, "WowScrollBoxList")
  local bar = CreateFrame("EventFrame", nil, parent, "MinimalScrollBar")
  bar:SetPoint("TOPLEFT", list, "TOPRIGHT", 6, -2)
  bar:SetPoint("BOTTOMLEFT", list, "BOTTOMRIGHT", 6, 2)

  local setUpDragging = onMove and MakeSortable(list, onMove)
  local view = CreateScrollBoxListLinearView()
  view:SetElementExtent(rowHeight)
  view:SetElementInitializer("Button", function(row, data)
    if not row.built then
      row.built = true
      ns.StyleRow(row)
      build(row)
      if setUpDragging then setUpDragging(row) end
    end
    row.data = data
    row:SetAlpha(1)
    update(row, data)
  end)
  ScrollUtil.InitScrollBoxListWithScrollBar(list, bar, view)

  function list:SetItems(items)
    self.items = items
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
  local price = ns.Price(material.itemID)
  if price then hint = (hint and hint .. "\n" or "") .. "Price for one: " .. ns.MoneyText(price) end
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
    if ns.ItemOf(id) then -- an enchant can't be in your bags
      local list = ns.db.keepList
      root:CreateCheckbox(list.name,
        function() return ns.ListContains(list, id) end,
        function() ns.ToggleInList(list, id) end)
    end
    root:CreateButton("New list...", function()
      ns.AskListName("", function(name) ns.ToggleInList(ns.CreateRecipeList(name), id) end)
    end)
  end)
end
