local addonName, Hourly = ...

local settingsFrame = nil
local widgets = {}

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
-- Standalone Settings Frame
-- ============================================================================

local function BuildSettingsFrame()
    if settingsFrame then return settingsFrame end

    local f = CreateFrame("Frame", "HourlySettingsFrame", UIParent, "BackdropTemplate")
    f:SetSize(466, 716)
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 10)
    f:SetFrameStrata("DIALOG")
    f:SetMovable(true)
    f:EnableMouse(true)
    f:SetClampedToScreen(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:SetBackdrop(PANEL_BACKDROP)
    f:SetBackdropColor(0.07, 0.07, 0.09, 0.95)
    f:SetBackdropBorderColor(0.75, 0.60, 0.18, 0.95)
    f:Hide()

    if UISpecialFrames then
        table.insert(UISpecialFrames, "HourlySettingsFrame")
    end

    -- Header with Coin Logo
    local logo = f:CreateTexture(nil, "ARTWORK")
    logo:SetSize(20, 20)
    logo:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -12)
    logo:SetTexture(Hourly.ICON_TEXTURE)
    logo:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    widgets.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    widgets.title:SetPoint("LEFT", logo, "RIGHT", 8, 0)

    local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    closeBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -2, -2)

    -- ------------------------------------------------------------------------
    -- Section 1: Metrics (Independently Selectable)
    -- ------------------------------------------------------------------------
    local y = -42
    widgets.secMetrics = CreateSectionHeader(f, 16, y)

    y = y - 22
    widgets.cbGPH = CreateCheckbox(f, 16, y, "showGoldPerHour")
    widgets.cbPPTotal = CreateCheckbox(f, 235, y, "showPickPocketTotal")

    y = y - 22
    widgets.cbXPM = CreateCheckbox(f, 16, y, "showXPPerMin")
    widgets.cbXPH = CreateCheckbox(f, 235, y, "showXPPerHour")

    y = y - 22
    widgets.cbTTL = CreateCheckbox(f, 16, y, "showXPTTL")

    y = y - 22
    widgets.cbHPH = CreateCheckbox(f, 16, y, "showHonorPerHour")
    widgets.cbRPH = CreateCheckbox(f, 235, y, "showRepPerHour")

    -- ------------------------------------------------------------------------
    -- Section 2: Pricing & Auction House
    -- ------------------------------------------------------------------------
    y = y - 30
    widgets.secPricing = CreateSectionHeader(f, 16, y)

    y = y - 20
    widgets.lblPricingRule = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    widgets.lblPricingRule:SetPoint("TOPLEFT", f, "TOPLEFT", 18, y)
    widgets.lblPricingRule:SetWidth(430)
    widgets.lblPricingRule:SetJustifyH("LEFT")

    y = y - 28
    widgets.cbAHCut = CreateCheckbox(f, 16, y, "subtractAHCut")

    y = y - 22
    widgets.cbRawGold = CreateCheckbox(f, 16, y, "includeRawGold")

    y = y - 22
    widgets.cbAutoScan = CreateCheckbox(f, 16, y, "autoScanAH")

    y = y - 22
    widgets.cbNotifyAH = CreateCheckbox(f, 16, y, "notifyAHScan")

    y = y - 24
    widgets.ahStatusText = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    widgets.ahStatusText:SetPoint("TOPLEFT", f, "TOPLEFT", 20, y)

    -- ------------------------------------------------------------------------
    -- Section 3: Appearance & Behavior
    -- ------------------------------------------------------------------------
    y = y - 22
    widgets.secAppear = CreateSectionHeader(f, 16, y)

    y = y - 22
    widgets.cbShowBar = CreateCheckbox(f, 16, y, "showBar")
    widgets.cbLockBar = CreateCheckbox(f, 235, y, "locked")

    y = y - 22
    widgets.cbShowMM = CreateCheckbox(f, 16, y, "showMinimap")

    y = y - 22
    widgets.cbAutoStart = CreateCheckbox(f, 16, y, "autoStart")

    y = y - 22
    widgets.cbAutoPause = CreateCheckbox(f, 16, y, "autoPauseAFK", function()
        Hourly:CheckAutoPause()
    end)

    -- Editable idle minutes box (enabled only when Auto-pause AFK/idle is checked)
    local idleBox = CreateFrame("EditBox", "HourlyIdleMinBox", f, "BackdropTemplate")
    idleBox:SetSize(38, 19)
    idleBox:SetPoint("TOPLEFT", f, "TOPLEFT", 268, y - 2)
    idleBox:SetBackdrop(PANEL_BACKDROP)
    idleBox:SetBackdropColor(0.10, 0.10, 0.13, 0.95)
    idleBox:SetBackdropBorderColor(0.55, 0.45, 0.20, 0.9)
    idleBox:SetFontObject("GameFontHighlightSmall")
    idleBox:SetJustifyH("CENTER")
    idleBox:SetAutoFocus(false)
    idleBox:SetNumeric(true)
    idleBox:SetMaxLetters(3)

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

    widgets.lblIdleSuffix = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    widgets.lblIdleSuffix:SetPoint("LEFT", idleBox, "RIGHT", 6, 0)

    y = y - 22
    widgets.cbAutoPauseCity = CreateCheckbox(f, 16, y, "autoPauseCity", function()
        Hourly:CheckAutoPause()
    end)

    y = y - 22
    widgets.cbAutoPauseFly = CreateCheckbox(f, 16, y, "autoPauseFlying", function()
        Hourly:CheckAutoPause()
    end)

    y = y - 22
    widgets.cbAutoSave = CreateCheckbox(f, 16, y, "autoSaveOnReset")

    y = y - 22
    widgets.cbRestoreSession = CreateCheckbox(f, 16, y, "restoreSession")

    y = y - 30
    widgets.sliderScale = CreateModernSlider(f, 20, y, 198, 0.75, 1.50, 0.05, function(val)
        Hourly.db.settings.scale = val
        if Hourly.ApplyBarSettings then Hourly:ApplyBarSettings() end
        widgets.sliderScale.valText:SetText(string.format("%d%%", math.floor(val * 100 + 0.5)))
    end)

    widgets.sliderAlpha = CreateModernSlider(f, 244, y, 198, 0.0, 1.0, 0.05, function(val)
        Hourly.db.settings.bgAlpha = val
        if Hourly.ApplyBarSettings then Hourly:ApplyBarSettings() end
        widgets.sliderAlpha.valText:SetText(string.format("%d%%", math.floor(val * 100 + 0.5)))
    end)

    y = y - 38
    widgets.sliderLootScale = CreateModernSlider(f, 20, y, 198, 0.75, 1.50, 0.05, function(val)
        Hourly.db.settings.lootLogScale = val
        if Hourly.ApplyLootLogSettings then Hourly:ApplyLootLogSettings() end
        widgets.sliderLootScale.valText:SetText(string.format("%d%%", math.floor(val * 100 + 0.5)))
    end)

    -- ------------------------------------------------------------------------
    -- Section 4: Actions (2 rows x 4 buttons)
    -- ------------------------------------------------------------------------
    y = y - 42
    widgets.secActions = CreateSectionHeader(f, 16, y)

    y = y - 24
    widgets.btnReset = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    widgets.btnReset:SetSize(103, 22)
    widgets.btnReset:SetPoint("TOPLEFT", f, "TOPLEFT", 18, y)
    widgets.btnReset:SetScript("OnClick", function() Hourly:ResetSession(false) end)

    widgets.btnPause = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    widgets.btnPause:SetSize(103, 22)
    widgets.btnPause:SetPoint("LEFT", widgets.btnReset, "RIGHT", 6, 0)
    widgets.btnPause:SetScript("OnClick", function() Hourly:TogglePause(false) end)

    widgets.btnLootLog = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    widgets.btnLootLog:SetSize(103, 22)
    widgets.btnLootLog:SetPoint("LEFT", widgets.btnPause, "RIGHT", 6, 0)
    widgets.btnLootLog:SetScript("OnClick", function() Hourly:ToggleLootLog() end)

    widgets.btnHistory = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    widgets.btnHistory:SetSize(103, 22)
    widgets.btnHistory:SetPoint("LEFT", widgets.btnLootLog, "RIGHT", 6, 0)
    widgets.btnHistory:SetScript("OnClick", function()
        if Hourly.ToggleHistoryFrame then Hourly:ToggleHistoryFrame() end
    end)

    y = y - 28
    widgets.btnSaveRun = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    widgets.btnSaveRun:SetSize(103, 22)
    widgets.btnSaveRun:SetPoint("TOPLEFT", f, "TOPLEFT", 18, y)
    widgets.btnSaveRun:SetScript("OnClick", function() Hourly:SaveCurrentRun(nil, false) end)

    widgets.btnScanAH = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    widgets.btnScanAH:SetSize(103, 22)
    widgets.btnScanAH:SetPoint("LEFT", widgets.btnSaveRun, "RIGHT", 6, 0)
    widgets.btnScanAH:SetScript("OnClick", function() Hourly:TriggerAHScan(true) end)

    widgets.btnResetPos = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    widgets.btnResetPos:SetSize(103, 22)
    widgets.btnResetPos:SetPoint("LEFT", widgets.btnScanAH, "RIGHT", 6, 0)
    widgets.btnResetPos:SetScript("OnClick", function() Hourly:ResetBarPosition() end)

    widgets.btnClearAH = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    widgets.btnClearAH:SetSize(103, 22)
    widgets.btnClearAH:SetPoint("LEFT", widgets.btnResetPos, "RIGHT", 6, 0)
    widgets.btnClearAH:SetScript("OnClick", function() Hourly:ClearAHCache() end)

    settingsFrame = f
    return f
end

function Hourly:RefreshSettingsUI()
    if not settingsFrame then return end
    local s = self.db.settings

    widgets.title:SetText("|cffffd100" .. self:L("SETTINGS_TITLE") .. "|r")
    widgets.secMetrics:SetText(self:L("SEC_METRICS"))
    widgets.secPricing:SetText(self:L("SEC_PRICING"))
    widgets.secAppear:SetText(self:L("SEC_APPEARANCE"))
    widgets.secActions:SetText(self:L("SEC_ACTIONS"))

    widgets.cbGPH.label:SetText(self:L("OPT_SHOW_GPH"))
    widgets.cbGPH:SetChecked(s.showGoldPerHour)

    widgets.cbPPTotal.label:SetText(self:L("OPT_SHOW_PP_TOTAL"))
    widgets.cbPPTotal:SetChecked(s.showPickPocketTotal)

    widgets.cbXPM.label:SetText(self:L("OPT_SHOW_XPM"))
    widgets.cbXPM:SetChecked(s.showXPPerMin)

    widgets.cbXPH.label:SetText(self:L("OPT_SHOW_XPH"))
    widgets.cbXPH:SetChecked(s.showXPPerHour)

    widgets.cbTTL.label:SetText(self:L("OPT_SHOW_TTL"))
    widgets.cbTTL:SetChecked(s.showXPTTL)

    widgets.cbHPH.label:SetText(self:L("OPT_SHOW_HPH"))
    widgets.cbHPH:SetChecked(s.showHonorPerHour)

    widgets.cbRPH.label:SetText(self:L("OPT_SHOW_RPH"))
    widgets.cbRPH:SetChecked(s.showRepPerHour)

    widgets.lblPricingRule:SetText(self:L("PRICING_RULE_NOTE"))

    widgets.cbAHCut.label:SetText(self:L("OPT_AH_CUT"))
    widgets.cbAHCut:SetChecked(s.subtractAHCut)

    widgets.cbRawGold.label:SetText(self:L("OPT_INCLUDE_RAW"))
    widgets.cbRawGold:SetChecked(s.includeRawGold)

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

    widgets.cbShowBar.label:SetText(self:L("OPT_SHOW_BAR"))
    widgets.cbShowBar:SetChecked(s.showBar)

    widgets.cbLockBar.label:SetText(self:L("OPT_LOCK_BAR"))
    widgets.cbLockBar:SetChecked(s.locked)

    widgets.cbShowMM.label:SetText(self:L("OPT_SHOW_MINIMAP"))
    widgets.cbShowMM:SetChecked(s.showMinimap)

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

    widgets.btnReset:SetText("Reset")
    widgets.btnPause:SetText(self.session.paused and self:L("BTN_RESUME") or self:L("BTN_PAUSE"))
    widgets.btnLootLog:SetText(self:L("BTN_LOOT_LOG"))
    widgets.btnHistory:SetText(self:L("BTN_HISTORY"))
    widgets.btnSaveRun:SetText(self:L("BTN_SAVE_RUN"))
    widgets.btnScanAH:SetText(self:L("BTN_SCAN_AH"))
    widgets.btnResetPos:SetText("Reset Pos")
    widgets.btnClearAH:SetText("Clear AH")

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
