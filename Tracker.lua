local _, ns = ...

-- The on-screen tracker: the shopping list's materials, looking like the game's quest tracker.

local WIDTH, HEADER_HEIGHT, LINE_GAP = 250, 32, 4
local TITLE_COLOR = { 0.75, 0.61, 0 }
local TEXT_COLOR = { 0.8, 0.8, 0.8 }
local DONE_COLOR = { 0.6, 0.6, 0.6 }

local tracker, body, minimize, craftButton, status
local lines = {}

local function Font(name, fallback) return _G[name] and name or fallback end

function ns.SetTrackerShown(shown)
  ns.charDB.showTracker = shown
  ns.Refresh()
end

local function CreateLine(index)
  local line = CreateFrame("Button", nil, body)
  line:SetWidth(WIDTH - 10)
  line.text = line:CreateFontString(nil, "ARTWORK", Font("ObjectiveTrackerLineFont", "GameFontHighlight"))
  line.text:SetJustifyH("LEFT")
  line.text:SetPoint("TOPLEFT", 20, 0)
  line.text:SetWidth(WIDTH - 34)
  line.dash = line:CreateFontString(nil, "ARTWORK", Font("ObjectiveTrackerLineFont", "GameFontHighlight"))
  line.dash:SetPoint("TOPLEFT", 10, 0)
  line.dash:SetText("-")
  line.check = line:CreateTexture(nil, "ARTWORK")
  line.check:SetAtlas("ui-questtracker-tracker-check")
  line.check:SetSize(14, 14)
  line.check:SetPoint("TOPLEFT", 3, 0)
  line:SetScript("OnClick", function(self)
    if self.material then
      if not ns.HandleItemClick(self.material.itemID) then ns.ShopForMaterial(self.material) end
    elseif self.recipe then
      ns.ShowRecipe(self.recipe)
    end
  end)
  line:SetScript("OnEnter", function(self)
    if self.material then
      ns.ShowItemTooltip(self, self.material.itemID, ns.MaterialHint(self.material))
    elseif self.recipe then
      ns.ShowRecipeTooltip(self, self.recipe)
    end
  end)
  line:SetScript("OnLeave", GameTooltip_Hide)
  lines[index] = line
  return line
end

-- kind: "title", "open" (with a dash) or "done" (with a check mark)
local function SetLine(index, y, kind, text)
  local line = lines[index] or CreateLine(index)
  local isTitle = kind == "title"
  line.material, line.recipe = nil, nil
  line.text:ClearAllPoints()
  line.text:SetPoint("TOPLEFT", isTitle and 4 or 20, 0)
  line.text:SetText(text)
  line.text:SetTextColor(unpack(isTitle and TITLE_COLOR or kind == "done" and DONE_COLOR or TEXT_COLOR))
  line.dash:SetShown(kind == "open")
  line.dash:SetTextColor(unpack(TEXT_COLOR))
  line.check:SetShown(kind == "done")
  line:SetPoint("TOPLEFT", 0, -y)
  line:SetHeight(math.max(12, line.text:GetStringHeight()))
  line:EnableMouse(not isTitle)
  line:Show()
  return line, y + line:GetHeight() + LINE_GAP
end

local function RefreshLines()
  local index, y = 0, 4
  local function Add(kind, text)
    local line
    index = index + 1
    line, y = SetLine(index, y, kind, text)
    return line
  end

  Add("title", "Items to make")
  for _, entry in ipairs(ns.charDB.shopping) do
    local recipe = ns.Recipe(entry.id)
    Add("open", entry.n .. " " .. (recipe and recipe.name or "Recipe " .. entry.id)).recipe = entry.id
  end
  local materials = ns.Materials()
  if #materials > 0 then
    y = y + 6
    Add("title", "Materials")
    for _, material in ipairs(materials) do
      local done = material.have >= material.need
      local text = string.format("%d/%d %s", math.min(material.have, material.need), material.need,
        ns.ItemName(material.itemID))
      if not done and material.bank > 0 then text = text .. " |cffffd100(" .. material.bank .. " in bank)|r" end
      Add(done and "done" or "open", text).material = material
    end
  end
  for i = index + 1, #lines do lines[i]:Hide() end

  craftButton:SetPoint("TOPLEFT", 6, -y - 4)
  ns.UpdateCraftButton(craftButton, status)
end

function ns.RefreshTracker()
  tracker:SetShown(ns.charDB.showTracker and #ns.charDB.shopping > 0)
  if not tracker:IsShown() then return end
  local minimized = ns.charDB.trackerMinimized
  body:SetShown(not minimized)
  minimize:SetNormalAtlas(minimized and "ui-questtrackerbutton-expand-all" or "ui-questtrackerbutton-collapse-all")
  minimize:SetPushedAtlas(minimized and "ui-questtrackerbutton-expand-all-pressed"
    or "ui-questtrackerbutton-collapse-all-pressed")
  if not minimized then RefreshLines() end
end

local function RestorePosition()
  local position = ns.charDB.trackerPosition
  tracker:ClearAllPoints()
  if position then
    tracker:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", position[1], position[2])
  else
    tracker:SetPoint("LEFT", UIParent, "LEFT", 40, 160) -- clear of the quest tracker on the right
  end
end

function ns.CreateTracker()
  tracker = CreateFrame("Frame", "BusinessPartnerTracker", UIParent)
  tracker:Hide()
  tracker:SetSize(WIDTH, HEADER_HEIGHT)
  tracker:SetFrameStrata("LOW")
  tracker:SetMovable(true)
  tracker:SetClampedToScreen(true)
  tracker:SetDontSavePosition(true) -- saved here instead, by its top left corner
  RestorePosition()

  local header = CreateFrame("Button", nil, tracker)
  header:SetAllPoints()
  local background = header:CreateTexture(nil, "BACKGROUND")
  background:SetAtlas("ui-questtracker-primary-objective-header", true)
  background:SetPoint("CENTER")
  local title = header:CreateFontString(nil, "ARTWORK", Font("ObjectiveTrackerHeaderFont", "GameFontNormal"))
  title:SetPoint("LEFT", 7, 0)
  title:SetText("Shopping list")
  header:RegisterForDrag("LeftButton")
  header:SetScript("OnDragStart", function() tracker:StartMoving() end)
  header:SetScript("OnDragStop", function()
    tracker:StopMovingOrSizing()
    ns.charDB.trackerPosition = { tracker:GetLeft(), tracker:GetTop() }
    RestorePosition() -- anchored by its top, so it grows downwards
  end)
  header:SetScript("OnClick", function() ns.ShowPage(3) end)
  header:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText("Shopping list")
    GameTooltip:AddLine("Click to open, drag to move", 1, 1, 1)
    GameTooltip:Show()
  end)
  header:SetScript("OnLeave", GameTooltip_Hide)

  minimize = CreateFrame("Button", nil, header)
  minimize:SetSize(18, 19)
  minimize:SetPoint("RIGHT", -1, 0)
  minimize:SetScript("OnClick", function()
    ns.charDB.trackerMinimized = not ns.charDB.trackerMinimized or nil
    ns.Refresh()
  end)

  body = CreateFrame("Frame", nil, tracker)
  body:SetPoint("TOPLEFT", tracker, "BOTTOMLEFT")
  body:SetSize(WIDTH, 1)
  craftButton = ns.CreateButton(body, "Craft all", 90, function() ns.CraftNext() end)
  status = ns.CreateText(body)
  status:SetPoint("LEFT", craftButton, "RIGHT", 6, 0)
  status:SetWidth(WIDTH - 106)
end
