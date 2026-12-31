local _, ns = ...

-- Crafts the shopping list. The game only lets addons open a profession or start crafting during a
-- click or key press, so the list can't run unattended: every press of the button does the next step,
-- which is a whole batch of one recipe, or opening the next profession.

local TS = C_TradeSkillUI

local crafting -- { id, left } while a batch started here is running

function ns.CraftingLeft() return crafting and crafting.left end

local function StopCrafting()
  if not crafting then return end
  crafting = nil
  if not ns.IsWindowShown() and not ns.NextStep() then ns.CloseProfession() end -- done, started from the tracker
  ns.Refresh()
end

-- The first tool or place the recipe needs that you don't have, e.g. "Anvil".
local function MissingRequirement(id)
  for _, requirement in ipairs(TS.GetRecipeRequirements(id) or {}) do
    if not requirement.met then return requirement.name end
  end
end
ns.MissingRequirement = MissingRequirement

-- How many batches of the recipe can be started now (0 if none), and a short explanation.
function ns.CraftStatus(id, wanted)
  local recipe = ns.Recipe(id)
  if not recipe then return 0, "Recipe not loaded" end
  if not ns.IsKnown(id) then return 0, "Not known by this character" end
  if recipe.targeted then return 0, "Craft it in the game's window" end
  if ns.IsOnCooldown(id) then return 0, "On cooldown" end
  local count = math.min(ns.CraftableCount(recipe), wanted)
  if count == 0 then
    return 0, ns.CraftableCount(recipe, true) > 0 and "Get the materials from your bank" or "Missing materials"
  end
  -- Only known for sure while the profession is open.
  if ns.OpenSkillLine() == ns.SkillOf(id) then
    local requirement = MissingRequirement(id)
    if requirement then return 0, "Needs " .. requirement end
  end
  if recipe.single then count = 1 end
  if count < wanted and not recipe.single then
    return count, string.format("Materials for %d of %d", count, wanted)
  end
  return count, "Ready"
end

-- What the button does next: { id, skill, count }, or nil and the reason.
-- Finishes everything in the open profession before switching to another.
function ns.NextStep()
  local open, other, reason, toGet = ns.OpenSkillLine(), nil, nil, false
  for _, entry in ipairs(ns.charDB.shopping) do
    local isPlainItem = ns.IsPlainItem(entry.id)
    local recipe = ns.Recipe(entry.id)
    local count, status = ns.CraftStatus(entry.id, recipe and ns.CraftsNeeded(recipe, entry.n) or 0)
    if count > 0 then
      local step = { id = entry.id, skill = ns.SkillOf(entry.id), count = count }
      if step.skill == open then return step end
      other = other or step
    elseif isPlainItem then
      toGet = true
    elseif not reason then
      reason = (recipe and recipe.name .. ": " or "") .. status:sub(1, 1):lower() .. status:sub(2)
    end
  end
  if other then return other end
  return nil, reason or toGet and "The rest has to be bought or gathered" or "The shopping list is empty"
end

-- Crafts a recipe, or opens its profession first. Returns false if it takes another press.
function ns.Craft(id, count)
  if crafting or not ns.OpenProfession(ns.SkillOf(id)) then return false end
  local batch = { id = id, left = count }
  crafting = batch
  C_Timer.After(3, function() -- refused without an event, e.g. because you're moving
    if crafting == batch and not batch.started then StopCrafting() end
  end)
  TS.CraftRecipe(id, count)
  ns.Refresh()
  return true
end

function ns.CraftNext()
  local step, reason = ns.NextStep()
  if not step then return ns.Print(reason .. ".") end
  if ns.OpenSkillLine() ~= step.skill then
    if not ns.OpenProfession(step.skill) then return end
    step = ns.NextStep() -- now that it's open, we know about missing tools
    if not step or ns.OpenSkillLine() ~= step.skill then return end
  end
  ns.Craft(step.id, step.count)
end

---------------------------------------------------------------------------
-- Following along
---------------------------------------------------------------------------

local function IsSecret(value) return issecretvalue and issecretvalue(value) end

ns.On("UNIT_SPELLCAST_START", function(_, _, spellID)
  if crafting and not IsSecret(spellID) and spellID == crafting.id then crafting.started = true end
end, "player")

-- Counts every craft of something on the list, including ones made in the game's own window.
ns.On("UNIT_SPELLCAST_SUCCEEDED", function(_, _, spellID)
  if not ns.db or IsSecret(spellID) then return end
  local remaining = ns.ShoppingCount(spellID)
  if remaining > 0 then
    local recipe = ns.Recipe(spellID)
    ns.SetShoppingCount(spellID, remaining - (recipe and recipe.min or 1))
    if #ns.charDB.shopping == 0 then ns.Print("Everything on your shopping list is done.") end
  end
  if crafting and spellID == crafting.id then
    crafting.started = true
    crafting.left = crafting.left - 1
    if crafting.left <= 0 then StopCrafting() end
  end
end, "player")

local function OnCastStopped(_, _, spellID)
  if crafting and not IsSecret(spellID) and spellID == crafting.id then StopCrafting() end
end
ns.On("UNIT_SPELLCAST_FAILED", OnCastStopped, "player")
ns.On("UNIT_SPELLCAST_INTERRUPTED", OnCastStopped, "player")

ns.On("UPDATE_TRADESKILL_CAST_STOPPED", function()
  local batch = crafting
  C_Timer.After(0.5, function()
    if batch and crafting == batch and TS.GetRemainingRecasts() == 0 then StopCrafting() end
  end)
end)
