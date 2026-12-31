local _, ns = ...

-- The main window with its three tabs.

ns.LISTS_PAGE, ns.SHOPPING_PAGE, ns.RECIPES_PAGE = 1, 2, 3 -- in the order of the tabs; opens on the first

local frame
local pages = {}

function ns.IsWindowShown() return frame:IsShown() end

function ns.RefreshWindow()
  if not frame:IsShown() or ns.IsEditing() then return end
  pages[frame.selectedTab]:Refresh()
end

function ns.ShowPage(index)
  frame:Show()
  PanelTemplates_SetTab(frame, index)
  for i, page in ipairs(pages) do page:SetShown(i == index) end
  pages[index]:Refresh()
end

function ns.CreateWindow()
  frame = CreateFrame("Frame", "BusinessPartnerFrame", UIParent, "PortraitFrameTemplate")
  frame:Hide()
  frame:SetSize(840, 580)
  frame:SetPoint("CENTER")
  frame:SetFrameStrata("MEDIUM")
  frame:SetToplevel(true)
  frame:SetClampedToScreen(true)
  frame:EnableMouse(true)
  frame:SetMovable(true)
  frame:RegisterForDrag("LeftButton")
  frame:SetScript("OnDragStart", frame.StartMoving)
  frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
  frame:SetPortraitToAsset("Interface\\Icons\\INV_Misc_Note_01")
  frame:SetTitle(ns.TITLE)
  table.insert(UISpecialFrames, "BusinessPartnerFrame") -- Escape closes it

  for i, tab in ipairs({
    { "Lists", ns.CreateListsPage },
    { "Shopping list", ns.CreateShoppingPage },
    { "Recipes", ns.CreateRecipesPage },
  }) do
    local page = tab[2](frame)
    page:SetPoint("TOPLEFT", 0, -60)
    page:SetPoint("BOTTOMRIGHT")
    pages[i] = page
    local button = CreateFrame("Button", "BusinessPartnerFrameTab" .. i, frame, "PanelTabButtonTemplate")
    button:SetID(i)
    button:SetText(tab[1])
    button:SetScript("OnClick", function()
      PlaySound(SOUNDKIT.IG_CHARACTER_INFO_TAB)
      ns.ShowPage(i)
    end)
    if i == 1 then button:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", 11, 2) end
  end
  PanelTemplates_SetNumTabs(frame, #pages)
  PanelTemplates_SetTab(frame, 1)
  for i, page in ipairs(pages) do page:SetShown(i == 1) end

  frame:SetScript("OnShow", function()
    PlaySound(SOUNDKIT.IG_CHARACTER_INFO_OPEN)
    ns.Refresh()
  end)
  frame:SetScript("OnHide", function()
    PlaySound(SOUNDKIT.IG_CHARACTER_INFO_CLOSE)
    -- Closing the profession would stop the batch, and the tracker still needs it.
    if not ns.CraftingLeft() then ns.CloseProfession() end
  end)
end

function ns.Toggle() frame:SetShown(not frame:IsShown()) end
BusinessPartner_Toggle = ns.Toggle -- for the addon compartment (## AddonCompartmentFunc)
