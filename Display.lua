local addonName, Hourly = ...

local barFrame = nil
local coinBtn = nil
local playPauseBtn = nil
local textLabel = nil
local lootLogFrame = nil
local lootLogRows = {}

local BAR_BACKDROP = {
    bgFile = "Interface\\Buttons\\WHITE8x8",
    edgeFile = "Interface\\Buttons\\WHITE8x8",
    tile = false,
    edgeSize = 1,
    insets = { left = 1, right = 1, top = 1, bottom = 1 },
}

-- ============================================================================
-- Crisp Vector-Style Pause (||) / Play (Triangle) Button Helper
-- ============================================================================

local function CreatePlayPauseButton(parent)
    local btn = CreateFrame("Button", "HourlyPlayPauseBtn", parent)
    btn:SetSize(15, 15)
    btn:RegisterForClicks("LeftButtonUp")

    local hl = btn:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.16)

    -- Pause icon: two crisp vertical bars
    local pLeft = btn:CreateTexture(nil, "ARTWORK")
    pLeft:SetSize(3, 10)
    pLeft:SetPoint("CENTER", btn, "CENTER", -2.5, 0)
    pLeft:SetColorTexture(1.0, 0.82, 0.25, 0.95)

    local pRight = btn:CreateTexture(nil, "ARTWORK")
    pRight:SetSize(3, 10)
    pRight:SetPoint("CENTER", btn, "CENTER", 2.5, 0)
    pRight:SetColorTexture(1.0, 0.82, 0.25, 0.95)

    -- Play icon: crisp 5-slice right-pointing triangle (100% texture-safe on all clients)
    local playSlices = {}
    local heights = { 10, 8, 6, 4, 2 }
    for idx, h in ipairs(heights) do
        local s = btn:CreateTexture(nil, "ARTWORK")
        s:SetSize(2, h)
        s:SetPoint("LEFT", btn, "LEFT", 3 + (idx - 1) * 1.8, 0)
        s:SetColorTexture(0.25, 0.95, 0.35, 0.98)
        playSlices[idx] = s
    end

    btn.pauseParts = { pLeft, pRight }
    btn.playParts = playSlices

    function btn:SetPlayingState(isRunning)
        self._isRunning = isRunning
        for _, t in ipairs(self.pauseParts) do
            if isRunning then t:Show() else t:Hide() end
        end
        for _, t in ipairs(self.playParts) do
            if isRunning then t:Hide() else t:Show() end
        end
    end

    btn:SetScript("OnClick", function()
        Hourly:TogglePause(false)
    end)

    btn:SetScript("OnEnter", function(selfBtn)
        if GameTooltip then
            GameTooltip:SetOwner(selfBtn, "ANCHOR_BOTTOM")
            GameTooltip:ClearLines()
            if selfBtn._isRunning then
                GameTooltip:AddLine("|cffffd100" .. Hourly:L("TT_CLICK_PAUSE") .. "|r")
            else
                GameTooltip:AddLine("|cff44ff44" .. Hourly:L("TT_CLICK_PLAY") .. "|r")
            end
            GameTooltip:Show()
        end
    end)

    btn:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)

    btn:SetPlayingState(false)
    return btn
end

local function GetPauseTag(m)
    if not m.autoPaused then
        return Hourly:L("PAUSED_TAG")
    end
    if m.autoPauseReason == "CITY" then
        return Hourly:L("CITY_PAUSED_TAG")
    elseif m.autoPauseReason == "FLY" then
        return Hourly:L("FLY_PAUSED_TAG")
    elseif m.autoPauseReason == "RELOG" then
        return Hourly:L("PAUSED_TAG")
    end
    return Hourly:L("AUTO_PAUSED_TAG")
end

-- ============================================================================
-- Shared Rich Session Tooltip (Used by both 1-line Bar and Minimap Coin)
-- ============================================================================

function Hourly:PopulateSessionTooltip(tooltip, isMinimap)
    local m = self:GetMetrics()
    local s = self.db.settings

    tooltip:ClearLines()
    tooltip:AddDoubleLine(
        "|T" .. self.ICON_TEXTURE .. ":14:14:0:0|t |cffffd100" .. self:L("ADDON_TITLE") .. "|r",
        "|cff888888v" .. self.VERSION .. "|r"
    )
    tooltip:AddLine(" ")

    -- Session time & state
    local stateStr = self:FormatElapsed(m.elapsed)
    if m.paused then
        stateStr = "|cffff8800" .. GetPauseTag(m) .. "|r (" .. stateStr .. ")"
    elseif not m.started then
        stateStr = "|cff888888" .. self:L("IDLE_HINT") .. "|r"
    end
    tooltip:AddDoubleLine("|cffcccccc" .. self:L("SESSION_TIME") .. ":|r", stateStr, 1, 1, 1, 1, 1, 1)

    -- Gold/hour section (unified G/h + detailed AH/Vendor/Raw breakdown)
    tooltip:AddDoubleLine("|cffffd100" .. self:L("LABEL_GPH") .. ":|r", self:FormatMoney(m.gph, false))
    tooltip:AddDoubleLine("|cffcccccc" .. self:L("TOTAL_GOLD") .. ":|r", self:FormatMoney(m.totalGold, false))
    tooltip:AddDoubleLine(
        "  |cff55ff55" .. self:L("AH_LOOT_VALUE") .. " (" .. m.ahItemsCount .. "):|r",
        self:FormatMoney(m.ahLootGold, false)
    )
    tooltip:AddDoubleLine(
        "  |cffaaaaaa" .. self:L("VENDOR_LOOT_VALUE") .. " (" .. m.vendorItemsCount .. "):|r",
        self:FormatMoney(m.vendorLootGold, false)
    )
    if s.includeRawGold then
        tooltip:AddDoubleLine("  |cffaaaaaa" .. self:L("RAW_GOLD") .. ":|r", self:FormatMoney(m.rawGold, false))
    end

    -- Rogue All-Time Pick Pocket breakdown (shown for Rogues or whenever all-time PP > 0)
    if self:IsRogue() or m.pickPocketAllTotal > 0 then
        tooltip:AddLine(" ")
        tooltip:AddDoubleLine("|cfffff468" .. self:L("LABEL_PP_ALLTIME") .. ":|r", self:FormatMoney(m.pickPocketAllTotal, false))
        tooltip:AddDoubleLine("  |cffaaaaaa" .. self:L("PICKPOCKET_COINS") .. ":|r", self:FormatMoney(m.pickPocketAllCoins, false))
        tooltip:AddDoubleLine("  |cffaaaaaa" .. self:L("PICKPOCKET_ITEMS") .. ":|r", self:FormatMoney(m.pickPocketAllLoot, false))
        if m.pickPocketSession > 0 then
            tooltip:AddDoubleLine("  |cfffff468" .. self:L("LABEL_PP_SESSION") .. ":|r", self:FormatMoney(m.pickPocketSession, false))
        end
    end

    -- XP section
    if s.showXPPerMin or s.showXPPerHour or m.xpGained > 0 then
        tooltip:AddLine(" ")
        tooltip:AddDoubleLine(
            "|cffb388ff" .. self:L("LABEL_XPM") .. ":|r",
            "|cffffffff" .. self:FormatCompactNumber(m.xpm) .. "|r"
        )
        tooltip:AddDoubleLine(
            "|cffb388ff" .. self:L("LABEL_XPH") .. ":|r",
            "|cffffffff" .. self:FormatCompactNumber(m.xph) .. "|r"
        )
        local ttlStr = m.isMaxLevel and self:L("MAX_LEVEL") or self:FormatTTL(m.ttlSeconds)
        tooltip:AddDoubleLine(
            "  |cff999999" .. self:L("TIME_TO_LEVEL") .. ":|r",
            "|cffd1b3ff" .. ttlStr .. "|r"
        )
    end

    -- Honor section
    if s.showHonorPerHour or m.honorGained > 0 then
        tooltip:AddLine(" ")
        tooltip:AddDoubleLine(
            "|cffff6666" .. self:L("LABEL_HPH") .. ":|r",
            "|cffffffff" .. self:FormatCompactNumber(m.hph) .. "|r"
        )
        tooltip:AddDoubleLine(
            "  |cff999999" .. self:L("TOTAL_HONOR") .. ":|r",
            "|cffffffff" .. self:FormatCompactNumber(m.honorGained) .. "|r"
        )
    end

    -- Reputation section
    if s.showRepPerHour or m.repGained > 0 then
        tooltip:AddLine(" ")
        tooltip:AddDoubleLine(
            "|cff33ccff" .. self:L("LABEL_RPH") .. ":|r",
            "|cffffffff" .. self:FormatCompactNumber(m.rph) .. "|r"
        )
        tooltip:AddDoubleLine(
            "  |cff999999" .. self:L("TOTAL_REP") .. ":|r",
            "|cffffffff" .. self:FormatCompactNumber(m.repGained) .. "|r"
        )
        local factions = {}
        for fac, amt in pairs(self.session.repByFaction or {}) do
            table.insert(factions, { name = fac, amount = amt })
        end
        table.sort(factions, function(a, b) return a.amount > b.amount end)
        for i = 1, math.min(#factions, 3) do
            tooltip:AddDoubleLine(
                "    |cff888888" .. factions[i].name .. "|r",
                "|cff66ddff+" .. self:FormatCompactNumber(factions[i].amount) .. "|r"
            )
        end
    end

    -- AH Cache status
    tooltip:AddLine(" ")
    local ahCount = (self.db.ahMeta and self.db.ahMeta.itemCount) or 0
    local ahLast = (self.db.ahMeta and self.db.ahMeta.lastAnyUpdate) or 0
    tooltip:AddDoubleLine(
        "|cff66ccff" .. self:L("AH_CACHE_INFO") .. ":|r",
        "|cffffffff" .. string.format(self:L("AH_ITEMS_COUNT"), ahCount) .. "|r"
    )
    if ahLast > 0 then
        tooltip:AddLine("  |cff888888" .. string.format(self:L("AH_LAST_SCAN"), self:FormatRelativeTime(ahLast)) .. "|r")
    else
        tooltip:AddLine("  |cff888888" .. self:L("AH_NEVER_SCANNED") .. "|r")
    end

    -- Top looted items (up to 5, using current sort)
    local log = self:GetSortedLootLog()
    if #log > 0 then
        tooltip:AddLine(" ")
        tooltip:AddLine("|cffffd100" .. self:L("RECENT_LOOT") .. ":|r")
        local shown = math.min(#log, 5)
        for i = 1, shown do
            local entry = log[i]
            local qtyStr = entry.count > 1 and (" x" .. entry.count) or ""
            local srcColor = (entry.source == "AH" or entry.source == "EXTERNAL") and "|cff55ff55" or "|cffaaaaaa"
            local srcTag = entry.source == "AH" and self:L("SRC_AH")
                or (entry.source == "EXTERNAL" and self:L("SRC_EXTERNAL") or self:L("SRC_VENDOR"))
            tooltip:AddDoubleLine(
                "  " .. (entry.link or entry.name) .. qtyStr,
                srcColor .. "[" .. srcTag .. "]|r " .. self:FormatMoney(entry.totalValue, true)
            )
        end
    end

    -- Click hints
    tooltip:AddLine(" ")
    if isMinimap then
        tooltip:AddLine("|cff00ff00" .. self:L("HINT_MM_LEFT") .. "|r")
        tooltip:AddLine("|cff00ff00" .. self:L("HINT_MM_RIGHT") .. "|r")
        tooltip:AddLine("|cff00ff00" .. self:L("HINT_MM_SHIFT_LEFT") .. "|r")
        tooltip:AddLine("|cff888888" .. self:L("HINT_MM_DRAG") .. "|r")
    else
        tooltip:AddLine("|cff00ff00" .. self:L("HINT_BAR_ICON") .. "|r")
        tooltip:AddLine("|cff00ff00" .. self:L("HINT_BAR_RIGHT") .. "|r")
        tooltip:AddLine("|cff00ff00" .. self:L("HINT_BAR_SHIFT_RIGHT") .. "|r")
        if not s.locked then
            tooltip:AddLine("|cff888888" .. self:L("HINT_BAR_LEFT") .. "|r")
        end
    end
end

-- ============================================================================
-- 1-Line Compact Display Text Builder
-- ============================================================================

function Hourly:BuildDisplayString()
    local s = self.db.settings
    local m = self:GetMetrics()
    local parts = {}
    local perMin = self:L("PER_MIN")
    local perHour = self:L("PER_HOUR")

    if s.showGoldPerHour then
        table.insert(parts, self:FormatMoney(m.gph, true) .. "|cffcccccc" .. perHour .. "|r")
    end

    if s.showPickPocketTotal then
        table.insert(parts, "|cfffff468" .. self:L("SHORT_PP") .. ":|r " .. self:FormatMoney(m.pickPocketAllTotal, true))
    end

    local ttlSuffix = ""
    if s.showXPTTL then
        local ttlVal = m.isMaxLevel and self:L("MAX_LEVEL") or self:FormatTTL(m.ttlSeconds)
        ttlSuffix = " |cffd1b3ff(" .. ttlVal .. ")|r"
    end

    if s.showXPPerMin and s.showXPPerHour then
        table.insert(parts, "|cffb388ff" .. self:FormatCompactNumber(m.xpm) .. " XP" .. perMin .. "|r")
        table.insert(parts, "|cffb388ff" .. self:FormatCompactNumber(m.xph) .. " XP" .. perHour .. "|r" .. ttlSuffix)
    elseif s.showXPPerMin then
        table.insert(parts, "|cffb388ff" .. self:FormatCompactNumber(m.xpm) .. " XP" .. perMin .. "|r" .. ttlSuffix)
    elseif s.showXPPerHour then
        table.insert(parts, "|cffb388ff" .. self:FormatCompactNumber(m.xph) .. " XP" .. perHour .. "|r" .. ttlSuffix)
    end

    if s.showHonorPerHour then
        table.insert(parts, "|cffff6666" .. self:FormatCompactNumber(m.hph) .. " Honor" .. perHour .. "|r")
    end

    if s.showRepPerHour then
        table.insert(parts, "|cff33ccff" .. self:FormatCompactNumber(m.rph) .. " Rep" .. perHour .. "|r")
    end

    if #parts == 0 then
        return "|cffaaaaaa" .. self:L("NO_METRICS") .. "|r"
    end

    local line = table.concat(parts, " |cff666666|| |r")
    if m.paused then
        line = line .. " |cffff8800[" .. GetPauseTag(m) .. "]|r"
    end
    return line
end

function Hourly:UpdateDisplay()
    if not barFrame or not textLabel then return end

    local isRunning = self.session.started and (not self.session.paused)
    if playPauseBtn then
        playPauseBtn:SetPlayingState(isRunning)
    end

    textLabel:SetText(self:BuildDisplayString())

    local textWidth = textLabel:GetStringWidth() or 60
    local newWidth = math.max(110, math.floor(textWidth + 54))
    barFrame:SetWidth(newWidth)

    if GameTooltip and GameTooltip:IsShown() then
        local owner = GameTooltip:GetOwner()
        if owner == barFrame or owner == coinBtn then
            self:PopulateSessionTooltip(GameTooltip, false)
            GameTooltip:Show()
        elseif self.minimapButton and owner == self.minimapButton then
            self:PopulateSessionTooltip(GameTooltip, true)
            GameTooltip:Show()
        end
    end
end

function Hourly:ApplyBarSettings()
    if not barFrame then return end
    local s = self.db.settings

    barFrame:SetScale(s.scale or 1.0)
    barFrame:SetBackdropColor(0.06, 0.06, 0.08, s.bgAlpha or 0.78)
    barFrame:SetBackdropBorderColor(0.75, 0.60, 0.18, math.min(1, (s.bgAlpha or 0.78) + 0.15))

    if s.showBar then
        barFrame:Show()
    else
        barFrame:Hide()
    end

    self:UpdateDisplay()
end

function Hourly:ResetBarPosition()
    self.db.settings.point = { "CENTER", "UIParent", "CENTER", 0, 180 }
    if barFrame then
        barFrame:ClearAllPoints()
        barFrame:SetPoint("CENTER", UIParent, "CENTER", 0, 180)
    end
end

-- ============================================================================
-- Loot Log Popup Window (Aggregated, Sortable, Resizable, Scalable)
-- ============================================================================

local function StyleSortBtn(btn, active)
    if active then
        btn:SetBackdropColor(0.55, 0.42, 0.10, 0.90)
        btn:SetBackdropBorderColor(1.0, 0.82, 0.25, 1.0)
        btn.label:SetTextColor(1, 1, 1)
    else
        btn:SetBackdropColor(0.12, 0.12, 0.15, 0.85)
        btn:SetBackdropBorderColor(0.35, 0.35, 0.40, 0.8)
        btn.label:SetTextColor(0.75, 0.75, 0.78)
    end
end

local function CreateSortBtn(parent, width, mode)
    local btn = CreateFrame("Button", nil, parent, "BackdropTemplate")
    btn:SetSize(width, 18)
    btn:SetBackdrop(BAR_BACKDROP)

    local lbl = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    lbl:SetPoint("CENTER", btn, "CENTER", 0, 0)
    btn.label = lbl

    btn:SetScript("OnClick", function()
        Hourly.db.settings.lootLogSort = mode
        Hourly:RefreshLootLog()
    end)
    return btn
end

local function UpdateLootLogLayout(f)
    if not f or not f.content then return end
    local width = f:GetWidth() or 460
    local contentWidth = math.max(300, math.floor(width - 44))
    f.content:SetWidth(contentWidth)
    for _, row in ipairs(lootLogRows) do
        row:SetWidth(contentWidth - 4)
    end
end

function Hourly:ApplyLootLogSettings()
    if not lootLogFrame then return end
    local s = self.db.settings
    lootLogFrame:SetScale(s.lootLogScale or 1.0)
    lootLogFrame:SetSize(s.lootLogWidth or 460, s.lootLogHeight or 325)
    UpdateLootLogLayout(lootLogFrame)
end

local function CreateLootLogFrame()
    if lootLogFrame then return lootLogFrame end

    local s = Hourly.db.settings
    local f = CreateFrame("Frame", "HourlyLootLog", UIParent, "BackdropTemplate")
    f:SetSize(s.lootLogWidth or 460, s.lootLogHeight or 325)
    f:SetScale(s.lootLogScale or 1.0)

    local pt = s.lootLogPoint
    if type(pt) == "table" and pt[1] then
        local rel = _G[pt[2]] or UIParent
        f:SetPoint(pt[1], rel, pt[3] or "CENTER", pt[4] or 0, pt[5] or 0)
    else
        f:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    end

    f:SetFrameStrata("DIALOG")
    f:SetMovable(true)
    f:SetResizable(true)
    if f.SetResizeBounds then
        f:SetResizeBounds(380, 230, 820, 720)
    elseif f.SetMinResize then
        f:SetMinResize(380, 230)
        if f.SetMaxResize then f:SetMaxResize(820, 720) end
    end
    f:EnableMouse(true)
    f:SetClampedToScreen(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", function(selfFrame)
        selfFrame:StopMovingOrSizing()
        local point, _, relPoint, x, y = selfFrame:GetPoint()
        Hourly.db.settings.lootLogPoint = { point, "UIParent", relPoint, math.floor(x + 0.5), math.floor(y + 0.5) }
    end)
    f:SetScript("OnSizeChanged", function(selfFrame)
        UpdateLootLogLayout(selfFrame)
    end)

    f:SetBackdrop(BAR_BACKDROP)
    f:SetBackdropColor(0.07, 0.07, 0.09, 0.94)
    f:SetBackdropBorderColor(0.75, 0.60, 0.18, 0.9)
    f:Hide()

    if UISpecialFrames then
        table.insert(UISpecialFrames, "HourlyLootLog")
    end

    -- Header icon + title
    local icon = f:CreateTexture(nil, "ARTWORK")
    icon:SetSize(18, 18)
    icon:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -10)
    icon:SetTexture(Hourly.ICON_TEXTURE)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    f.titleText = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    f.titleText:SetPoint("LEFT", icon, "RIGHT", 6, 0)

    local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    closeBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -2, -2)

    -- Sort bar
    f.sortLabel = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    f.sortLabel:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -34)

    f.btnSortValue = CreateSortBtn(f, 56, "value")
    f.btnSortValue:SetPoint("LEFT", f.sortLabel, "RIGHT", 6, 0)

    f.btnSortRecent = CreateSortBtn(f, 58, "recent")
    f.btnSortRecent:SetPoint("LEFT", f.btnSortValue, "RIGHT", 4, 0)

    f.btnSortQty = CreateSortBtn(f, 44, "qty")
    f.btnSortQty:SetPoint("LEFT", f.btnSortRecent, "RIGHT", 4, 0)

    -- Quick History button top-right below Close
    f.historyBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    f.historyBtn:SetSize(88, 19)
    f.historyBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -12, -31)
    f.historyBtn:SetScript("OnClick", function()
        if Hourly.ToggleHistoryFrame then Hourly:ToggleHistoryFrame() end
    end)

    -- Column headers
    local hdrY = -56
    f.colItem = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    f.colItem:SetPoint("TOPLEFT", f, "TOPLEFT", 14, hdrY)

    f.colTotal = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    f.colTotal:SetPoint("TOPRIGHT", f, "TOPRIGHT", -34, hdrY)

    f.colSrc = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    f.colSrc:SetPoint("TOPRIGHT", f, "TOPRIGHT", -124, hdrY)

    f.colQty = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    f.colQty:SetPoint("TOPRIGHT", f, "TOPRIGHT", -176, hdrY)

    local divider = f:CreateTexture(nil, "ARTWORK")
    divider:SetHeight(1)
    divider:SetPoint("TOPLEFT", f, "TOPLEFT", 10, hdrY - 14)
    divider:SetPoint("TOPRIGHT", f, "TOPRIGHT", -10, hdrY - 14)
    divider:SetColorTexture(0.6, 0.5, 0.2, 0.45)

    -- ScrollFrame
    local scrollFrame = CreateFrame("ScrollFrame", "HourlyLootScroll", f, "UIPanelScrollFrameTemplate")
    scrollFrame:SetPoint("TOPLEFT", f, "TOPLEFT", 10, hdrY - 18)
    scrollFrame:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -30, 40)

    local content = CreateFrame("Frame", nil, scrollFrame)
    content:SetSize(math.max(300, (s.lootLogWidth or 460) - 44), 1)
    scrollFrame:SetScrollChild(content)
    f.content = content

    f.emptyText = f:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    f.emptyText:SetPoint("CENTER", scrollFrame, "CENTER", 0, 0)

    -- Footer summary + Save + Reset buttons
    f.footerText = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.footerText:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 14, 14)

    f.resetBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    f.resetBtn:SetSize(74, 22)
    f.resetBtn:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -24, 9)
    f.resetBtn:SetScript("OnClick", function()
        Hourly:ResetSession(false)
    end)

    f.saveBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    f.saveBtn:SetSize(76, 22)
    f.saveBtn:SetPoint("RIGHT", f.resetBtn, "LEFT", -6, 0)
    f.saveBtn:SetScript("OnClick", function()
        Hourly:SaveCurrentRun(nil, false)
    end)

    -- Bottom-right diagonal 3-line resize grip
    local resizeBtn = CreateFrame("Button", nil, f)
    resizeBtn:SetSize(16, 16)
    resizeBtn:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -3, 3)
    resizeBtn:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    resizeBtn:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    resizeBtn:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    resizeBtn:SetScript("OnMouseDown", function(_, button)
        if button == "LeftButton" then
            f:StartSizing("BOTTOMRIGHT")
        end
    end)
    resizeBtn:SetScript("OnMouseUp", function()
        f:StopMovingOrSizing()
        Hourly.db.settings.lootLogWidth = math.floor(f:GetWidth() + 0.5)
        Hourly.db.settings.lootLogHeight = math.floor(f:GetHeight() + 0.5)
        UpdateLootLogLayout(f)
    end)
    f.resizeBtn = resizeBtn

    lootLogFrame = f
    Hourly.lootLogFrame = f
    return f
end

function Hourly:RefreshLootLog()
    if not lootLogFrame or not lootLogFrame:IsShown() then return end

    lootLogFrame.titleText:SetText("|cffffd100" .. self:L("LOOT_LOG_TITLE") .. "|r")
    lootLogFrame.sortLabel:SetText(self:L("SORT_BY"))
    lootLogFrame.btnSortValue.label:SetText(self:L("SORT_VALUE"))
    lootLogFrame.btnSortRecent.label:SetText(self:L("SORT_RECENT"))
    lootLogFrame.btnSortQty.label:SetText(self:L("SORT_QTY"))
    lootLogFrame.historyBtn:SetText(self:L("BTN_HISTORY"))

    local activeSort = self.db.settings.lootLogSort or "value"
    StyleSortBtn(lootLogFrame.btnSortValue, activeSort == "value")
    StyleSortBtn(lootLogFrame.btnSortRecent, activeSort == "recent")
    StyleSortBtn(lootLogFrame.btnSortQty, activeSort == "qty")

    lootLogFrame.colItem:SetText(self:L("COL_ITEM"))
    lootLogFrame.colQty:SetText(self:L("COL_QTY"))
    lootLogFrame.colSrc:SetText(self:L("COL_SOURCE"))
    lootLogFrame.colTotal:SetText(self:L("COL_TOTAL"))
    lootLogFrame.emptyText:SetText(self:L("NO_LOOT_YET"))
    lootLogFrame.resetBtn:SetText("Reset")
    lootLogFrame.saveBtn:SetText(self:L("BTN_SAVE_RUN"))

    local m = self:GetMetrics()
    local footer = "|cff55ff55AH:|r " .. self:FormatMoney(m.ahLootGold, true) ..
        " |cff666666|| |r|cffccccccV:|r " .. self:FormatMoney(m.vendorLootGold, true) ..
        " |cff666666|| |r|cffffd100Coins:|r " .. self:FormatMoney(m.rawGold, true)
    if self:IsRogue() or m.pickPocketAllTotal > 0 then
        footer = footer .. " |cff666666|| |r|cfffff468PP:|r " .. self:FormatMoney(m.pickPocketAllTotal, true)
    end
    lootLogFrame.footerText:SetText(footer)

    local log = self:GetSortedLootLog(activeSort)
    if #log == 0 then
        lootLogFrame.emptyText:Show()
    else
        lootLogFrame.emptyText:Hide()
    end

    local rowHeight = 20
    local content = lootLogFrame.content
    local rowWidth = math.max(296, (content:GetWidth() or 416) - 4)
    for i, entry in ipairs(log) do
        local row = lootLogRows[i]
        if not row then
            row = CreateFrame("Frame", nil, content)
            row:SetSize(rowWidth, rowHeight)
            row:EnableMouse(true)

            row.bg = row:CreateTexture(nil, "BACKGROUND")
            row.bg:SetAllPoints()

            row.icon = row:CreateTexture(nil, "ARTWORK")
            row.icon:SetSize(16, 16)
            row.icon:SetPoint("LEFT", row, "LEFT", 2, 0)
            row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

            row.total = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            row.total:SetPoint("RIGHT", row, "RIGHT", -4, 0)
            row.total:SetWidth(86)
            row.total:SetJustifyH("RIGHT")

            row.src = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            row.src:SetPoint("RIGHT", row, "RIGHT", -94, 0)
            row.src:SetWidth(48)
            row.src:SetJustifyH("RIGHT")

            row.qty = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            row.qty:SetPoint("RIGHT", row, "RIGHT", -146, 0)
            row.qty:SetWidth(36)
            row.qty:SetJustifyH("RIGHT")

            row.name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            row.name:SetPoint("LEFT", row.icon, "RIGHT", 5, 0)
            row.name:SetPoint("RIGHT", row.qty, "LEFT", -6, 0)
            row.name:SetJustifyH("LEFT")
            row.name:SetWordWrap(false)

            row:SetScript("OnEnter", function(selfRow)
                if selfRow.itemLink and GameTooltip then
                    GameTooltip:SetOwner(selfRow, "ANCHOR_RIGHT")
                    pcall(GameTooltip.SetHyperlink, GameTooltip, selfRow.itemLink)
                    GameTooltip:Show()
                end
            end)
            row:SetScript("OnLeave", function()
                if GameTooltip then GameTooltip:Hide() end
            end)

            lootLogRows[i] = row
        end

        row:SetWidth(rowWidth)
        row:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -((i - 1) * rowHeight))
        if i % 2 == 0 then
            row.bg:SetColorTexture(1, 1, 1, 0.04)
        else
            row.bg:SetColorTexture(0, 0, 0, 0)
        end

        row.itemLink = entry.link
        row.icon:SetTexture(entry.icon or self.ICON_TEXTURE)
        local ppPrefix = entry.fromPickPocket and "|cfffff468[PP]|r " or ""
        row.name:SetText(ppPrefix .. (entry.link or entry.name))
        row.qty:SetText("x" .. tostring(entry.count))

        local srcColor = (entry.source == "AH" or entry.source == "EXTERNAL") and "|cff55ff55" or "|cffaaaaaa"
        local srcTag = entry.source == "AH" and self:L("SRC_AH")
            or (entry.source == "EXTERNAL" and self:L("SRC_EXTERNAL") or self:L("SRC_VENDOR"))
        row.src:SetText(srcColor .. srcTag .. "|r")
        row.total:SetText(self:FormatMoney(entry.totalValue, true))
        row:Show()
    end

    for i = #log + 1, #lootLogRows do
        lootLogRows[i]:Hide()
    end

    content:SetHeight(math.max(1, #log * rowHeight))
end

function Hourly:ToggleLootLog()
    local f = CreateLootLogFrame()
    if f:IsShown() then
        f:Hide()
    else
        f:Show()
        self:RefreshLootLog()
    end
end

-- ============================================================================
-- Initialize 1-Line Bar
-- ============================================================================

function Hourly:InitDisplay()
    if barFrame then return end

    local f = CreateFrame("Frame", "HourlyBar", UIParent, "BackdropTemplate")
    f:SetSize(160, 24)
    f:SetFrameStrata("MEDIUM")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:SetBackdrop(BAR_BACKDROP)

    local pt = self.db.settings.point
    if type(pt) == "table" and pt[1] then
        local rel = _G[pt[2]] or UIParent
        f:SetPoint(pt[1], rel, pt[3] or "CENTER", pt[4] or 0, pt[5] or 180)
    else
        f:SetPoint("CENTER", UIParent, "CENTER", 0, 180)
    end

    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(selfFrame)
        if not Hourly.db.settings.locked then
            selfFrame:StartMoving()
        end
    end)
    f:SetScript("OnDragStop", function(selfFrame)
        selfFrame:StopMovingOrSizing()
        local point, _, relPoint, x, y = selfFrame:GetPoint()
        Hourly.db.settings.point = { point, "UIParent", relPoint, math.floor(x + 0.5), math.floor(y + 0.5) }
    end)

    f:SetScript("OnMouseUp", function(_, button)
        if button == "RightButton" then
            if IsShiftKeyDown and IsShiftKeyDown() then
                Hourly:ResetSession(false)
            elseif Hourly.ToggleSettingsFrame then
                Hourly:ToggleSettingsFrame()
            end
        end
    end)

    f:SetScript("OnEnter", function(selfFrame)
        if GameTooltip then
            GameTooltip:SetOwner(selfFrame, "ANCHOR_BOTTOM")
            Hourly:PopulateSessionTooltip(GameTooltip, false)
            GameTooltip:Show()
        end
    end)
    f:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)

    -- Little Gold Coin Logo on the left edge of the 1-line bar
    local coin = CreateFrame("Button", nil, f)
    coin:SetSize(16, 16)
    coin:SetPoint("LEFT", f, "LEFT", 5, 0)
    coin:RegisterForClicks("LeftButtonUp", "RightButtonUp")

    local coinTex = coin:CreateTexture(nil, "ARTWORK")
    coinTex:SetAllPoints()
    coinTex:SetTexture(self.ICON_TEXTURE)
    coinTex:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    local coinHL = coin:CreateTexture(nil, "HIGHLIGHT")
    coinHL:SetAllPoints()
    coinHL:SetTexture("Interface\\Buttons\\ButtonHilight-Square")
    coinHL:SetBlendMode("ADD")
    coinHL:SetAlpha(0.35)

    coin:SetScript("OnClick", function(_, button)
        if button == "RightButton" then
            if Hourly.ToggleSettingsFrame then Hourly:ToggleSettingsFrame() end
        else
            Hourly:ToggleLootLog()
        end
    end)
    coin:SetScript("OnEnter", function()
        if GameTooltip then
            GameTooltip:SetOwner(f, "ANCHOR_BOTTOM")
            Hourly:PopulateSessionTooltip(GameTooltip, false)
            GameTooltip:Show()
        end
    end)
    coin:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)

    -- Pause / Play toggle button right at the start of the 1-liner
    local ppBtn = CreatePlayPauseButton(f)
    ppBtn:SetPoint("LEFT", coin, "RIGHT", 4, 0)

    -- 1-Line Metric Text
    local txt = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    txt:SetPoint("LEFT", ppBtn, "RIGHT", 5, 0)
    txt:SetJustifyH("LEFT")
    txt:SetWordWrap(false)

    -- Live 1-second refresh ticker + AFK/idle auto-pause checker
    local accum = 0
    f:SetScript("OnUpdate", function(_, elapsed)
        accum = accum + elapsed
        if accum >= 1.0 then
            accum = 0
            Hourly:CheckIdlePause()
            Hourly:UpdateDisplay()
        end
    end)

    barFrame = f
    coinBtn = coin
    playPauseBtn = ppBtn
    textLabel = txt
    self.barFrame = f
    self.playPauseBtn = ppBtn

    self:ApplyBarSettings()
end
