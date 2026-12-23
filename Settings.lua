local addonName, Hourly = ...

local settingsFrame = nil
local widgets = {}
local activeTab = "display" -- "display" | "pricing" | "session" | "misc"
local tabButtons = {}
local tabPanes = {}

local PANEL_BACKDROP = {
    bgFile = "Interface\\Buttons\\WHITE8x8",
    edgeFile = "Interface\\Buttons\\WHITE8x8",
    tile = false,
    edgeSize = 1,
    insets = { left = 1, right = 1, top = 1, bottom = 1 },
}

local SLIDER_BACKDROP = {
    bgFile = "Interface\\Buttons\\WHITE8x8",
    edgeFile = "Interface\\Buttons\\WHITE8x8",
    tile = false,
    edgeSize = 1,
    insets = { left = 1, right = 1, top = 1, bottom = 1 },
}

-- ============================================================================
-- Widget Helpers (100% Native Modern WoW 16001 Safe)
-- ============================================================================

local function StyleSegmentedBtn(btn, active)
    if active then
        btn:SetBackdropColor(0.55, 0.42, 0.10, 0.92)
        btn:SetBackdropBorderColor(1.0, 0.82, 0.25, 1.0)
        btn.label:SetTextColor(1, 1, 1)
    else
        btn:SetBackdropColor(0.11, 0.11, 0.14, 0.88)
        btn:SetBackdropBorderColor(0.32, 0.32, 0.38, 0.85)
        btn.label:SetTextColor(0.75, 0.75, 0.78)
    end
end

local function CreateSegmentedBtn(parent, width, height, onClick)
    local btn = CreateFrame("Button", nil, parent, "BackdropTemplate")
    btn:SetSize(width, height)
    btn:SetBackdrop(PANEL_BACKDROP)

    local lbl = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    lbl:SetPoint("CENTER", btn, "CENTER", 0, 0)
    btn.label = lbl

    btn:SetScript("OnClick", onClick)
    return btn
end

local function CreateSectionHeader(parent, x, y)
    local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    fs:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    fs:SetTextColor(1.0, 0.82, 0.20)

    local line = parent:CreateTexture(nil, "ARTWORK")
    line:SetHeight(1)
    line:SetPoint("TOPLEFT", fs, "BOTTOMLEFT", 0, -3)
    line:SetPoint("RIGHT", parent, "RIGHT", -16, 0)
    line:SetColorTexture(0.75, 0.60, 0.18, 0.35)
    return fs
end

local function CreateCheckbox(parent, x, y, settingKey, onChanged)
    local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    cb:SetSize(22, 22)
    cb:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)

    local label = cb:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    label:SetPoint("LEFT", cb, "RIGHT", 4, 0)
    cb.label = label

    cb:SetScript("OnClick", function(selfBtn)
        Hourly.db.settings[settingKey] = selfBtn:GetChecked() and true or false
        if onChanged then onChanged(Hourly.db.settings[settingKey]) end
        if Hourly.ApplyBarSettings then Hourly:ApplyBarSettings() end
        if Hourly.ApplyMinimapSettings then Hourly:ApplyMinimapSettings() end
        Hourly:RefreshSettingsUI()
    end)

    return cb
end

local function CreateNumericBox(parent, name, width, maxLetters)
    local box = CreateFrame("EditBox", name, parent, "BackdropTemplate")
    box:SetSize(width, 19)
    box:SetBackdrop(PANEL_BACKDROP)
    box:SetBackdropColor(0.10, 0.10, 0.13, 0.95)
    box:SetBackdropBorderColor(0.55, 0.45, 0.20, 0.9)
    box:SetFontObject("GameFontHighlightSmall")
    box:SetJustifyH("CENTER")
    box:SetAutoFocus(false)
    box:SetNumeric(true)
    box:SetMaxLetters(maxLetters or 5)
    return box
end

local function CreateModernSlider(parent, x, y, width, minVal, maxVal, step, onValueChanged)
    local title = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    title:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)

    local valText = parent:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    valText:SetPoint("TOPRIGHT", parent, "TOPLEFT", x + width, y)

    local slider = CreateFrame("Slider", nil, parent, "BackdropTemplate")
    slider:SetSize(width, 14)
    slider:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)
    slider:SetOrientation("HORIZONTAL")
    slider:SetMinMaxValues(minVal, maxVal)
    slider:SetValueStep(step)
    slider:SetObeyStepOnDrag(true)
    slider:SetBackdrop(SLIDER_BACKDROP)
    slider:SetBackdropColor(0.10, 0.10, 0.12, 0.95)
    slider:SetBackdropBorderColor(0.45, 0.40, 0.25, 0.8)

    local thumb = slider:CreateTexture(nil, "OVERLAY")
    thumb:SetSize(12, 16)
    thumb:SetColorTexture(1.0, 0.82, 0.20, 0.95)
    slider:SetThumbTexture(thumb)

    slider.title = title
    slider.valText = valText

    slider:SetScript("OnValueChanged", function(selfSlider, value)
        if selfSlider._updating then return end
        local rounded = math.floor(value / step + 0.5) * step
        onValueChanged(rounded)
    end)

    return slider
end

-- ============================================================================
-- Tab Switching
-- ============================================================================

function Hourly:SelectSettingsTab(tabKey)
    if not tabPanes[tabKey] then return end
    activeTab = tabKey
    for key, pane in pairs(tabPanes) do
        if key == activeTab then
            pane:Show()
        else
            pane:Hide()
        end
    end
    for key, btn in pairs(tabButtons) do
        StyleSegmentedBtn(btn, key == activeTab)
    end
end

-- ============================================================================
-- Standalone 4-Tab Settings Frame
-- ============================================================================

local function BuildSettingsFrame()
    if settingsFrame then return settingsFrame end

    local f = CreateFrame("Frame", "HourlySettingsFrame", UIParent, "BackdropTemplate")
    f:SetSize(486, 560)
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 10)
    f:SetFrameStrata("DIALOG")
    f:SetMovable(true)
    f:EnableMouse(true)
    f:SetClampedToScreen(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:SetBackdrop(PANEL_BACKDROP)
    f:SetBackdropColor(0.07, 0.07, 0.09, 0.96)
    f:SetBackdropBorderColor(0.75, 0.60, 0.18, 0.95)
    f:Hide()

    if UISpecialFrames then
        table.insert(UISpecialFrames, "HourlySettingsFrame")
    end

    -- Header with Coin Logo
    local logo = f:CreateTexture(nil, "ARTWORK")
    logo:SetSize(20, 20)
    logo:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -10)
    logo:SetTexture(Hourly.ICON_TEXTURE)
    logo:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    widgets.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    widgets.title:SetPoint("LEFT", logo, "RIGHT", 8, 0)

    local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    closeBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -2, -2)

    -- 4-Tab Bar (Display | Pricing & Alerts | Session & Goals | Misc)
    local tabSpecs = {
        { key = "display", width = 94 },
        { key = "pricing", width = 124 },
        { key = "session", width = 124 },
        { key = "misc",    width = 96 },
    }
    local prevTab = nil
    for _, spec in ipairs(tabSpecs) do
        local btn = CreateSegmentedBtn(f, spec.width, 23, function()
            Hourly:SelectSettingsTab(spec.key)
            Hourly:RefreshSettingsUI()
        end)
        if not prevTab then
            btn:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -38)
        else
            btn:SetPoint("LEFT", prevTab, "RIGHT", 6, 0)
        end
        tabButtons[spec.key] = btn
        prevTab = btn
    end

    local topDiv = f:CreateTexture(nil, "ARTWORK")
    topDiv:SetHeight(1)
    topDiv:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -65)
    topDiv:SetPoint("TOPRIGHT", f, "TOPRIGHT", -12, -65)
    topDiv:SetColorTexture(0.75, 0.60, 0.18, 0.45)

    -- Shared Content Area for the 4 Tab Panes
    local function CreatePane(key)
        local p = CreateFrame("Frame", nil, f)
        p:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -68)
        p:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, 56)
        p:Hide()
        tabPanes[key] = p
        return p
    end

    -- ========================================================================
    -- TAB 1: Display
    -- ========================================================================
    local pDisp = CreatePane("display")
    local y = -8
    widgets.secMetrics = CreateSectionHeader(pDisp, 16, y)

    y = y - 20
    widgets.cbGPH = CreateCheckbox(pDisp, 16, y, "showGoldPerHour")
    widgets.cbHPH = CreateCheckbox(pDisp, 248, y, "showHonorPerHour")

    y = y - 20
    widgets.cbXPM = CreateCheckbox(pDisp, 16, y, "showXPPerMin")
    widgets.cbXPH = CreateCheckbox(pDisp, 248, y, "showXPPerHour")

    y = y - 20
    widgets.cbTTL = CreateCheckbox(pDisp, 16, y, "showXPTTL")

    y = y - 20
    widgets.cbKillsLvl = CreateCheckbox(pDisp, 16, y, "showKillsToLevel")

    y = y - 20
    widgets.cbRPH = CreateCheckbox(pDisp, 16, y, "showRepPerHour")

    y = y - 20
    widgets.cbInstBar = CreateCheckbox(pDisp, 16, y, "showInstanceLockout")

    y = y - 20
    widgets.cbGoalBar = CreateCheckbox(pDisp, 16, y, "showGoalOnBar")

    y = y - 28
    widgets.secAppear = CreateSectionHeader(pDisp, 16, y)

    y = y - 22
    widgets.lblTheme = pDisp:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    widgets.lblTheme:SetPoint("TOPLEFT", pDisp, "TOPLEFT", 18, y - 3)

    widgets.btnThemeClassic = CreateSegmentedBtn(pDisp, 108, 20, function()
        Hourly.db.settings.theme = "classic"
        if Hourly.ApplyBarSettings then Hourly:ApplyBarSettings() end
        Hourly:RefreshSettingsUI()
    end)
    widgets.btnThemeClassic:SetPoint("TOPLEFT", pDisp, "TOPLEFT", 96, y)

    widgets.btnThemeDark = CreateSegmentedBtn(pDisp, 108, 20, function()
        Hourly.db.settings.theme = "dark"
        if Hourly.ApplyBarSettings then Hourly:ApplyBarSettings() end
        Hourly:RefreshSettingsUI()
    end)
    widgets.btnThemeDark:SetPoint("LEFT", widgets.btnThemeClassic, "RIGHT", 6, 0)

    widgets.btnThemeTransparent = CreateSegmentedBtn(pDisp, 108, 20, function()
        Hourly.db.settings.theme = "transparent"
        if Hourly.ApplyBarSettings then Hourly:ApplyBarSettings() end
        Hourly:RefreshSettingsUI()
    end)
    widgets.btnThemeTransparent:SetPoint("LEFT", widgets.btnThemeDark, "RIGHT", 6, 0)

    y = y - 24
    widgets.cbShowBar = CreateCheckbox(pDisp, 16, y, "showBar")
    widgets.cbLockBar = CreateCheckbox(pDisp, 248, y, "locked")

    y = y - 20
    widgets.cbShowMM = CreateCheckbox(pDisp, 16, y, "showMinimap")

    y = y - 20
    widgets.cbSteadyGph = CreateCheckbox(pDisp, 16, y, "steadyEarlyGph")

    y = y - 20
    widgets.cbColorblind = CreateCheckbox(pDisp, 16, y, "colorblindMoney", function()
        if Hourly.RefreshLootLog then Hourly:RefreshLootLog() end
        if Hourly.RefreshHistoryUI then Hourly:RefreshHistoryUI() end
    end)

    y = y - 26
    widgets.sliderScale = CreateModernSlider(pDisp, 20, y, 208, 0.75, 1.50, 0.05, function(val)
        Hourly.db.settings.scale = val
        if Hourly.ApplyBarSettings then Hourly:ApplyBarSettings() end
        widgets.sliderScale.valText:SetText(string.format("%d%%", math.floor(val * 100 + 0.5)))
    end)

    widgets.sliderAlpha = CreateModernSlider(pDisp, 256, y, 208, 0.0, 1.0, 0.05, function(val)
        Hourly.db.settings.bgAlpha = val
        if Hourly.ApplyBarSettings then Hourly:ApplyBarSettings() end
        widgets.sliderAlpha.valText:SetText(string.format("%d%%", math.floor(val * 100 + 0.5)))
    end)

    y = y - 36
    widgets.sliderLootScale = CreateModernSlider(pDisp, 20, y, 208, 0.75, 1.50, 0.05, function(val)
        Hourly.db.settings.lootLogScale = val
        if Hourly.ApplyLootLogSettings then Hourly:ApplyLootLogSettings() end
        widgets.sliderLootScale.valText:SetText(string.format("%d%%", math.floor(val * 100 + 0.5)))
    end)

    -- ========================================================================
    -- TAB 2: Pricing & Alerts
    -- ========================================================================
    local pPrice = CreatePane("pricing")
    y = -8
    widgets.secPricing = CreateSectionHeader(pPrice, 16, y)

    y = y - 20
    widgets.lblPricingRule = pPrice:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    widgets.lblPricingRule:SetPoint("TOPLEFT", pPrice, "TOPLEFT", 18, y)
    widgets.lblPricingRule:SetWidth(450)
    widgets.lblPricingRule:SetJustifyH("LEFT")

    y = y - 26
    widgets.cbAHCut = CreateCheckbox(pPrice, 16, y, "subtractAHCut", function() Hourly:RecalculateSessionLoot() end)

    y = y - 20
    widgets.cbRawGold = CreateCheckbox(pPrice, 16, y, "includeRawGold")

    y = y - 20
    widgets.cbDeductExp = CreateCheckbox(pPrice, 16, y, "deductExpenses")

    y = y - 20
    widgets.cbStaleAH = CreateCheckbox(pPrice, 16, y, "staleAHToVendor", function() Hourly:RecalculateSessionLoot() end)

    y = y - 20
    widgets.cbBoeGear = CreateCheckbox(pPrice, 16, y, "boeGearVendor", function() Hourly:RecalculateSessionLoot() end)

    y = y - 20
    widgets.cbTooltipPrices = CreateCheckbox(pPrice, 16, y, "showItemTooltipPrices")

    y = y - 20
    widgets.cbAutoScan = CreateCheckbox(pPrice, 16, y, "autoScanAH")

    y = y - 20
    widgets.cbNotifyAH = CreateCheckbox(pPrice, 16, y, "notifyAHScan")

    y = y - 24
    widgets.ahStatusText = pPrice:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    widgets.ahStatusText:SetPoint("TOPLEFT", pPrice, "TOPLEFT", 20, y)

    y = y - 18
    widgets.overridesText = pPrice:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    widgets.overridesText:SetPoint("TOPLEFT", pPrice, "TOPLEFT", 20, y)

    widgets.btnClearOverrides = CreateFrame("Button", nil, pPrice, "UIPanelButtonTemplate")
    widgets.btnClearOverrides:SetSize(108, 18)
    widgets.btnClearOverrides:SetPoint("TOPRIGHT", pPrice, "TOPRIGHT", -16, y + 3)
    widgets.btnClearOverrides:SetScript("OnClick", function()
        Hourly:ClearAllItemOverrides()
    end)

    y = y - 26
    widgets.secAlerts = CreateSectionHeader(pPrice, 16, y)

    y = y - 22
    widgets.cbBigDrop = CreateCheckbox(pPrice, 16, y, "bigDropAlert")

    y = y - 24
    local function MakeTierBox(name, settingKey, defVal)
        local b = CreateNumericBox(pPrice, name, 42, 5)
        local function Commit(selfBox)
            local n = tonumber(selfBox:GetText())
            if not n or n < 1 then n = 1 end
            if n > 99999 then n = 99999 end
            n = math.floor(n)
            Hourly.db.settings[settingKey] = n
            selfBox:SetText(tostring(n))
            selfBox:ClearFocus()
        end
        b:SetScript("OnEnterPressed", Commit)
        b:SetScript("OnEditFocusLost", Commit)
        b:SetScript("OnEscapePressed", function(selfBox)
            selfBox:SetText(tostring(Hourly.db.settings[settingKey] or defVal))
            selfBox:ClearFocus()
        end)
        return b
    end

    widgets.lblTier1 = pPrice:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    widgets.lblTier1:SetPoint("TOPLEFT", pPrice, "TOPLEFT", 24, y - 3)
    widgets.lblTier1:SetText("|cffffd100Nice:|r")
    widgets.bigDropEditBox = MakeTierBox("HourlyBigDropGoldBox", "bigDropThresholdGold", 5)
    widgets.bigDropEditBox:SetPoint("LEFT", widgets.lblTier1, "RIGHT", 4, 0)

    widgets.lblTier2 = pPrice:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    widgets.lblTier2:SetPoint("LEFT", widgets.bigDropEditBox, "RIGHT", 10, 0)
    widgets.lblTier2:SetText("|cffa335eeGreat:|r")
    widgets.bigDropTier2Box = MakeTierBox("HourlyBigDropTier2Box", "bigDropTier2Gold", 25)
    widgets.bigDropTier2Box:SetPoint("LEFT", widgets.lblTier2, "RIGHT", 4, 0)

    widgets.lblTier3 = pPrice:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    widgets.lblTier3:SetPoint("LEFT", widgets.bigDropTier2Box, "RIGHT", 10, 0)
    widgets.lblTier3:SetText("|cffff8000Huge:|r")
    widgets.bigDropTier3Box = MakeTierBox("HourlyBigDropTier3Box", "bigDropTier3Gold", 100)
    widgets.bigDropTier3Box:SetPoint("LEFT", widgets.lblTier3, "RIGHT", 4, 0)

    widgets.lblBigDropSuffix = pPrice:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    widgets.lblBigDropSuffix:SetPoint("LEFT", widgets.bigDropTier3Box, "RIGHT", 4, 0)
    widgets.lblBigDropSuffix:SetText("|cffffd100g|r")

    local testTierCycle = 0
    widgets.btnTestAlert = CreateFrame("Button", nil, pPrice, "UIPanelButtonTemplate")
    widgets.btnTestAlert:SetSize(56, 20)
    widgets.btnTestAlert:SetPoint("LEFT", widgets.lblBigDropSuffix, "RIGHT", 10, 0)
    widgets.btnTestAlert:SetScript("OnClick", function()
        if Hourly.ShowBigDropAlert then
            testTierCycle = (testTierCycle % 3) + 1
            local s = Hourly.db.settings
            local g = (testTierCycle == 3 and (tonumber(s.bigDropTier3Gold) or 100))
                or (testTierCycle == 2 and (tonumber(s.bigDropTier2Gold) or 25))
                or (tonumber(s.bigDropThresholdGold) or 5)
            local lbl = (testTierCycle == 3 and "|cffff8000[Test Legendary Drop]|r")
                or (testTierCycle == 2 and "|cffa335ee[Test Epic Drop]|r")
                or "|cff0070dd[Test Rare Drop]|r"
            Hourly:ShowBigDropAlert(lbl, Hourly.ICON_TEXTURE, g * 10000, "AH", 1, testTierCycle)
        end
    end)

    y = y - 24
    widgets.cbBigDropSound = CreateCheckbox(pPrice, 16, y, "bigDropSound")

    -- ========================================================================
    -- TAB 3: Session & Goals
    -- ========================================================================
    local pSess = CreatePane("session")
    y = -8
    widgets.secAutoPause = CreateSectionHeader(pSess, 16, y)

    y = y - 22
    widgets.cbAutoStart = CreateCheckbox(pSess, 16, y, "autoStart")

    y = y - 22
    widgets.cbAutoPause = CreateCheckbox(pSess, 16, y, "autoPauseAFK", function()
        Hourly:CheckAutoPause()
    end)

    local idleBox = CreateNumericBox(pSess, "HourlyIdleMinBox", 38, 3)
    idleBox:SetPoint("TOPLEFT", pSess, "TOPLEFT", 272, y - 2)
    local function CommitIdleMinutes(selfBox)
        local n = tonumber(selfBox:GetText())
        if not n or n < 1 then n = 1 end
        if n > 120 then n = 120 end
        n = math.floor(n)
        Hourly.db.settings.idlePauseMinutes = n
        selfBox:SetText(tostring(n))
        selfBox:ClearFocus()
    end
    idleBox:SetScript("OnEnterPressed", CommitIdleMinutes)
    idleBox:SetScript("OnEditFocusLost", CommitIdleMinutes)
    idleBox:SetScript("OnEscapePressed", function(selfBox)
        selfBox:SetText(tostring(Hourly.db.settings.idlePauseMinutes or 2))
        selfBox:ClearFocus()
    end)
    widgets.idleEditBox = idleBox

    widgets.lblIdleSuffix = pSess:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    widgets.lblIdleSuffix:SetPoint("LEFT", idleBox, "RIGHT", 6, 0)

    y = y - 22
    widgets.cbAutoPauseCity = CreateCheckbox(pSess, 16, y, "autoPauseCity", function()
        Hourly:CheckAutoPause()
    end)

    y = y - 22
    widgets.cbAutoPauseFly = CreateCheckbox(pSess, 16, y, "autoPauseFlying", function()
        Hourly:CheckAutoPause()
    end)

    y = y - 22
    widgets.cbAutoSave = CreateCheckbox(pSess, 16, y, "autoSaveOnReset")

    y = y - 22
    widgets.cbRestoreSession = CreateCheckbox(pSess, 16, y, "restoreSession")

    y = y - 34
    widgets.secGoals = CreateSectionHeader(pSess, 16, y)

    y = y - 24
    widgets.lblGoalType = pSess:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    widgets.lblGoalType:SetPoint("TOPLEFT", pSess, "TOPLEFT", 18, y - 3)

    local function SetGoalType(gType)
        Hourly.db.settings.goalType = gType
        Hourly.session.goalReachedFired = false
        if Hourly.CheckGoalProgress then Hourly:CheckGoalProgress() end
        if Hourly.UpdateDisplay then Hourly:UpdateDisplay() end
        Hourly:RefreshSettingsUI()
    end

    widgets.btnGoalNone = CreateSegmentedBtn(pSess, 84, 20, function() SetGoalType("none") end)
    widgets.btnGoalNone:SetPoint("TOPLEFT", pSess, "TOPLEFT", 96, y)

    widgets.btnGoalGold = CreateSegmentedBtn(pSess, 84, 20, function() SetGoalType("gold") end)
    widgets.btnGoalGold:SetPoint("LEFT", widgets.btnGoalNone, "RIGHT", 6, 0)

    widgets.btnGoalHonor = CreateSegmentedBtn(pSess, 84, 20, function() SetGoalType("honor") end)
    widgets.btnGoalHonor:SetPoint("LEFT", widgets.btnGoalGold, "RIGHT", 6, 0)

    y = y - 28
    widgets.lblGoalTarget = pSess:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    widgets.lblGoalTarget:SetPoint("TOPLEFT", pSess, "TOPLEFT", 18, y - 2)

    local goalBox = CreateNumericBox(pSess, "HourlyGoalTargetBox", 76, 7)
    goalBox:SetPoint("TOPLEFT", pSess, "TOPLEFT", 96, y)
    local function CommitGoalTarget(selfBox)
        local n = tonumber(selfBox:GetText())
        if not n or n < 1 then n = 1 end
        if n > 9999999 then n = 9999999 end
        n = math.floor(n)
        Hourly.db.settings.goalAmount = n
        Hourly.session.goalReachedFired = false
        selfBox:SetText(tostring(n))
        selfBox:ClearFocus()
        if Hourly.CheckGoalProgress then Hourly:CheckGoalProgress() end
        if Hourly.UpdateDisplay then Hourly:UpdateDisplay() end
    end
    goalBox:SetScript("OnEnterPressed", CommitGoalTarget)
    goalBox:SetScript("OnEditFocusLost", CommitGoalTarget)
    goalBox:SetScript("OnEscapePressed", function(selfBox)
        selfBox:SetText(tostring(Hourly.db.settings.goalAmount or 100))
        selfBox:ClearFocus()
    end)
    widgets.goalEditBox = goalBox

    widgets.lblGoalUnit = pSess:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    widgets.lblGoalUnit:SetPoint("LEFT", goalBox, "RIGHT", 6, 0)

    y = y - 26
    widgets.cbGoalSound = CreateCheckbox(pSess, 16, y, "goalSound")

    y = y - 32
    widgets.btnSaveRun = CreateFrame("Button", nil, pSess, "UIPanelButtonTemplate")
    widgets.btnSaveRun:SetSize(116, 22)
    widgets.btnSaveRun:SetPoint("TOPLEFT", pSess, "TOPLEFT", 18, y)
    widgets.btnSaveRun:SetScript("OnClick", function() Hourly:SaveCurrentRun(nil, false) end)

    -- ========================================================================
    -- TAB 4: Misc (Scrollable pane: Target Item Watch, Rogue PP, Professions,
    --        Hall of Fame, Farm QoL & Bag Alerts, Maintenance Tools)
    -- ========================================================================
    local pMiscOuter = CreatePane("misc")
    local miscScroll = CreateFrame("ScrollFrame", "HourlyMiscScroll", pMiscOuter, "UIPanelScrollFrameTemplate")
    miscScroll:SetPoint("TOPLEFT", pMiscOuter, "TOPLEFT", 2, -2)
    miscScroll:SetPoint("BOTTOMRIGHT", pMiscOuter, "BOTTOMRIGHT", -26, 2)

    local pMisc = CreateFrame("Frame", nil, miscScroll)
    pMisc:SetSize(446, 730)
    miscScroll:SetScrollChild(pMisc)

    -- 4A) Target Item Watch (Material / Fish / Ore / Drop Rate)
    y = -8
    widgets.secPinnedMisc = CreateSectionHeader(pMisc, 14, y)

    y = y - 20
    widgets.lblPinHint = pMisc:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    widgets.lblPinHint:SetPoint("TOPLEFT", pMisc, "TOPLEFT", 16, y)

    y = y - 18
    local pinSlot = CreateFrame("Button", nil, pMisc, "BackdropTemplate")
    pinSlot:SetSize(24, 24)
    pinSlot:SetPoint("TOPLEFT", pMisc, "TOPLEFT", 16, y)
    pinSlot:SetBackdrop(PANEL_BACKDROP)
    pinSlot:SetBackdropColor(0.10, 0.10, 0.13, 0.95)
    pinSlot:SetBackdropBorderColor(0.55, 0.45, 0.20, 0.9)
    pinSlot.icon = pinSlot:CreateTexture(nil, "ARTWORK")
    pinSlot.icon:SetPoint("TOPLEFT", pinSlot, "TOPLEFT", 2, -2)
    pinSlot.icon:SetPoint("BOTTOMRIGHT", pinSlot, "BOTTOMRIGHT", -2, 2)
    pinSlot.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    local function TryPinCursorItem()
        if GetCursorInfo then
            local cType, cID, cLink = GetCursorInfo()
            if (not Hourly.IsSecret(cType)) and cType == "item" and (not Hourly.IsSecret(cID)) and cID then
                Hourly:SetPinnedItem(cID, nil, nil, cLink, false)
                if ClearCursor then pcall(ClearCursor) end
                return true
            end
        end
        return false
    end
    pinSlot:SetScript("OnReceiveDrag", TryPinCursorItem)
    pinSlot:SetScript("OnClick", function()
        if not TryPinCursorItem() and Hourly.db and Hourly.db.settings.pinnedItemID > 0 then
            Hourly:ClearPinnedItem(false)
        end
    end)
    widgets.pinSlot = pinSlot

    local pinBox = CreateFrame("EditBox", "HourlyPinItemBox", pMisc, "BackdropTemplate")
    pinBox:SetSize(244, 20)
    pinBox:SetPoint("LEFT", pinSlot, "RIGHT", 6, 0)
    pinBox:SetBackdrop(PANEL_BACKDROP)
    pinBox:SetBackdropColor(0.10, 0.10, 0.13, 0.95)
    pinBox:SetBackdropBorderColor(0.55, 0.45, 0.20, 0.9)
    pinBox:SetFontObject("GameFontHighlightSmall")
    pinBox:SetAutoFocus(false)
    pinBox:SetMaxLetters(120)
    pinBox:SetScript("OnEnterPressed", function(selfBox)
        local txt = selfBox:GetText()
        if txt and txt ~= "" then
            Hourly:PinItemByQuery(txt)
        end
        selfBox:ClearFocus()
    end)
    pinBox:SetScript("OnEscapePressed", function(selfBox) selfBox:ClearFocus() end)
    widgets.pinEditBox = pinBox

    widgets.btnPinSet = CreateFrame("Button", nil, pMisc, "UIPanelButtonTemplate")
    widgets.btnPinSet:SetSize(52, 20)
    widgets.btnPinSet:SetPoint("LEFT", pinBox, "RIGHT", 6, 0)
    widgets.btnPinSet:SetScript("OnClick", function()
        local txt = widgets.pinEditBox:GetText()
        if txt and txt ~= "" then
            Hourly:PinItemByQuery(txt)
        end
        widgets.pinEditBox:ClearFocus()
    end)

    widgets.btnPinClear = CreateFrame("Button", nil, pMisc, "UIPanelButtonTemplate")
    widgets.btnPinClear:SetSize(56, 20)
    widgets.btnPinClear:SetPoint("LEFT", widgets.btnPinSet, "RIGHT", 4, 0)
    widgets.btnPinClear:SetScript("OnClick", function()
        Hourly:ClearPinnedItem(false)
    end)

    y = y - 28
    widgets.cbShowPinnedBar = CreateCheckbox(pMisc, 14, y, "showPinnedItemOnBar")

    y = y - 22
    widgets.cbMobTTDrop = CreateCheckbox(pMisc, 14, y, "showMobTooltipDropRate")

    -- 4B) Class Extras (Rogue)
    y = y - 30
    widgets.secRogueMisc = CreateSectionHeader(pMisc, 14, y)

    y = y - 22
    widgets.cbPPTotal = CreateCheckbox(pMisc, 14, y, "showPickPocketTotal")

    y = y - 26
    widgets.ppSummaryText = pMisc:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    widgets.ppSummaryText:SetPoint("TOPLEFT", pMisc, "TOPLEFT", 18, y - 2)

    widgets.btnResetPP = CreateFrame("Button", nil, pMisc, "UIPanelButtonTemplate")
    widgets.btnResetPP:SetSize(128, 20)
    widgets.btnResetPP:SetPoint("TOPRIGHT", pMisc, "TOPRIGHT", -14, y)
    widgets.btnResetPP:SetScript("OnClick", function()
        Hourly:ResetAllTimePickPocket()
        Hourly:RefreshSettingsUI()
    end)

    -- 4B2) Service & Trade Tips (Enchanting / Lockpicking / Portals)
    y = y - 34
    widgets.secTipsMisc = CreateSectionHeader(pMisc, 14, y)

    y = y - 22
    widgets.cbTrackTips = CreateCheckbox(pMisc, 14, y, "trackTips")

    local tipCapBox = CreateNumericBox(pMisc, "HourlyTipMaxGoldBox", 42, 4)
    tipCapBox:SetPoint("TOPLEFT", pMisc, "TOPLEFT", 336, y - 2)
    local function CommitTipCap(selfBox)
        local n = tonumber(selfBox:GetText())
        if not n or n < 0 then n = 0 end
        if n > 9999 then n = 9999 end
        n = math.floor(n)
        Hourly.db.settings.tipMaxGold = n
        selfBox:SetText(tostring(n))
        selfBox:ClearFocus()
    end
    tipCapBox:SetScript("OnEnterPressed", CommitTipCap)
    tipCapBox:SetScript("OnEditFocusLost", CommitTipCap)
    tipCapBox:SetScript("OnEscapePressed", function(selfBox)
        selfBox:SetText(tostring(Hourly.db.settings.tipMaxGold or 50))
        selfBox:ClearFocus()
    end)
    widgets.tipCapEditBox = tipCapBox

    widgets.lblTipCapSuffix = pMisc:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    widgets.lblTipCapSuffix:SetPoint("LEFT", tipCapBox, "RIGHT", 4, 0)
    widgets.lblTipCapSuffix:SetText("|cffffd100g|r")

    y = y - 22
    widgets.cbShowTipsBar = CreateCheckbox(pMisc, 14, y, "showTipsOnBar")

    y = y - 26
    widgets.tipsSummaryText = pMisc:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    widgets.tipsSummaryText:SetPoint("TOPLEFT", pMisc, "TOPLEFT", 18, y - 2)

    widgets.btnResetTips = CreateFrame("Button", nil, pMisc, "UIPanelButtonTemplate")
    widgets.btnResetTips:SetSize(96, 20)
    widgets.btnResetTips:SetPoint("TOPRIGHT", pMisc, "TOPRIGHT", -14, y)
    widgets.btnResetTips:SetScript("OnClick", function()
        Hourly:ResetAllTimeTips()
    end)

    -- 4C) Profession Extras (All-Time Gathering / Fishing & Disenchanting)
    y = y - 34
    widgets.secProfMisc = CreateSectionHeader(pMisc, 14, y)

    y = y - 22
    widgets.cbTrackGather = CreateCheckbox(pMisc, 14, y, "trackGathering")

    y = y - 22
    widgets.cbTrackDE = CreateCheckbox(pMisc, 14, y, "trackDisenchant")

    y = y - 26
    widgets.profLine1 = pMisc:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    widgets.profLine1:SetPoint("TOPLEFT", pMisc, "TOPLEFT", 18, y)

    widgets.btnResetProfs = CreateFrame("Button", nil, pMisc, "UIPanelButtonTemplate")
    widgets.btnResetProfs:SetSize(116, 20)
    widgets.btnResetProfs:SetPoint("TOPRIGHT", pMisc, "TOPRIGHT", -14, y + 2)
    widgets.btnResetProfs:SetScript("OnClick", function()
        Hourly:ResetAllTimeProfStats()
    end)

    y = y - 18
    widgets.profLine2 = pMisc:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    widgets.profLine2:SetPoint("TOPLEFT", pMisc, "TOPLEFT", 18, y)

    y = y - 18
    widgets.profLineDE = pMisc:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    widgets.profLineDE:SetPoint("TOPLEFT", pMisc, "TOPLEFT", 18, y)

    -- 4D) Hall of Fame (Personal Bests)
    y = y - 30
    widgets.secHofMisc = CreateSectionHeader(pMisc, 14, y)

    y = y - 22
    widgets.hofLine1 = pMisc:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    widgets.hofLine1:SetPoint("TOPLEFT", pMisc, "TOPLEFT", 18, y)

    widgets.btnResetHof = CreateFrame("Button", nil, pMisc, "UIPanelButtonTemplate")
    widgets.btnResetHof:SetSize(116, 20)
    widgets.btnResetHof:SetPoint("TOPRIGHT", pMisc, "TOPRIGHT", -14, y + 2)
    widgets.btnResetHof:SetScript("OnClick", function()
        Hourly:ResetRecords()
    end)

    y = y - 18
    widgets.hofLineDrop = pMisc:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    widgets.hofLineDrop:SetPoint("TOPLEFT", pMisc, "TOPLEFT", 18, y)
    widgets.hofLineDrop:SetWidth(416)
    widgets.hofLineDrop:SetJustifyH("LEFT")
    widgets.hofLineDrop:SetWordWrap(false)

    y = y - 18
    widgets.hofLineRuns = pMisc:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    widgets.hofLineRuns:SetPoint("TOPLEFT", pMisc, "TOPLEFT", 18, y)
    widgets.hofLineRuns:SetWidth(416)
    widgets.hofLineRuns:SetJustifyH("LEFT")
    widgets.hofLineRuns:SetWordWrap(false)

    -- 4E) Kills & Instance Tracking
    y = y - 30
    widgets.secTrackingMisc = CreateSectionHeader(pMisc, 14, y)

    y = y - 22
    widgets.cbTrackInst = CreateCheckbox(pMisc, 14, y, "trackInstances")

    y = y - 22
    widgets.cbKillsTT = CreateCheckbox(pMisc, 14, y, "showKillsInTooltip")

    y = y - 22
    widgets.cbShowMapStats = CreateCheckbox(pMisc, 14, y, "showMapStats", function()
        if Hourly.UpdateMapStatsCard then Hourly:UpdateMapStatsCard() end
    end)

    -- 4F) Maintenance Tools
    y = y - 30
    widgets.secToolsMisc = CreateSectionHeader(pMisc, 14, y)

    y = y - 24
    widgets.btnScanAH = CreateFrame("Button", nil, pMisc, "UIPanelButtonTemplate")
    widgets.btnScanAH:SetSize(116, 22)
    widgets.btnScanAH:SetPoint("TOPLEFT", pMisc, "TOPLEFT", 16, y)
    widgets.btnScanAH:SetScript("OnClick", function() Hourly:TriggerAHScan(true) end)

    widgets.btnResetPos = CreateFrame("Button", nil, pMisc, "UIPanelButtonTemplate")
    widgets.btnResetPos:SetSize(116, 22)
    widgets.btnResetPos:SetPoint("LEFT", widgets.btnScanAH, "RIGHT", 10, 0)
    widgets.btnResetPos:SetScript("OnClick", function() Hourly:ResetBarPosition() end)

    widgets.btnClearAH = CreateFrame("Button", nil, pMisc, "UIPanelButtonTemplate")
    widgets.btnClearAH:SetSize(116, 22)
    widgets.btnClearAH:SetPoint("LEFT", widgets.btnResetPos, "RIGHT", 10, 0)
    widgets.btnClearAH:SetScript("OnClick", function() Hourly:ClearAHCache() end)

    -- ========================================================================
    -- Persistent Bottom Action Bar + Version Footer
    -- ========================================================================
    local botDiv = f:CreateTexture(nil, "ARTWORK")
    botDiv:SetHeight(1)
    botDiv:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 12, 54)
    botDiv:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -12, 54)
    botDiv:SetColorTexture(0.75, 0.60, 0.18, 0.40)

    widgets.btnReset = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    widgets.btnReset:SetSize(86, 22)
    widgets.btnReset:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 16, 24)
    widgets.btnReset:SetScript("OnClick", function() Hourly:ResetSession(false) end)

    widgets.btnPause = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    widgets.btnPause:SetSize(86, 22)
    widgets.btnPause:SetPoint("LEFT", widgets.btnReset, "RIGHT", 6, 0)
    widgets.btnPause:SetScript("OnClick", function() Hourly:TogglePause(false) end)

    widgets.btnLootLog = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    widgets.btnLootLog:SetSize(86, 22)
    widgets.btnLootLog:SetPoint("LEFT", widgets.btnPause, "RIGHT", 6, 0)
    widgets.btnLootLog:SetScript("OnClick", function() Hourly:ToggleLootLog() end)

    widgets.btnHistory = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    widgets.btnHistory:SetSize(86, 22)
    widgets.btnHistory:SetPoint("LEFT", widgets.btnLootLog, "RIGHT", 6, 0)
    widgets.btnHistory:SetScript("OnClick", function()
        if Hourly.ToggleHistoryFrame then Hourly:ToggleHistoryFrame() end
    end)

    widgets.btnShare = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    widgets.btnShare:SetSize(86, 22)
    widgets.btnShare:SetPoint("LEFT", widgets.btnHistory, "RIGHT", 6, 0)
    widgets.btnShare:SetScript("OnClick", function()
        Hourly:ShareSessionToChat(IsShiftKeyDown and IsShiftKeyDown())
    end)
    widgets.btnShare:SetScript("OnEnter", function(selfBtn)
        if GameTooltip then
            GameTooltip:SetOwner(selfBtn, "ANCHOR_TOP")
            GameTooltip:ClearLines()
            GameTooltip:AddLine("|cffffd100Share Session Summary|r")
            GameTooltip:AddLine("|cff00ff00Click:|r Send to Raid / Party / Guild", 1, 1, 1)
            GameTooltip:AddLine("|cff00ff00Shift+Click:|r Insert into chat box", 1, 1, 1)
            GameTooltip:Show()
        end
    end)
    widgets.btnShare:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)

    widgets.versionFooter = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    widgets.versionFooter:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -16, 6)

    settingsFrame = f
    Hourly.settingsFrame = f
    Hourly:SelectSettingsTab(activeTab)
    return f
end

function Hourly:RefreshSettingsUI()
    if not settingsFrame then return end
    local s = self.db.settings

    widgets.title:SetText("|cffffd100" .. self:L("SETTINGS_TITLE") .. "|r")

    -- Tab labels
    tabButtons.display.label:SetText(self:L("TAB_DISPLAY"))
    tabButtons.pricing.label:SetText(self:L("TAB_PRICING"))
    tabButtons.session.label:SetText(self:L("TAB_SESSION"))
    tabButtons.misc.label:SetText(self:L("TAB_MISC"))
    self:SelectSettingsTab(activeTab)

    -- Tab 1: Display
    widgets.secMetrics:SetText(self:L("SEC_METRICS"))
    widgets.cbGPH.label:SetText(self:L("OPT_SHOW_GPH"))
    widgets.cbGPH:SetChecked(s.showGoldPerHour)

    widgets.cbHPH.label:SetText(self:L("OPT_SHOW_HPH"))
    widgets.cbHPH:SetChecked(s.showHonorPerHour)

    widgets.cbXPM.label:SetText(self:L("OPT_SHOW_XPM"))
    widgets.cbXPM:SetChecked(s.showXPPerMin)

    widgets.cbXPH.label:SetText(self:L("OPT_SHOW_XPH"))
    widgets.cbXPH:SetChecked(s.showXPPerHour)

    widgets.cbTTL.label:SetText(self:L("OPT_SHOW_TTL"))
    widgets.cbTTL:SetChecked(s.showXPTTL)

    widgets.cbKillsLvl.label:SetText(self:L("OPT_SHOW_KILLS_LVL"))
    widgets.cbKillsLvl:SetChecked(s.showKillsToLevel)

    widgets.cbRPH.label:SetText(self:L("OPT_SHOW_RPH"))
    widgets.cbRPH:SetChecked(s.showRepPerHour)

    widgets.cbInstBar.label:SetText(self:L("OPT_SHOW_INST_BAR"))
    widgets.cbInstBar:SetChecked(s.showInstanceLockout)

    widgets.cbGoalBar.label:SetText(self:L("OPT_SHOW_GOAL_BAR"))
    widgets.cbGoalBar:SetChecked(s.showGoalOnBar)

    widgets.secAppear:SetText(self:L("SEC_APPEARANCE"))
    widgets.lblTheme:SetText(self:L("OPT_THEME"))
    widgets.btnThemeClassic.label:SetText(self:L("THEME_CLASSIC"))
    widgets.btnThemeDark.label:SetText(self:L("THEME_DARK"))
    widgets.btnThemeTransparent.label:SetText(self:L("THEME_TRANSPARENT"))
    local theme = s.theme or "classic"
    StyleSegmentedBtn(widgets.btnThemeClassic, theme == "classic")
    StyleSegmentedBtn(widgets.btnThemeDark, theme == "dark")
    StyleSegmentedBtn(widgets.btnThemeTransparent, theme == "transparent")

    widgets.cbShowBar.label:SetText(self:L("OPT_SHOW_BAR"))
    widgets.cbShowBar:SetChecked(s.showBar)

    widgets.cbLockBar.label:SetText(self:L("OPT_LOCK_BAR"))
    widgets.cbLockBar:SetChecked(s.locked)

    widgets.cbShowMM.label:SetText(self:L("OPT_SHOW_MINIMAP"))
    widgets.cbShowMM:SetChecked(s.showMinimap)

    widgets.cbSteadyGph.label:SetText(self:L("OPT_STEADY_GPH"))
    widgets.cbSteadyGph:SetChecked(s.steadyEarlyGph)

    widgets.cbColorblind.label:SetText(self:L("OPT_COLORBLIND"))
    widgets.cbColorblind:SetChecked(s.colorblindMoney)

    widgets.sliderScale._updating = true
    widgets.sliderScale.title:SetText(self:L("OPT_SCALE"))
    widgets.sliderScale:SetValue(s.scale or 1.0)
    widgets.sliderScale.valText:SetText(string.format("%d%%", math.floor((s.scale or 1.0) * 100 + 0.5)))
    widgets.sliderScale._updating = false

    widgets.sliderAlpha._updating = true
    widgets.sliderAlpha.title:SetText(self:L("OPT_BG_ALPHA"))
    widgets.sliderAlpha:SetValue(s.bgAlpha or 0.78)
    widgets.sliderAlpha.valText:SetText(string.format("%d%%", math.floor((s.bgAlpha or 0.78) * 100 + 0.5)))
    widgets.sliderAlpha._updating = false

    widgets.sliderLootScale._updating = true
    widgets.sliderLootScale.title:SetText(self:L("OPT_LOOT_SCALE"))
    widgets.sliderLootScale:SetValue(s.lootLogScale or 1.0)
    widgets.sliderLootScale.valText:SetText(string.format("%d%%", math.floor((s.lootLogScale or 1.0) * 100 + 0.5)))
    widgets.sliderLootScale._updating = false

    -- Tab 2: Pricing & Alerts
    widgets.secPricing:SetText(self:L("SEC_PRICING"))
    widgets.lblPricingRule:SetText(self:L("PRICING_RULE_NOTE"))

    widgets.cbAHCut.label:SetText(self:L("OPT_AH_CUT"))
    widgets.cbAHCut:SetChecked(s.subtractAHCut)

    widgets.cbRawGold.label:SetText(self:L("OPT_INCLUDE_RAW"))
    widgets.cbRawGold:SetChecked(s.includeRawGold)

    widgets.cbDeductExp.label:SetText(self:L("OPT_DEDUCT_EXPENSES"))
    widgets.cbDeductExp:SetChecked(s.deductExpenses)

    widgets.cbStaleAH.label:SetText(self:L("OPT_STALE_AH"))
    widgets.cbStaleAH:SetChecked(s.staleAHToVendor)

    widgets.cbBoeGear.label:SetText(self:L("OPT_BOE_GEAR_VENDOR"))
    widgets.cbBoeGear:SetChecked(s.boeGearVendor)

    widgets.cbTooltipPrices.label:SetText(self:L("OPT_ITEM_TOOLTIP"))
    widgets.cbTooltipPrices:SetChecked(s.showItemTooltipPrices)

    widgets.cbAutoScan.label:SetText(self:L("OPT_AUTO_SCAN_AH"))
    widgets.cbAutoScan:SetChecked(s.autoScanAH)

    widgets.cbNotifyAH.label:SetText(self:L("OPT_NOTIFY_AH"))
    widgets.cbNotifyAH:SetChecked(s.notifyAHScan)

    local ahCount = (self.db.ahMeta and self.db.ahMeta.itemCount) or 0
    local ahLast = (self.db.ahMeta and self.db.ahMeta.lastAnyUpdate) or 0
    local statusStr = self:L("AH_CACHE_INFO") .. ": " .. string.format(self:L("AH_ITEMS_COUNT"), ahCount)
    if ahLast > 0 then
        statusStr = statusStr .. "  |  " .. string.format(self:L("AH_LAST_SCAN"), self:FormatRelativeTime(ahLast))
    end
    widgets.ahStatusText:SetText(statusStr)

    widgets.overridesText:SetText(string.format(self:L("OVERRIDES_COUNT_FMT"), self:GetItemOverridesCount()))
    widgets.btnClearOverrides:SetText(self:L("BTN_CLEAR_OVERRIDES"))

    widgets.secAlerts:SetText(self:L("SEC_ALERTS"))
    widgets.cbBigDrop.label:SetText(self:L("OPT_BIG_DROP"))
    widgets.cbBigDrop:SetChecked(s.bigDropAlert)

    local bd1 = math.max(1, math.floor(tonumber(s.bigDropThresholdGold) or 5))
    local bd2 = math.max(1, math.floor(tonumber(s.bigDropTier2Gold) or 25))
    local bd3 = math.max(1, math.floor(tonumber(s.bigDropTier3Gold) or 100))
    widgets.bigDropEditBox:SetText(tostring(bd1))
    widgets.bigDropTier2Box:SetText(tostring(bd2))
    widgets.bigDropTier3Box:SetText(tostring(bd3))
    widgets.btnTestAlert:SetText(self:L("BTN_TEST_ALERT"))
    local tierBoxes = { widgets.bigDropEditBox, widgets.bigDropTier2Box, widgets.bigDropTier3Box }
    local tierLabels = { widgets.lblTier1, widgets.lblTier2, widgets.lblTier3, widgets.lblBigDropSuffix }
    for _, box in ipairs(tierBoxes) do
        if s.bigDropAlert then
            box:Enable()
            box:SetAlpha(1.0)
        else
            box:ClearFocus()
            box:Disable()
            box:SetAlpha(0.4)
        end
    end
    for _, lbl in ipairs(tierLabels) do
        lbl:SetAlpha(s.bigDropAlert and 1.0 or 0.4)
    end

    widgets.cbBigDropSound.label:SetText(self:L("OPT_BIG_DROP_SOUND"))
    widgets.cbBigDropSound:SetChecked(s.bigDropSound)

    -- Tab 3: Session & Goals
    widgets.secAutoPause:SetText(self:L("SEC_AUTOPAUSE"))
    widgets.cbAutoStart.label:SetText(self:L("OPT_AUTO_START"))
    widgets.cbAutoStart:SetChecked(s.autoStart)

    widgets.cbAutoPause.label:SetText(self:L("OPT_AUTO_PAUSE"))
    widgets.cbAutoPause:SetChecked(s.autoPauseAFK)

    local idleMin = math.max(1, math.floor(tonumber(s.idlePauseMinutes) or 2))
    widgets.idleEditBox:SetText(tostring(idleMin))
    widgets.lblIdleSuffix:SetText(self:L("OPT_IDLE_MIN_SUFFIX"))
    if s.autoPauseAFK then
        widgets.idleEditBox:Enable()
        widgets.idleEditBox:SetAlpha(1.0)
        widgets.lblIdleSuffix:SetAlpha(1.0)
    else
        widgets.idleEditBox:ClearFocus()
        widgets.idleEditBox:Disable()
        widgets.idleEditBox:SetAlpha(0.4)
        widgets.lblIdleSuffix:SetAlpha(0.4)
    end

    widgets.cbAutoPauseCity.label:SetText(self:L("OPT_AUTO_PAUSE_CITY"))
    widgets.cbAutoPauseCity:SetChecked(s.autoPauseCity)

    widgets.cbAutoPauseFly.label:SetText(self:L("OPT_AUTO_PAUSE_FLY"))
    widgets.cbAutoPauseFly:SetChecked(s.autoPauseFlying)

    widgets.cbAutoSave.label:SetText(self:L("OPT_AUTO_SAVE"))
    widgets.cbAutoSave:SetChecked(s.autoSaveOnReset)

    widgets.cbRestoreSession.label:SetText(self:L("OPT_RESTORE_SESSION"))
    widgets.cbRestoreSession:SetChecked(s.restoreSession)

    widgets.secGoals:SetText(self:L("SEC_GOALS"))
    widgets.lblGoalType:SetText(self:L("OPT_GOAL_TYPE"))
    widgets.btnGoalNone.label:SetText(self:L("GOAL_NONE"))
    widgets.btnGoalGold.label:SetText(self:L("GOAL_GOLD"))
    widgets.btnGoalHonor.label:SetText(self:L("GOAL_HONOR"))

    local gType = s.goalType or "none"
    StyleSegmentedBtn(widgets.btnGoalNone, gType == "none")
    StyleSegmentedBtn(widgets.btnGoalGold, gType == "gold")
    StyleSegmentedBtn(widgets.btnGoalHonor, gType == "honor")

    widgets.lblGoalTarget:SetText(self:L("OPT_GOAL_TARGET"))
    local gAmt = math.max(1, math.floor(tonumber(s.goalAmount) or 100))
    widgets.goalEditBox:SetText(tostring(gAmt))
    widgets.lblGoalUnit:SetText(gType == "honor" and "Honor" or "Gold")
    if gType ~= "none" then
        widgets.goalEditBox:Enable()
        widgets.goalEditBox:SetAlpha(1.0)
        widgets.lblGoalTarget:SetAlpha(1.0)
        widgets.lblGoalUnit:SetAlpha(1.0)
    else
        widgets.goalEditBox:ClearFocus()
        widgets.goalEditBox:Disable()
        widgets.goalEditBox:SetAlpha(0.4)
        widgets.lblGoalTarget:SetAlpha(0.4)
        widgets.lblGoalUnit:SetAlpha(0.4)
    end

    widgets.cbGoalSound.label:SetText(self:L("OPT_GOAL_SOUND"))
    widgets.cbGoalSound:SetChecked(s.goalSound)
    widgets.btnSaveRun:SetText(self:L("BTN_SAVE_RUN"))

    -- Tab 4: Misc
    widgets.secPinnedMisc:SetText(self:L("SEC_PINNED_MISC"))
    widgets.lblPinHint:SetText(self:L("OPT_PIN_HINT"))
    widgets.btnPinSet:SetText(self:L("BTN_PIN_SET"))
    widgets.btnPinClear:SetText(self:L("BTN_PIN_CLEAR"))
    if s.pinnedItemID and s.pinnedItemID > 0 then
        widgets.pinSlot.icon:SetTexture((s.pinnedItemIcon and s.pinnedItemIcon ~= 0) and s.pinnedItemIcon or self.ICON_TEXTURE)
        widgets.pinEditBox:SetText((s.pinnedItemName and s.pinnedItemName ~= "") and s.pinnedItemName or tostring(s.pinnedItemID))
    else
        widgets.pinSlot.icon:SetTexture("Interface\\Buttons\\UI-EmptySlot-Disabled")
        widgets.pinEditBox:SetText("")
    end
    widgets.cbShowPinnedBar.label:SetText(self:L("OPT_SHOW_PINNED_BAR"))
    widgets.cbShowPinnedBar:SetChecked(s.showPinnedItemOnBar)
    widgets.cbMobTTDrop.label:SetText(self:L("OPT_MOB_TT_DROP"))
    widgets.cbMobTTDrop:SetChecked(s.showMobTooltipDropRate)

    widgets.secRogueMisc:SetText(self:L("SEC_ROGUE_MISC"))
    widgets.cbPPTotal.label:SetText(self:L("OPT_SHOW_PP_TOTAL"))
    widgets.cbPPTotal:SetChecked(s.showPickPocketTotal)

    local allPP = self:GetAllTimePickPocket()
    local ppTotal = (allPP.coins or 0) + (allPP.loot or 0)
    widgets.ppSummaryText:SetText("|cfffff468" .. self:L("LABEL_PP_ALLTIME") .. ":|r " .. self:FormatMoney(ppTotal, false))
    widgets.btnResetPP:SetText(self:L("BTN_RESET_PP"))

    widgets.secTipsMisc:SetText(self:L("SEC_TIPS_MISC"))
    widgets.cbTrackTips.label:SetText(self:L("OPT_TRACK_TIPS"))
    widgets.cbTrackTips:SetChecked(s.trackTips)
    local tipCap = math.max(0, math.floor(tonumber(s.tipMaxGold) or 50))
    widgets.tipCapEditBox:SetText(tostring(tipCap))
    if s.trackTips then
        widgets.tipCapEditBox:Enable()
        widgets.tipCapEditBox:SetAlpha(1.0)
        widgets.lblTipCapSuffix:SetAlpha(1.0)
    else
        widgets.tipCapEditBox:ClearFocus()
        widgets.tipCapEditBox:Disable()
        widgets.tipCapEditBox:SetAlpha(0.4)
        widgets.lblTipCapSuffix:SetAlpha(0.4)
    end
    widgets.cbShowTipsBar.label:SetText(self:L("OPT_SHOW_TIPS_BAR"))
    widgets.cbShowTipsBar:SetChecked(s.showTipsOnBar)
    local tAll = self:GetAllTimeTips()
    widgets.tipsSummaryText:SetText("|cff66ffcc" .. string.format(
        self:L("TIPS_SUMMARY_FMT"),
        tAll.count or 0, self:FormatMoney(tAll.total or 0, true),
        tAll.serviceCount or 0, tAll.directCount or 0
    ) .. "|r")
    widgets.btnResetTips:SetText(self:L("BTN_RESET_TIPS"))

    widgets.secProfMisc:SetText(self:L("SEC_PROF_MISC"))
    widgets.cbTrackGather.label:SetText(self:L("OPT_TRACK_GATHER"))
    widgets.cbTrackGather:SetChecked(s.trackGathering)
    widgets.cbTrackDE.label:SetText(self:L("OPT_TRACK_DE"))
    widgets.cbTrackDE:SetChecked(s.trackDisenchant)
    widgets.btnResetProfs:SetText(self:L("BTN_RESET_PROFS"))

    local g = self:GetAllTimeGathering()
    widgets.profLine1:SetText(string.format(
        "|cffcccccc%s:|r %d (%s)  |cff666666|| |r|cff55ff55%s:|r %d (%s)",
        self:L("GATHER_MINING"), g.mining.count or 0, self:FormatMoney(g.mining.value or 0, true),
        self:L("GATHER_HERB"), g.herbalism.count or 0, self:FormatMoney(g.herbalism.value or 0, true)
    ))
    widgets.profLine2:SetText(string.format(
        "|cffffcc88%s:|r %d (%s)  |cff666666|| |r|cff66ccff%s:|r %d (%s)",
        self:L("GATHER_SKIN"), g.skinning.count or 0, self:FormatMoney(g.skinning.value or 0, true),
        self:L("GATHER_FISH"), g.fishing.count or 0, self:FormatMoney(g.fishing.value or 0, true)
    ))
    local de = self:GetAllTimeDisenchant()
    local deNet = de.netProfit or 0
    local deColor = deNet >= 0 and "|cff55ff55+" or "|cffff5555"
    widgets.profLineDE:SetText("|cffb388ff" .. self:L("LABEL_DISENCHANT") .. ":|r " ..
        string.format(self:L("DE_PROFIT_FMT"), de.count or 0, deColor .. self:FormatMoney(deNet, true) .. "|r"))

    widgets.secHofMisc:SetText(self:L("SEC_HOF_MISC"))
    widgets.btnResetHof:SetText(self:L("BTN_RESET_HOF"))
    local rec = self:GetRecords()
    widgets.hofLine1:SetText(string.format(
        "|cffffd100%s|r %s  |cff666666|| |r|cffff9966%s|r %s",
        self:L("HOF_ALLTIME_GOLD"), self:FormatMoney(rec.allTimeGold or 0, true),
        self:L("HOF_ALLTIME_KILLS"), self:FormatCompactNumber(rec.allTimeKills or 0)
    ))
    if rec.bestDrop then
        widgets.hofLineDrop:SetText(string.format(
            "|cffffd100%s|r %s — %s |cff888888(%s)|r",
            self:L("HOF_BEST_DROP"), rec.bestDrop.link or rec.bestDrop.name,
            self:FormatMoney(rec.bestDrop.value or 0, true), rec.bestDrop.zone or ""
        ))
    else
        widgets.hofLineDrop:SetText("|cffffd100" .. self:L("HOF_BEST_DROP") .. "|r |cff888888" .. self:L("HOF_NONE") .. "|r")
    end
    local bestGphStr = rec.bestGph and (self:FormatMoney(rec.bestGph.gph or 0, true) .. "/h (" .. (rec.bestGph.zone or "") .. ")") or self:L("HOF_NONE")
    local longStr = rec.longestSession and self:FormatElapsed(rec.longestSession.elapsed or 0) or self:L("HOF_NONE")
    widgets.hofLineRuns:SetText(string.format(
        "|cff55ff55%s|r %s  |cff666666|| |r|cffcccccc%s|r %s",
        self:L("HOF_BEST_GPH"), bestGphStr, self:L("HOF_LONGEST"), longStr
    ))

    widgets.secTrackingMisc:SetText(self:L("SEC_TRACKING_MISC"))
    widgets.cbTrackInst.label:SetText(self:L("OPT_TRACK_INST"))
    widgets.cbTrackInst:SetChecked(s.trackInstances)

    widgets.cbKillsTT.label:SetText(self:L("OPT_SHOW_KILLS_TT"))
    widgets.cbKillsTT:SetChecked(s.showKillsInTooltip)

    widgets.cbShowMapStats.label:SetText(self:L("OPT_SHOW_MAP_STATS"))
    widgets.cbShowMapStats:SetChecked(s.showMapStats)

    widgets.secToolsMisc:SetText(self:L("SEC_TOOLS_MISC"))
    widgets.btnScanAH:SetText(self:L("BTN_SCAN_AH"))
    widgets.btnResetPos:SetText(self:L("BTN_RESET_POS"))
    widgets.btnClearAH:SetText(self:L("BTN_CLEAR_AH"))

    -- Bottom Action Bar + Version Footer
    widgets.btnReset:SetText(self:L("BTN_RESET_SESSION"))
    widgets.btnPause:SetText(self.session.paused and self:L("BTN_RESUME") or self:L("BTN_PAUSE"))
    widgets.btnLootLog:SetText(self:L("BTN_LOOT_LOG"))
    widgets.btnHistory:SetText(self:L("BTN_HISTORY"))
    widgets.btnShare:SetText(self:L("BTN_SHARE"))
    widgets.versionFooter:SetText("Hourly v" .. tostring(self.VERSION))

    if self.blizzPanelHint then
        self.blizzPanelHint:SetText(self:L("BLIZZ_OPEN_HINT"))
    end
    if self.blizzOpenBtn then
        self.blizzOpenBtn:SetText(self:L("BTN_OPEN_SETTINGS"))
    end
end

function Hourly:ToggleSettingsFrame()
    local f = BuildSettingsFrame()
    if f:IsShown() then
        f:Hide()
    else
        self:RefreshSettingsUI()
        f:Show()
    end
end

-- ============================================================================
-- Blizzard Settings Panel Registration (Modern WoW 16001)
-- ============================================================================

function Hourly:InitSettings()
    BuildSettingsFrame()

    if Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory then
        local panel = CreateFrame("Frame")
        panel.name = "Hourly"

        local logo = panel:CreateTexture(nil, "ARTWORK")
        logo:SetSize(28, 28)
        logo:SetPoint("TOPLEFT", panel, "TOPLEFT", 16, -16)
        logo:SetTexture(self.ICON_TEXTURE)
        logo:SetTexCoord(0.08, 0.92, 0.08, 0.92)

        local title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        title:SetPoint("LEFT", logo, "RIGHT", 10, 0)
        title:SetText("|cffffd100Hourly|r |cff888888v" .. self.VERSION .. "|r")

        local hint = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        hint:SetPoint("TOPLEFT", logo, "BOTTOMLEFT", 0, -16)
        hint:SetText(self:L("BLIZZ_OPEN_HINT"))
        self.blizzPanelHint = hint

        local openBtn = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
        openBtn:SetSize(180, 26)
        openBtn:SetPoint("TOPLEFT", hint, "BOTTOMLEFT", 0, -14)
        openBtn:SetText(self:L("BTN_OPEN_SETTINGS"))
        openBtn:SetScript("OnClick", function()
            Hourly:ToggleSettingsFrame()
        end)
        self.blizzOpenBtn = openBtn

        local category = Settings.RegisterCanvasLayoutCategory(panel, panel.name)
        Settings.RegisterAddOnCategory(category)
        self.settingsCategory = category
    end
end
