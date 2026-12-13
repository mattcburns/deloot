local ADDON_NAME = ...
local DISENCHANT_SPELL_ID = 13262
local LOOT_WINDOW_TIMEOUT = 1.5 -- seconds after Disenchant cast finishes to catch the loot window

BINDING_HEADER_DELOOT = "deloot"
BINDING_NAME_DELOOT_TOGGLE = "Toggle Disenchant Auto-Loot"
BINDING_NAME_DELOOT_TOGGLE_SHIFTCLICK = "Toggle Shift + Right-Click Disenchant"

local db = {
    enabled = true,
    shiftClick = true,
    showMinimap = true,
    minimapAngle = 225,
}

local disenchantExpireTime = 0
local isDisenchanting = false
local pendingTimer = nil

-- Compatibility helpers
local function GetDisenchantIcon()
    if C_Spell and C_Spell.GetSpellTexture then
        local tex = C_Spell.GetSpellTexture(DISENCHANT_SPELL_ID)
        if tex then
            return tex
        end
    end
    if GetSpellTexture then
        local tex = GetSpellTexture(DISENCHANT_SPELL_ID)
        if tex then
            return tex
        end
    end
    return "Interface\\Icons\\INV_Enchant_Disenchant"
end

local function GetDisenchantSpellName()
    if C_Spell and C_Spell.GetSpellName then
        local name = C_Spell.GetSpellName(DISENCHANT_SPELL_ID)
        if name then
            return name
        end
    end
    if GetSpellInfo then
        local name = GetSpellInfo(DISENCHANT_SPELL_ID)
        if name then
            return name
        end
    end
    return "Disenchant"
end

local function GetContainerItemLinkCompat(bag, slot)
    if C_Container and C_Container.GetContainerItemLink then
        return C_Container.GetContainerItemLink(bag, slot)
    end
    if GetContainerItemLink then
        return GetContainerItemLink(bag, slot)
    end
    return nil
end

local function IsContainerItemLockedCompat(bag, slot)
    if C_Container and C_Container.GetContainerItemInfo then
        local info = C_Container.GetContainerItemInfo(bag, slot)
        return info and info.isLocked or false
    end
    if GetContainerItemInfo then
        local _, _, locked = GetContainerItemInfo(bag, slot)
        return locked and true or false
    end
    return false
end

local function GetItemInfoCompat(itemLink)
    if C_Item and C_Item.GetItemInfo then
        return C_Item.GetItemInfo(itemLink)
    end
    if GetItemInfo then
        return GetItemInfo(itemLink)
    end
    return nil
end

local function GetHoveredFrame()
    if GetMouseFoci then
        local foci = GetMouseFoci()
        if foci and foci[1] then
            return foci[1]
        end
    end
    if GetMouseFocus then
        return GetMouseFocus()
    end
    return nil
end

-- Auto-loot state helpers
local function CancelPendingTimer()
    if pendingTimer then
        pendingTimer:Cancel()
        pendingTimer = nil
    end
end

local function ResetDisenchantState()
    isDisenchanting = false
    disenchantExpireTime = 0
    CancelPendingTimer()
end

local function LootAllSlots()
    local numItems = GetNumLootItems()
    for i = numItems, 1, -1 do
        local icon = GetLootSlotInfo(i)
        if icon then
            LootSlot(i)
        end
    end
end

local function PrintStatus()
    local lootState = db.enabled and "|cff00ff00Enabled|r" or "|cffff4040Disabled|r"
    local clickState = db.shiftClick and "|cff00ff00Enabled|r" or "|cffff4040Disabled|r"
    print("|cffb366ffdeloot:|r Auto-loot " .. lootState .. " | Shift+Right-Click DE " .. clickState)
end

-- Shift + Right-Click Disenchant secure overlay
local NON_DISENCHANTABLE_EQUIP_LOCS = {
    [""] = true,
    INVTYPE_BAG = true,
    INVTYPE_QUIVER = true,
    INVTYPE_TABARD = true,
    INVTYPE_BODY = true, -- shirts
}

local BLOCKING_FRAMES = {
    "MerchantFrame",
    "MailFrame",
    "BankFrame",
    "TradeFrame",
    "AuctionFrame",
    "AuctionHouseFrame",
    "GuildBankFrame",
}

local function IsBlockingFrameOpen()
    for i = 1, #BLOCKING_FRAMES do
        local f = _G[BLOCKING_FRAMES[i]]
        if f and f:IsShown() then
            return true
        end
    end
    return false
end

local function IsDisenchantableItem(itemLink)
    if not itemLink then
        return false
    end

    local _, _, quality, _, _, _, _, _, equipLoc, _, _, classID = GetItemInfoCompat(itemLink)
    if not quality then
        return false
    end

    -- Uncommon (2), Rare (3), Epic (4)
    if quality < 2 or quality > 4 then
        return false
    end

    -- Weapon (2) or Armor (4)
    local weaponClass = (Enum and Enum.ItemClass and Enum.ItemClass.Weapon) or 2
    local armorClass = (Enum and Enum.ItemClass and Enum.ItemClass.Armor) or 4
    if classID ~= weaponClass and classID ~= armorClass then
        return false
    end

    if not equipLoc or NON_DISENCHANTABLE_EQUIP_LOCS[equipLoc] then
        return false
    end

    return true
end

local function KnowsDisenchant()
    if IsPlayerSpell and IsPlayerSpell(DISENCHANT_SPELL_ID) then
        return true
    end
    if IsSpellKnown and IsSpellKnown(DISENCHANT_SPELL_ID) then
        return true
    end
    if IsSpellKnownOrOverridesKnown and IsSpellKnownOrOverridesKnown(DISENCHANT_SPELL_ID) then
        return true
    end
    return false
end

local function ExtractItemID(itemLink)
    if type(itemLink) ~= "string" then
        return nil
    end
    return tonumber(itemLink:match("item:(%d+)"))
end

local function ResolveBagAndSlot(frame, expectedLink)
    if not frame or frame:IsForbidden() then
        return nil, nil
    end

    local maxBag = NUM_BAG_SLOTS or 4
    local bag, slot

    if type(frame.GetBagID) == "function" and type(frame.GetID) == "function" then
        bag = frame:GetBagID()
        slot = frame:GetID()
    elseif type(frame.bag) == "number" and type(frame.slot) == "number" then
        bag = frame.bag
        slot = frame.slot
    elseif type(frame.GetID) == "function" then
        local parent = frame:GetParent()
        if parent and type(parent.GetID) == "function" then
            bag = parent:GetID()
            slot = frame:GetID()
        end
    end

    if type(bag) ~= "number" or type(slot) ~= "number" then
        return nil, nil
    end
    if bag < 0 or bag > maxBag or slot < 1 then
        return nil, nil
    end

    local slotLink = GetContainerItemLinkCompat(bag, slot)
    if not slotLink then
        return nil, nil
    end
    if expectedLink then
        local expectedID = ExtractItemID(expectedLink)
        local slotID = ExtractItemID(slotLink)
        if expectedID and slotID and expectedID ~= slotID then
            return nil, nil
        end
    end

    return bag, slot, slotLink
end

local deButton = CreateFrame("Button", "delootSecureButton", UIParent, "SecureActionButtonTemplate")
deButton:Hide()
deButton:EnableMouse(true)
deButton:RegisterForClicks("AnyDown", "AnyUp")
deButton:SetAttribute("type2", "macro")
deButton:SetAttribute("shift-type2", "macro")

local deGlow = deButton:CreateTexture(nil, "OVERLAY")
deGlow:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
deGlow:SetBlendMode("ADD")
deGlow:SetVertexColor(0.75, 0.35, 1.0, 0.9)
deGlow:SetPoint("CENTER")

local hoveredSlotFrame = nil
local hoveredBag = nil
local hoveredSlot = nil
local hoveredLink = nil

local function HideDeButton()
    if InCombatLockdown() then
        return
    end
    deButton.bag = nil
    deButton.slot = nil
    deButton.targetFrame = nil
    deButton:ClearAllPoints()
    deButton:Hide()
end

local function CanActivateShiftDisenchant(bag, slot, itemLink)
    if not db.shiftClick then
        return false
    end
    if InCombatLockdown() then
        return false
    end
    if not IsShiftKeyDown() then
        return false
    end
    if not KnowsDisenchant() then
        return false
    end
    if IsBlockingFrameOpen() then
        return false
    end
    if IsContainerItemLockedCompat(bag, slot) then
        return false
    end
    return IsDisenchantableItem(itemLink)
end

local function ShowDeButtonForSlot(slotFrame, bag, slot)
    if InCombatLockdown() then
        return
    end

    local spellName = GetDisenchantSpellName()
    local macroText = string.format("/cast %s\n/use %d %d", spellName, bag, slot)
    deButton:SetAttribute("macrotext2", macroText)
    deButton:SetAttribute("shift-macrotext2", macroText)

    deButton.bag = bag
    deButton.slot = slot
    deButton.targetFrame = slotFrame

    local w, h = slotFrame:GetSize()
    deGlow:SetSize((w or 37) * 1.65, (h or 37) * 1.65)

    deButton:SetFrameStrata("DIALOG")
    deButton:SetFrameLevel(100)
    deButton:ClearAllPoints()
    deButton:SetAllPoints(slotFrame)
    deButton:Show()
end

deButton:SetScript("PostClick", function(_, button, down)
    if button == "RightButton" then
        local useOnKeyDown = GetCVarBool and GetCVarBool("ActionButtonUseKeyDown") or false
        if down == useOnKeyDown then
            HideDeButton()
        end
    end
end)

deButton:SetScript("OnEnter", function(self)
    if self.bag and self.slot then
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetBagItem(self.bag, self.slot)
        GameTooltip:AddLine("Shift + Right-Click to Disenchant", 0.75, 0.45, 1.0)
        GameTooltip:Show()
    end
end)

deButton:SetScript("OnLeave", function()
    HideDeButton()
    hoveredSlotFrame = nil
    hoveredBag = nil
    hoveredSlot = nil
    hoveredLink = nil
    GameTooltip:Hide()
end)

local function OnItemTooltipShown(tooltip, data)
    if tooltip ~= GameTooltip then
        return
    end

    local owner = tooltip:GetOwner()
    local focus = owner or GetHoveredFrame()
    if not focus or focus == deButton then
        return
    end

    local itemLink = nil
    if tooltip.GetItem then
        local _, link = tooltip:GetItem()
        itemLink = link
    end
    if not itemLink and type(data) == "table" then
        itemLink = data.hyperlink
    end

    local bag, slot, slotLink = ResolveBagAndSlot(focus, itemLink)
    if not bag or not slot then
        local mouseFocus = GetHoveredFrame()
        if mouseFocus and mouseFocus ~= focus and mouseFocus ~= deButton then
            focus = mouseFocus
            bag, slot, slotLink = ResolveBagAndSlot(focus, itemLink)
        end
    end
    if not bag or not slot then
        return
    end

    hoveredSlotFrame = focus
    hoveredBag = bag
    hoveredSlot = slot
    hoveredLink = slotLink or itemLink

    if CanActivateShiftDisenchant(bag, slot, hoveredLink) then
        ShowDeButtonForSlot(focus, bag, slot)
        tooltip:AddLine("Shift + Right-Click to Disenchant", 0.75, 0.45, 1.0)
        tooltip:Show()
    end
end

if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType and Enum.TooltipDataType.Item then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, OnItemTooltipShown)
elseif GameTooltip:HasScript("OnTooltipSetItem") then
    GameTooltip:HookScript("OnTooltipSetItem", OnItemTooltipShown)
end

GameTooltip:HookScript("OnHide", function()
    if not deButton:IsShown() then
        hoveredSlotFrame = nil
        hoveredBag = nil
        hoveredSlot = nil
        hoveredLink = nil
    end
end)

-- Minimap button for quick one-click toggling
local minimapButton = CreateFrame("Button", "delootMinimapButton", Minimap)
minimapButton:SetSize(31, 31)
minimapButton:SetFrameStrata("MEDIUM")
minimapButton:SetFrameLevel(8)
minimapButton:RegisterForClicks("LeftButtonUp", "RightButtonUp")
minimapButton:RegisterForDrag("LeftButton")
minimapButton:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

local bg = minimapButton:CreateTexture(nil, "BACKGROUND")
bg:SetSize(20, 20)
bg:SetPoint("CENTER")
bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")

local iconTex = minimapButton:CreateTexture(nil, "ARTWORK")
iconTex:SetSize(18, 18)
iconTex:SetPoint("CENTER")
iconTex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
iconTex:SetTexture(GetDisenchantIcon())

local border = minimapButton:CreateTexture(nil, "OVERLAY")
border:SetSize(53, 53)
border:SetPoint("TOPLEFT")
border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")

local function UpdateMinimapButtonAppearance()
    if db.enabled then
        iconTex:SetDesaturated(false)
        iconTex:SetVertexColor(1, 1, 1)
    else
        iconTex:SetDesaturated(true)
        iconTex:SetVertexColor(0.55, 0.55, 0.55)
    end

    if db.showMinimap then
        minimapButton:Show()
    else
        minimapButton:Hide()
    end
end

local function UpdateMinimapButtonPosition()
    local angle = math.rad(db.minimapAngle or 225)
    local radius = (Minimap:GetWidth() / 2) + 6
    minimapButton:ClearAllPoints()
    minimapButton:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
end

local function SetEnabled(enabled)
    db.enabled = enabled and true or false
    if not db.enabled then
        ResetDisenchantState()
    end
    UpdateMinimapButtonAppearance()
    PrintStatus()
end

local function SetShiftClickEnabled(enabled)
    db.shiftClick = enabled and true or false
    if not db.shiftClick then
        HideDeButton()
    end
    PrintStatus()
end

function deloot_Toggle()
    SetEnabled(not db.enabled)
end

function deloot_ToggleShiftClick()
    SetShiftClickEnabled(not db.shiftClick)
end

local isDragging = false

minimapButton:SetScript("OnClick", function(_, button)
    if isDragging then
        return
    end
    if button == "RightButton" then
        deloot_ToggleShiftClick()
    else
        deloot_Toggle()
    end
    if GameTooltip:IsOwned(minimapButton) then
        minimapButton:GetScript("OnEnter")(minimapButton)
    end
end)

minimapButton:SetScript("OnDragStart", function(self)
    isDragging = true
    self:SetScript("OnUpdate", function()
        local mx, my = Minimap:GetCenter()
        local cx, cy = GetCursorPosition()
        local scale = Minimap:GetEffectiveScale()
        cx, cy = cx / scale, cy / scale
        local atan2 = math.atan2 or math.atan
        db.minimapAngle = math.deg(atan2(cy - my, cx - mx))
        UpdateMinimapButtonPosition()
    end)
end)

minimapButton:SetScript("OnDragStop", function(self)
    self:SetScript("OnUpdate", nil)
    C_Timer.After(0, function()
        isDragging = false
    end)
end)

minimapButton:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:AddLine("deloot", 0.7, 0.4, 1)
    if db.enabled then
        GameTooltip:AddLine("Auto-loot: |cff00ff00Enabled|r", 1, 1, 1)
    else
        GameTooltip:AddLine("Auto-loot: |cffff4040Disabled|r", 1, 1, 1)
    end
    if db.shiftClick then
        GameTooltip:AddLine("Shift+Right-Click DE: |cff00ff00Enabled|r", 1, 1, 1)
    else
        GameTooltip:AddLine("Shift+Right-Click DE: |cffff4040Disabled|r", 1, 1, 1)
    end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("Left-Click: Toggle auto-loot", 0.85, 0.85, 0.85)
    GameTooltip:AddLine("Right-Click: Toggle Shift+Right-Click DE", 0.85, 0.85, 0.85)
    GameTooltip:AddLine("Drag: Move button", 0.85, 0.85, 0.85)
    GameTooltip:AddLine("/deloot minimap: Hide button", 0.65, 0.65, 0.65)
    GameTooltip:Show()
end)

minimapButton:SetScript("OnLeave", function()
    GameTooltip:Hide()
end)

-- Event handling
local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
frame:RegisterEvent("LOOT_READY")
frame:RegisterEvent("LOOT_OPENED")
frame:RegisterEvent("LOOT_CLOSED")
frame:RegisterEvent("MODIFIER_STATE_CHANGED")
frame:RegisterEvent("PLAYER_REGEN_DISABLED")

frame:SetScript("OnEvent", function(_, event, ...)
    if event == "ADDON_LOADED" then
        local name = ...
        if name == ADDON_NAME then
            if type(delootDB) ~= "table" then
                delootDB = {}
            end
            if delootDB.enabled == nil then
                delootDB.enabled = true
            end
            if delootDB.shiftClick == nil then
                delootDB.shiftClick = true
            end
            if delootDB.showMinimap == nil then
                delootDB.showMinimap = true
            end
            if delootDB.minimapAngle == nil then
                delootDB.minimapAngle = 225
            end
            db = delootDB

            iconTex:SetTexture(GetDisenchantIcon())
            UpdateMinimapButtonPosition()
            UpdateMinimapButtonAppearance()
            frame:UnregisterEvent("ADDON_LOADED")
        end
        return
    end

    if event == "PLAYER_REGEN_DISABLED" then
        HideDeButton()
        return
    end

    if event == "MODIFIER_STATE_CHANGED" then
        local key, down = ...
        if key == "LSHIFT" or key == "RSHIFT" then
            if down == 1 then
                if hoveredSlotFrame and hoveredBag and hoveredSlot and hoveredLink and hoveredSlotFrame:IsVisible() then
                    if CanActivateShiftDisenchant(hoveredBag, hoveredSlot, hoveredLink) then
                        ShowDeButtonForSlot(hoveredSlotFrame, hoveredBag, hoveredSlot)
                        GameTooltip:SetOwner(deButton, "ANCHOR_RIGHT")
                        GameTooltip:SetBagItem(hoveredBag, hoveredSlot)
                        GameTooltip:AddLine("Shift + Right-Click to Disenchant", 0.75, 0.45, 1.0)
                        GameTooltip:Show()
                    end
                end
            else
                if deButton:IsShown() then
                    local prevFrame, prevBag, prevSlot = deButton.targetFrame, deButton.bag, deButton.slot
                    HideDeButton()
                    if prevFrame and prevBag and prevSlot and prevFrame:IsVisible() and MouseIsOver(prevFrame) then
                        GameTooltip:SetOwner(prevFrame, "ANCHOR_RIGHT")
                        GameTooltip:SetBagItem(prevBag, prevSlot)
                        GameTooltip:Show()
                    end
                end
            end
        end
        return
    end

    if not db.enabled then
        return
    end

    if event == "UNIT_SPELLCAST_SUCCEEDED" then
        local _, _, spellID = ...
        if spellID == DISENCHANT_SPELL_ID then
            disenchantExpireTime = GetTime() + LOOT_WINDOW_TIMEOUT
            isDisenchanting = false
            CancelPendingTimer()
            pendingTimer = C_Timer.NewTimer(LOOT_WINDOW_TIMEOUT, function()
                pendingTimer = nil
                if not isDisenchanting then
                    disenchantExpireTime = 0
                end
            end)
        end
    elseif event == "LOOT_READY" or event == "LOOT_OPENED" then
        if isDisenchanting or GetTime() <= disenchantExpireTime then
            CancelPendingTimer()
            isDisenchanting = true
            LootAllSlots()
        end
    elseif event == "LOOT_CLOSED" then
        ResetDisenchantState()
    end
end)

-- Slash commands
SLASH_DELOOT1 = "/deloot"
SLASH_DELOOT2 = "/dl"

SlashCmdList["DELOOT"] = function(msg)
    local cmd, arg = (msg or ""):lower():match("^%s*(%S*)%s*(%S*)")

    if cmd == "" or cmd == "toggle" then
        deloot_Toggle()
    elseif cmd == "on" or cmd == "enable" then
        SetEnabled(true)
    elseif cmd == "off" or cmd == "disable" then
        SetEnabled(false)
    elseif cmd == "click" or cmd == "shift" or cmd == "shiftclick" or cmd == "quick" then
        if arg == "on" or arg == "enable" then
            SetShiftClickEnabled(true)
        elseif arg == "off" or arg == "disable" then
            SetShiftClickEnabled(false)
        else
            deloot_ToggleShiftClick()
        end
    elseif cmd == "status" then
        PrintStatus()
    elseif cmd == "minimap" then
        db.showMinimap = not db.showMinimap
        UpdateMinimapButtonAppearance()
        local state = db.showMinimap and "|cff00ff00Shown|r" or "|cffff4040Hidden|r"
        print("|cffb366ffdeloot:|r Minimap button " .. state)
    else
        PrintStatus()
        print("  |cffffffff/deloot|r (or |cffffffff/dl|r) - Toggle disenchant auto-loot on/off")
        print("  |cffffffff/deloot on|r | |cffffffff/deloot off|r - Explicitly enable or disable auto-loot")
        print("  |cffffffff/deloot click|r [on|off] - Toggle Shift + Right-Click Disenchant")
        print("  |cffffffff/deloot minimap|r - Show or hide the minimap toggle button")
        print("  |cffffffff/deloot status|r - Show current status")
    end
end
