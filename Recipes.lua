local _, ns = ...

-- The recipe catalog. The game only lists a profession's recipes while that profession is open, so
-- they're saved when that happens and can be browsed at any time, from any character.
--
-- professions[skillLine] = { name, icon, categories = { [id] = { name, order } }, recipes = { [id] = recipe } }
-- recipe = { name, icon, category, item, min, max, reagents = { { n, itemID, ... } }, targeted, single }
--   reagents: n items of any mix of the listed item IDs
--   targeted: has to be made in the game's own window, because it needs a target or a choice of parts
--   single: can't be queued more than once

local TS = C_TradeSkillUI

local professionOf = {} -- recipe ID -> skill line
local producers = {}    -- item ID -> recipe IDs that make it
local scanned = {}      -- recipes read since login; the rest may be from an older game version

local function Index(id, skill, recipe)
  if professionOf[id] then return end
  professionOf[id] = skill
  if recipe.item then
    producers[recipe.item] = producers[recipe.item] or {}
    table.insert(producers[recipe.item], id)
  end
end

function ns.IndexCatalog()
  for skill, profession in pairs(ns.db.professions) do
    for id, recipe in pairs(profession.recipes) do Index(id, skill, recipe) end
  end
end

---------------------------------------------------------------------------
-- Looking things up
---------------------------------------------------------------------------

function ns.SkillOf(id) return professionOf[id] end

function ns.Recipe(id)
  local skill = professionOf[id]
  return skill and ns.db.professions[skill].recipes[id]
end

-- The recipe's difficulty for this character, or nil if they don't know it.
function ns.Difficulty(id)
  local known = ns.char.known[professionOf[id]]
  return known and known[id]
end

function ns.IsKnown(id) return ns.Difficulty(id) ~= nil end

function ns.IsKnownByAnyone(id)
  local skill = professionOf[id]
  for _, char in pairs(ns.db.chars) do
    if char.known[skill] and char.known[skill][id] then return true end
  end
  return false
end

-- Names of all characters on the account who know the recipe.
function ns.KnownBy(id)
  local names, skill = {}, professionOf[id]
  for _, char in pairs(ns.db.chars) do
    if char.known[skill] and char.known[skill][id] then table.insert(names, char.name) end
  end
  table.sort(names)
  return names
end

-- Stars are shared by all your characters. The game's own favorites are added to them, but only work for
-- known recipes while their profession is open, so starring here doesn't change the game's.
-- starred[id] = true, or false if the star was removed, which keeps a game favorite from bringing it back.
function ns.IsStarred(id) return ns.db.starred[id] == true end

function ns.SetStarred(id, isStarred)
  ns.db.starred[id] = isStarred
  ns.Refresh()
end

-- A recipe that makes the item, preferring one this character knows.
function ns.ProducerOf(itemID)
  local ids = producers[itemID]
  if not ids then return end
  for _, id in ipairs(ids) do
    if ns.IsKnown(id) then return id end
  end
  for _, id in ipairs(ids) do
    if ns.ExistsInForever(id) then return id end
  end
end

-- The same, but only if one of your characters knows a recipe.
function ns.KnownProducerOf(itemID)
  local id = ns.ProducerOf(itemID)
  if not id or ns.IsKnown(id) then return id end
  for _, other in ipairs(producers[itemID]) do
    if ns.IsKnownByAnyone(other) then return other end
  end
end

function ns.ItemName(itemID)
  local name = C_Item.GetItemNameByID(itemID)
  if name then return name end
  C_Item.RequestLoadItemDataByID(itemID) -- GET_ITEM_INFO_RECEIVED redraws when it arrives
  return "Item " .. itemID
end

-- How many times the recipe can be made with what you carry, or also with what's in the bank.
function ns.CraftableCount(recipe, withBank)
  local count = math.huge
  for _, reagent in ipairs(recipe.reagents) do
    local have = ns.CountItems(reagent) + (withBank and ns.CountToFetch(reagent) or 0)
    count = math.min(count, math.floor(have / reagent[1]))
  end
  return count
end

function ns.IsOnCooldown(id)
  local cooldown, _, charges = TS.GetRecipeCooldown(id)
  return cooldown ~= nil and (charges or 0) == 0
end

-- This character's professions that have recipes, as { skill, name, icon }.
function ns.OwnProfessions()
  local result = {}
  local indexes = { GetProfessions() }
  for i = 1, 7 do -- has gaps
    if indexes[i] then
      local name, icon, _, _, spells, offset, skill = GetProfessionInfo(indexes[i])
      local spell = spells > 0 and C_SpellBook.GetSpellBookItemInfo(offset + 1, Enum.SpellBookSpellBank.Player)
      if spell and spell.spellID and TS.CanTradeSkillShowCraftingUI(spell.spellID) then
        table.insert(result, { skill = skill, name = name, icon = icon })
      end
    end
  end
  return result
end

-- This character's professions, followed by the ones saved from other characters.
function ns.AllProfessions()
  local result, seen, others = ns.OwnProfessions(), {}, {}
  for _, profession in ipairs(result) do
    profession.own = true
    seen[profession.skill] = true
  end
  for skill, saved in pairs(ns.db.professions) do
    if not seen[skill] then
      table.insert(others, { skill = skill, name = saved.name, icon = saved.icon, own = ns.char.known[skill] ~= nil })
    end
  end
  table.sort(others, function(a, b) return a.name < b.name end)
  tAppendAll(result, others)
  return result
end

---------------------------------------------------------------------------
-- Reading the open profession
---------------------------------------------------------------------------

-- Someone else's profession, opened from a chat link or the guild list.
local function IsForeign()
  return TS.IsTradeSkillLinked() or TS.IsTradeSkillGuild() or TS.IsTradeSkillGuildMember()
end

-- The skill line of your own profession that's open and loaded, if any.
function ns.OpenSkillLine()
  if IsForeign() or TS.IsNPCCrafting() or TS.IsRuneforging() then return end
  if not TS.IsTradeSkillReady() or TS.IsDataSourceChanging() then return end
  local info = TS.GetBaseProfessionInfo()
  if info and info.professionID ~= 0 then return info.professionID end
end

local function ReadReagents(schematic)
  local reagents, needsChoice = {}, false
  for _, slot in ipairs(schematic.reagentSlotSchematics) do
    if slot.required then
      if slot.dataSlotType ~= Enum.TradeskillSlotDataType.Reagent then needsChoice = true end
      local reagent = { slot.quantityRequired }
      for _, option in ipairs(slot.reagents) do
        if option.itemID then table.insert(reagent, option.itemID) end
      end
      if #reagent > 1 then table.insert(reagents, reagent) end
    end
  end
  return reagents, needsChoice
end

-- Also gives a key that sorts categories the way the game does: by their parents first.
local function ReadCategory(categoryID)
  local info = TS.GetCategoryInfo(categoryID)
  if not info then return end
  local order, parent = string.format("%05d", info.uiOrder or 0), info.parentCategoryID
  while parent do
    local parentInfo = TS.GetCategoryInfo(parent)
    if not parentInfo then break end
    order = string.format("%05d", parentInfo.uiOrder or 0) .. order
    parent = parentInfo.parentCategoryID
  end
  return { name = info.name, order = order }
end

local function ReadRecipe(id, info)
  local schematic = TS.GetRecipeSchematic(id, false)
  local reagents, needsChoice = ReadReagents(schematic)
  local isItem = schematic.recipeType == Enum.TradeskillRecipeType.Item
  return {
    name = info.name,
    icon = info.icon or schematic.icon,
    category = info.categoryID,
    item = isItem and schematic.outputItemID or nil,
    min = math.max(1, schematic.quantityMin),
    max = math.max(1, schematic.quantityMax),
    reagents = reagents,
    targeted = not isItem or needsChoice or nil,
    single = not info.canCreateMultiple or nil,
  }
end

-- Forgets what this character knew in professions they've since dropped.
local function PruneDropped(openSkill)
  local kept = { [openSkill] = true }
  for _, profession in ipairs(ns.OwnProfessions()) do kept[profession.skill] = true end
  for skill in pairs(ns.char.known) do
    if not kept[skill] then ns.char.known[skill] = nil end
  end
end

local function Scan()
  if not ns.db or TS.IsNPCCrafting() or TS.IsRuneforging() then return end
  if not TS.IsTradeSkillReady() or TS.IsDataSourceChanging() then return end
  local info = TS.GetBaseProfessionInfo()
  if not info or info.professionID == 0 then return end

  local skill = info.professionID
  local profession = ns.db.professions[skill] or { categories = {}, recipes = {} }
  local known, count = {}, 0
  profession.name = info.professionName
  profession.icon = TS.GetTradeSkillTexture(skill)

  -- All recipes, whatever the game window's filters are set to.
  for _, id in ipairs((TS.GetAllRecipeIDs or TS.GetFilteredRecipeIDs)()) do
    local recipeInfo = TS.GetRecipeInfo(id)
    if recipeInfo and not (recipeInfo.isRecraft or recipeInfo.isDummyRecipe or recipeInfo.isGatheringRecipe) then
      if not scanned[id] then
        scanned[id] = true
        profession.recipes[id] = ReadRecipe(id, recipeInfo)
        if not profession.categories[recipeInfo.categoryID] then
          profession.categories[recipeInfo.categoryID] = ReadCategory(recipeInfo.categoryID)
        end
      end
      Index(id, skill, profession.recipes[id])
      if recipeInfo.favorite and ns.db.starred[id] == nil and not IsForeign() then ns.db.starred[id] = true end
      if recipeInfo.learned then
        known[id] = recipeInfo.canSkillUp and recipeInfo.relativeDifficulty or Enum.TradeskillRelativeDifficulty.Trivial
      end
      count = count + 1
    end
  end

  if count == 0 then return end -- not loaded yet
  ns.db.professions[skill] = profession
  if not IsForeign() then
    ns.char.known[skill] = known
    PruneDropped(skill)
  end
  ns.Refresh()
end

local scanPending = false
local function QueueScan()
  if scanPending then return end
  scanPending = true
  C_Timer.After(0.1, function()
    scanPending = false
    Scan()
  end)
end

ns.On("TRADE_SKILL_LIST_UPDATE", QueueScan)
ns.On("TRADE_SKILL_FAVORITES_CHANGED", function(isFavorite, id) ns.SetStarred(id, isFavorite) end)

---------------------------------------------------------------------------
-- Opening a profession without the game's own window
---------------------------------------------------------------------------

local muted -- frames that would react to the profession opening by showing the game's window
local openedHere = false

local function Unmute()
  if not muted then return end
  for _, frame in ipairs(muted) do frame:RegisterEvent("TRADE_SKILL_SHOW") end
  muted = nil
end

local function Mute()
  if muted or not GetFramesRegisteredForEvent or (ProfessionsFrame and ProfessionsFrame:IsShown()) then return end
  muted = {}
  for _, frame in ipairs({ GetFramesRegisteredForEvent("TRADE_SKILL_SHOW") }) do
    if frame ~= ns.eventFrame and not frame:IsForbidden() then
      frame:UnregisterEvent("TRADE_SKILL_SHOW")
      table.insert(muted, frame)
    end
  end
  C_Timer.After(2, Unmute) -- in case it never opens
end

-- After the event has gone out, so the muted frames don't get this one.
ns.On("TRADE_SKILL_SHOW", function() C_Timer.After(0, Unmute) end)

ns.On("TRADE_SKILL_CLOSE", function()
  openedHere = false
  ns.Refresh()
end)

-- The game only allows this during a click or key press. Returns true if the profession is ready now;
-- usually it takes a moment and TRADE_SKILL_LIST_UPDATE follows.
function ns.OpenProfession(skill)
  if ns.OpenSkillLine() == skill then return true end
  Mute()
  if TS.OpenTradeSkill(skill) == false then
    Unmute()
    return false
  end
  openedHere = true
  return ns.OpenSkillLine() == skill
end

-- Closes a profession that was opened from here, unless the game's window is using it.
function ns.CloseProfession()
  if not openedHere then return end
  openedHere = false
  if not (ProfessionsFrame and ProfessionsFrame:IsShown()) then TS.CloseTradeSkill() end
end
