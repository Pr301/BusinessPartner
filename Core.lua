local ADDON, ns = ...

-- Saved data, events and the slash command.
--
-- BusinessPartnerDB (account): professions (the recipe catalog), chars (who knows what), lists, keepList.
-- BusinessPartnerCharDB (character): the shopping list, the order of its materials, filters and the tracker's state.

ns.TITLE = "BusinessPartner"

function ns.Print(text) print("|cffffd100" .. ns.TITLE .. ":|r " .. text) end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------

local handlers = {} -- event -> list of functions
local eventFrame = CreateFrame("Frame")
ns.eventFrame = eventFrame
eventFrame:SetScript("OnEvent", function(_, event, ...)
  for _, handler in ipairs(handlers[event]) do handler(...) end
end)

-- With a unit, the handler is only called for that unit's events.
function ns.On(event, handler, unit)
  if not handlers[event] then
    handlers[event] = {}
    if unit then eventFrame:RegisterUnitEvent(event, unit) else eventFrame:RegisterEvent(event) end
  end
  table.insert(handlers[event], handler)
end

---------------------------------------------------------------------------
-- Ordering
---------------------------------------------------------------------------

-- Moves a value in an array to just before another one, or to the end if that's nil or gone.
function ns.MoveBefore(array, value, before)
  if value == before or not tContains(array, value) then return end
  tDeleteItem(array, value)
  table.insert(array, before and tIndexOf(array, before) or #array + 1, value)
  ns.Refresh()
end

---------------------------------------------------------------------------
-- Refreshing
---------------------------------------------------------------------------

local refreshPending = false

-- Redraws whatever is open. Many events arrive in bursts, so they share one redraw.
function ns.Refresh()
  if refreshPending or not ns.db then return end
  refreshPending = true
  C_Timer.After(0.05, function()
    refreshPending = false
    ns.RefreshWindow()
    ns.RefreshTracker()
  end)
end

ns.On("BAG_UPDATE_DELAYED", ns.Refresh)
ns.On("GET_ITEM_INFO_RECEIVED", ns.Refresh) -- names of items the client hadn't loaded yet
ns.On("SKILL_LINES_CHANGED", ns.Refresh)

---------------------------------------------------------------------------
-- Startup
---------------------------------------------------------------------------

local function Defaults(saved, defaults)
  saved = saved or {}
  for key, value in pairs(defaults) do
    if saved[key] == nil then saved[key] = value end
  end
  return saved
end

ns.On("PLAYER_LOGIN", function()
  BusinessPartnerDB = Defaults(BusinessPartnerDB, { professions = {}, chars = {}, lists = {} })
  BusinessPartnerCharDB = Defaults(BusinessPartnerCharDB, {
    shopping = {}, materialOrder = {}, knownOnly = true, showTracker = true,
  })
  ns.db, ns.charDB = BusinessPartnerDB, BusinessPartnerCharDB

  -- First names aren't unique in WoW Forever, so characters are kept by GUID.
  local guid = UnitGUID("player")
  local char = Defaults(ns.db.chars[guid], { known = {} })
  local name, surname = UnitName("player")
  char.name = surname and surname ~= "" and name .. " " .. surname or name
  ns.db.chars[guid] = char
  ns.char = char

  ns.SetUpStars()
  ns.IndexCatalog()
  ns.SetUpKeepList()
  ns.CreateWindow()
  ns.CreateTracker()
  ns.Refresh()
end)

SLASH_BUSINESSPARTNER1 = "/businesspartner"
SLASH_BUSINESSPARTNER2 = "/bp"
SlashCmdList.BUSINESSPARTNER = function(message)
  local command = strtrim(message):lower()
  if command == "" then
    ns.Toggle()
  elseif command == "tracker" then
    ns.SetTrackerShown(not ns.charDB.showTracker)
  else
    ns.Print("/bp opens or closes the window, /bp tracker shows or hides the material tracker.")
  end
end
