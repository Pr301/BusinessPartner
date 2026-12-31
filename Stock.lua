local _, ns = ...

-- Counts what this character has in their bags and bank.
--
-- The game can count bank items from anywhere, which is also what Bagnon shows for the character you're
-- playing. If it reports none while you're away from the bank, Bagnon's saved copy is used. That copy is
-- only updated when you leave the bank, so it isn't used while you're there.

local FIRST_BANK_TAB, LAST_BANK_TAB = Enum.BagIndex.CharacterBankTab_1, Enum.BagIndex.CharacterBankTab_9

local savedBank -- item ID -> count, read from Bagnon when first needed

-- BrotherBags = { [realm or ruleset] = { ["First Surname"] = { [bag] = { items = { [slot] = item } } } } }
local function FindSavedCharacter()
  local found
  for realm, characters in pairs(BrotherBags or {}) do
    if realm ~= "account" and realm ~= "forever" then -- "forever" holds data from older versions
      local character = characters[ns.char.name]
      if character and found then return end -- same name on two rulesets: don't guess
      found = character or found
    end
  end
  return found
end

local function ReadSavedBank()
  local counts, character = {}, FindSavedCharacter()
  for tab = FIRST_BANK_TAB, LAST_BANK_TAB do
    local bag = character and character[tab]
    for _, item in pairs(bag and bag.items or {}) do
      -- "id", "id;count" or "id:bonuses...;count"
      local itemID = tonumber(item:match("^%d+"))
      if itemID then counts[itemID] = (counts[itemID] or 0) + (tonumber(item:match(";(%d+)$")) or 1) end
    end
  end
  return counts
end

function ns.CountInBags(itemID) return C_Item.GetItemCount(itemID) end

function ns.CountInBank(itemID)
  local count = C_Item.GetItemCount(itemID, true, false, true) - C_Item.GetItemCount(itemID)
  -- Crafting can use up bank items from afar if the game allows it, so then the saved copy is no good.
  if count > 0 or C_Bank.CanViewBank(Enum.BankType.Character) or ReagentsFromBankAllowed() then return count end
  savedBank = savedBank or ReadSavedBank()
  return savedBank[itemID] or 0
end

-- What a craft can use right now. Includes the bank if the game lets you craft from it.
function ns.CountItems(reagent)
  local count = 0
  for i = 2, #reagent do count = count + ItemUtil.GetCraftingReagentCount(reagent[i]) end
  return count
end

-- What's in the bank on top of that, and has to be fetched first.
function ns.CountToFetch(reagent)
  if ReagentsFromBankAllowed() then return 0 end
  local count = 0
  for i = 2, #reagent do count = count + ns.CountInBank(reagent[i]) end
  return count
end

ns.On("BANKFRAME_OPENED", ns.Refresh)
ns.On("BANKFRAME_CLOSED", function()
  C_Timer.After(1, function() -- after Bagnon has saved it
    savedBank = nil
    ns.Refresh()
  end)
end)
