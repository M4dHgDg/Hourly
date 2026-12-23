local addonName, Hourly = ...

local barFrame = nil
local coinBtn = nil
local playPauseBtn = nil
local textLabel = nil
local lootLogFrame = nil
local lootLogRows = {}
local lootContextMenu = nil
local exportFrame = nil
local toastFrame = nil
local pendingSoundTier = 0
local pendingSoundID = nil
local pendingSoundScheduled = false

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

    -- Gold/hour section (unified G/h + detailed AH/Vendor/Raw/Expenses breakdown)
    tooltip:AddDoubleLine("|cffffd100" .. self:L("LABEL_GPH") .. ":|r", self:FormatMoney(m.gph, false))
    local totalLabel = s.deductExpenses and self:L("NET_GOLD") or self:L("TOTAL_GOLD")
    tooltip:AddDoubleLine("|cffcccccc" .. totalLabel .. ":|r", self:FormatMoney(m.totalGold, false))
    if (m.ahLootGold or 0) > 0 and m.vendorFloor ~= nil then
        tooltip:AddDoubleLine("  |cff999999" .. self:L("VENDOR_FLOOR") .. ":|r", "|cffcccccc" .. self:FormatMoney(m.vendorFloor, false) .. "|r")
    end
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
    if s.deductExpenses or (m.expenses or 0) > 0 then
        local expColor = s.deductExpenses and "|cffff5555" or "|cffaaaaaa"
        tooltip:AddDoubleLine(
            "  " .. expColor .. self:L("LABEL_EXPENSES") .. ":|r",
            "|cffff6666-" .. self:FormatMoney(m.expenses or 0, false) .. "|r"
        )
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

    -- All-Time Service & Trade Tips breakdown
    if (m.tipsAllTotal or 0) > 0 or s.showTipsOnBar then
        tooltip:AddLine(" ")
        tooltip:AddDoubleLine(
            "|cff66ffcc" .. self:L("LABEL_TIPS_ALLTIME") .. " (" .. tostring(m.tipsAllCount or 0) .. "):|r",
            self:FormatMoney(m.tipsAllTotal or 0, false)
        )
        if (m.tipsServiceCount or 0) > 0 then
            tooltip:AddDoubleLine(
                "  |cffaaaaaa" .. self:L("LABEL_TIPS_SERVICE") .. " (" .. tostring(m.tipsServiceCount) .. "):|r",
                self:FormatMoney(m.tipsServiceTotal or 0, false)
            )
        end
        if (m.tipsDirectCount or 0) > 0 then
            tooltip:AddDoubleLine(
                "  |cffaaaaaa" .. self:L("LABEL_TIPS_DIRECT") .. " (" .. tostring(m.tipsDirectCount) .. "):|r",
                self:FormatMoney(m.tipsDirectTotal or 0, false)
            )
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

    -- Kills & Kills to Level section
    if s.showKillsInTooltip and (m.kills or 0) > 0 then
        tooltip:AddLine(" ")
        tooltip:AddDoubleLine(
            "|cffff9966" .. self:L("LABEL_KPH") .. ":|r",
            "|cffffffff" .. self:FormatCompactNumber(m.kph) .. " (" .. tostring(m.kills) .. " " .. self:L("TOTAL_KILLS") .. ")|r"
        )
        if m.killsToLevel and not m.isMaxLevel then
            tooltip:AddDoubleLine(
                "  |cff999999" .. self:L("LABEL_KILLS_TO_LVL") .. ":|r",
                "|cffffcc99~" .. tostring(m.killsToLevel) .. "|r"
            )
        end
    end

    -- Instance Lockout & Current Run section
    if s.trackInstances and ((m.lockoutCount or 0) > 0 or m.currentInstanceName) then
        tooltip:AddLine(" ")
        local lockColor = (m.lockoutCount >= 5) and "|cffff5555" or "|cffffaa33"
        local lockRight = lockColor .. tostring(m.lockoutCount) .. "/5|r"
        if m.lockoutNextSec and m.lockoutCount > 0 then
            lockRight = lockRight .. " |cff888888(next in " .. self:FormatTTL(m.lockoutNextSec) .. ")|r"
        end
        tooltip:AddDoubleLine("|cffffaa33" .. self:L("LABEL_LOCKOUTS") .. ":|r", lockRight)
        if m.currentInstanceName then
            tooltip:AddDoubleLine(
                "  |cff999999" .. self:L("LABEL_CURRENT_INST") .. ":|r",
                "|cffffffff" .. m.currentInstanceName .. " (" .. self:FormatElapsed(m.currentInstanceElapsed) .. ")|r"
            )
        end
    end

    -- Farm Goal section
    if m.goalType and m.goalType ~= "none" then
        tooltip:AddLine(" ")
        local curStr, tgtStr
        if m.goalType == "gold" then
            curStr = self:FormatMoney(m.goalCurrent, true)
            tgtStr = self:FormatMoney(m.goalTarget, true)
        else
            curStr = self:FormatCompactNumber(m.goalCurrent)
            tgtStr = self:FormatCompactNumber(m.goalTarget) .. " Honor"
        end
        local pctColor = (m.goalPct >= 100) and "|cff55ff55" or "|cffffd100"
        local etaPart = ""
        if m.goalPct < 100 and m.goalEtaSec then
            etaPart = " |cff888888(~" .. self:FormatTTL(m.goalEtaSec) .. ")|r"
        end
        tooltip:AddDoubleLine(
            "|cff55ff99" .. self:L("LABEL_GOAL") .. ":|r",
            string.format("%s / %s %s(%.0f%%)|r%s", curStr, tgtStr, pctColor, m.goalPct or 0, etaPart)
        )
    end

    -- Pinned Target Item section
    local pin = self:GetPinnedItemMetrics()
    if pin then
        tooltip:AddLine(" ")
        local rateStr = (pin.perHour < 10 and pin.perHour > 0) and string.format("%.1f", pin.perHour) or tostring(math.floor(pin.perHour + 0.5))
        tooltip:AddDoubleLine(
            "|T" .. tostring(pin.icon) .. ":13:13:0:0|t |cff55ff99" .. self:L("LABEL_PINNED_ITEM") .. ":|r " .. (pin.link or pin.name),
            "|cffffffff" .. tostring(pin.count) .. "|r |cff55ff99(" .. rateStr .. "/h)|r"
        )
        if pin.totalValue > 0 then
            tooltip:AddDoubleLine(
                "  |cff999999Est. Value:|r",
                self:FormatMoney(pin.totalValue, true) .. " |cff888888(" .. self:FormatMoney(pin.valuePerHour, true) .. "/h)|r"
            )
        end
        if pin.dropRatePct then
            tooltip:AddDoubleLine(
                "  |cff999999Drop Rate (Session):|r",
                string.format("|cffffd100%.1f%%|r |cff888888(%d/%d kills)|r", pin.dropRatePct, pin.count, pin.kills)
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

    -- Top looted items (always top 5 by Value, regardless of Loot Log's Qty/Recent sort)
    local log = self:GetSortedLootLog("value", "all")
    if #log > 0 then
        tooltip:AddLine(" ")
        tooltip:AddLine("|cffffd100" .. self:L("RECENT_LOOT") .. ":|r")
        local shown = math.min(#log, 5)
        for i = 1, shown do
            local entry = log[i]
            local qtyStr = entry.count > 1 and (" x" .. entry.count) or ""
            local srcColor, srcTag
            if entry.source == "EXCLUDED" then
                srcColor = "|cffff6655"
                srcTag = self:L("SRC_EXCLUDED")
            elseif entry.source == "AH" then
                srcColor = "|cff55ff55"
                srcTag = self:L("SRC_AH")
            elseif entry.source == "EXTERNAL" then
                srcColor = "|cff55ff55"
                srcTag = self:L("SRC_EXTERNAL")
            else
                srcColor = "|cffaaaaaa"
                srcTag = self:L("SRC_VENDOR")
            end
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
        local gVal = (m.displayGph ~= nil) and m.displayGph or m.gph
        local tilde = m.isSteadyGph and "|cffaaaaaa~|r" or ""
        table.insert(parts, tilde .. self:FormatMoney(gVal, true) .. "|cffcccccc" .. perHour .. "|r")
    end

    if s.showPickPocketTotal then
        table.insert(parts, "|cfffff468" .. self:L("SHORT_PP") .. ":|r " .. self:FormatMoney(m.pickPocketAllTotal, true))
    end

    if s.showTipsOnBar then
        table.insert(parts, "|cff66ffcc" .. self:L("SHORT_TIPS") .. ":|r " .. self:FormatMoney(m.tipsAllTotal or 0, true))
    end

    local ttlSuffix = ""
    local xpParenParts = {}
    if s.showXPTTL then
        table.insert(xpParenParts, m.isMaxLevel and self:L("MAX_LEVEL") or self:FormatTTL(m.ttlSeconds))
    end
    if s.showKillsToLevel and not m.isMaxLevel and m.killsToLevel then
        table.insert(xpParenParts, "~" .. tostring(m.killsToLevel) .. " kills")
    end
    if #xpParenParts > 0 then
        ttlSuffix = " |cffd1b3ff(" .. table.concat(xpParenParts, ", ") .. ")|r"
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

    if s.showInstanceLockout then
        local lockCol = (m.lockoutCount >= 5) and "|cffff5555" or "|cffffaa33"
        table.insert(parts, lockCol .. self:L("SHORT_INST") .. ": " .. tostring(m.lockoutCount) .. "/5|r")
    end

    if s.showGoalOnBar and m.goalType and m.goalType ~= "none" then
        local gCol = (m.goalPct >= 100) and "|cff55ff55" or "|cffffd100"
        local gStr = string.format("%s%s: %.0f%%|r", gCol, self:L("SHORT_GOAL"), m.goalPct or 0)
        if m.goalPct < 100 and m.goalEtaSec then
            gStr = gStr .. " |cffcccccc(~" .. self:FormatTTL(m.goalEtaSec) .. ")|r"
        end
        table.insert(parts, gStr)
    end

    if s.showPinnedItemOnBar then
        local pin = self:GetPinnedItemMetrics()
        if pin then
            local rateStr = (pin.perHour < 10 and pin.perHour > 0)
                and string.format("%.1f", pin.perHour)
                or tostring(math.floor(pin.perHour + 0.5))
            table.insert(parts, string.format(
                "|T%s:13:13:0:0|t |cffffffff%d|r |cff55ff99(%s%s)|r",
                tostring(pin.icon), pin.count, rateStr, perHour
            ))
        end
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
    local theme = s.theme or "classic"
    local alpha = s.bgAlpha or 0.78

    barFrame:SetScale(s.scale or 1.0)

    if theme == "transparent" then
        barFrame:SetBackdropColor(0, 0, 0, 0)
        barFrame:SetBackdropBorderColor(0, 0, 0, 0)
        if textLabel and textLabel.SetShadowColor then
            textLabel:SetShadowColor(0, 0, 0, 1)
            textLabel:SetShadowOffset(1, -1)
        end
    elseif theme == "dark" then
        barFrame:SetBackdropColor(0.05, 0.05, 0.07, alpha)
        barFrame:SetBackdropBorderColor(0.28, 0.28, 0.34, math.min(1, alpha + 0.12))
        if textLabel and textLabel.SetShadowColor then
            textLabel:SetShadowColor(0, 0, 0, 0.9)
            textLabel:SetShadowOffset(1, -1)
        end
    else -- "classic"
        barFrame:SetBackdropColor(0.06, 0.06, 0.08, alpha)
        barFrame:SetBackdropBorderColor(0.75, 0.60, 0.18, math.min(1, alpha + 0.15))
        if textLabel and textLabel.SetShadowColor then
            textLabel:SetShadowColor(0, 0, 0, 0.85)
            textLabel:SetShadowOffset(1, -1)
        end
    end

    if s.showBar then
        barFrame:Show()
    else
        barFrame:Hide()
    end

    self:UpdateDisplay()
end

-- ============================================================================
-- Floating Toast Banner (Big Drop Alert & Goal Reached Celebration)
-- ============================================================================

local function GetOrCreateToastFrame()
    if toastFrame then return toastFrame end

    local f = CreateFrame("Frame", "HourlyToastFrame", UIParent, "BackdropTemplate")
    f:SetSize(330, 56)
    f:SetPoint("TOP", UIParent, "TOP", 0, -135)
    f:SetFrameStrata("FULLSCREEN_DIALOG")
    f:SetBackdrop(BAR_BACKDROP)
    f:SetBackdropColor(0.06, 0.06, 0.09, 0.94)
    f:SetBackdropBorderColor(1.0, 0.82, 0.20, 1.0)
    f:EnableMouse(true)
    f:Hide()

    local icon = f:CreateTexture(nil, "ARTWORK")
    icon:SetSize(36, 36)
    icon:SetPoint("LEFT", f, "LEFT", 10, 0)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    f.icon = icon

    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOPLEFT", icon, "TOPRIGHT", 10, -2)
    title:SetPoint("RIGHT", f, "RIGHT", -10, 0)
    title:SetJustifyH("LEFT")
    f.title = title

    local sub = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    sub:SetPoint("BOTTOMLEFT", icon, "BOTTOMRIGHT", 10, 2)
    sub:SetPoint("RIGHT", f, "RIGHT", -10, 0)
    sub:SetJustifyH("LEFT")
    sub:SetWordWrap(false)
    f.sub = sub

    f._timer = 0
    f._holdSec = 3.6
    f._fadeSec = 0.9
    f._hovered = false

    f:SetScript("OnEnter", function(selfFrame)
        selfFrame._hovered = true
        selfFrame:SetAlpha(1.0)
    end)
    f:SetScript("OnLeave", function(selfFrame)
        selfFrame._hovered = false
    end)
    f:SetScript("OnMouseUp", function(selfFrame)
        selfFrame:Hide()
    end)

    f:SetScript("OnUpdate", function(selfFrame, elapsed)
        if selfFrame._hovered then
            selfFrame:SetAlpha(1.0)
            return
        end
        selfFrame._timer = selfFrame._timer + elapsed
        if selfFrame._timer <= selfFrame._holdSec then
            selfFrame:SetAlpha(1.0)
        elseif selfFrame._timer <= (selfFrame._holdSec + selfFrame._fadeSec) then
            local prog = (selfFrame._timer - selfFrame._holdSec) / selfFrame._fadeSec
            selfFrame:SetAlpha(math.max(0, 1.0 - prog))
        else
            selfFrame:Hide()
            selfFrame:SetAlpha(1.0)
        end
    end)

    toastFrame = f
    Hourly.toastFrame = f
    return f
end

local function PlaySoundSafe(soundID)
    if PlaySound and soundID then
        pcall(PlaySound, soundID, "Master")
    end
end

-- Per-frame AoE sound coalescing: plays only the highest-tier sound once per frame
local function QueueTierSound(tier, soundID)
    if not soundID then return end
    if tier >= pendingSoundTier then
        pendingSoundTier = tier
        pendingSoundID = soundID
    end
    if not pendingSoundScheduled then
        pendingSoundScheduled = true
        local function Flush()
            local sid = pendingSoundID
            pendingSoundTier = 0
            pendingSoundID = nil
            pendingSoundScheduled = false
            PlaySoundSafe(sid)
        end
        if C_Timer and C_Timer.After then
            C_Timer.After(0, Flush)
        else
            Flush()
        end
    end
end

function Hourly:ShowBigDropAlert(itemText, itemIcon, totalValue, source, count, tier)
    tier = tonumber(tier) or 1
    local srcTag = (source == "AH") and self:L("SRC_AH")
        or ((source == "EXTERNAL") and self:L("SRC_EXTERNAL") or self:L("SRC_VENDOR"))
    local qtyStr = (count and count > 1) and (" x" .. tostring(count)) or ""
    local displayItem = (itemText or "Item") .. qtyStr
    local valStr = self:FormatMoney(totalValue or 0, true)

    local titleText, titleColor, br, bg, bb, holdSec, soundID
    if tier >= 3 then
        titleText = self:L("BIG_DROP_HUGE")
        titleColor = "|cffff8000"
        br, bg, bb = 1.0, 0.50, 0.0
        holdSec = 6.5
        soundID = (SOUNDKIT and (SOUNDKIT.UI_EPICLOOT_TOAST or SOUNDKIT.RAID_WARNING)) or 31578
    elseif tier == 2 then
        titleText = self:L("BIG_DROP_GREAT")
        titleColor = "|cffa335ee"
        br, bg, bb = 0.64, 0.21, 0.93
        holdSec = 4.8
        soundID = (SOUNDKIT and SOUNDKIT.READY_CHECK) or 8960
    else
        titleText = self:L("BIG_DROP_TITLE")
        titleColor = "|cffffd100"
        br, bg, bb = 1.0, 0.82, 0.20
        holdSec = 3.6
        soundID = (SOUNDKIT and SOUNDKIT.LOOT_WINDOW_COIN_SOUND) or 120
    end

    self:Print(string.format(self:L("MSG_BIG_DROP"), titleText, displayItem, valStr, srcTag))

    if self.db and self.db.settings and self.db.settings.bigDropSound then
        QueueTierSound(tier, soundID)
    end

    local f = GetOrCreateToastFrame()
    f:SetBackdropBorderColor(br, bg, bb, 1.0)
    f.icon:SetTexture(itemIcon or self.ICON_TEXTURE)
    f.title:SetText(titleColor .. titleText .. "|r  " .. valStr .. " |cffaaaaaa[" .. srcTag .. "]|r")
    f.sub:SetText(displayItem)
    f._holdSec = holdSec
    f._timer = 0
    f:SetAlpha(1.0)
    f:Show()
end

-- ============================================================================
-- Copyable TSV Export Dialog (Loot Log & Farm History)
-- ============================================================================

function Hourly:ShowExportDialog(titleText, tsvText)
    if not exportFrame then
        local f = CreateFrame("Frame", "HourlyExportFrame", UIParent, "BackdropTemplate")
        f:SetSize(540, 360)
        f:SetPoint("CENTER", UIParent, "CENTER", 0, 20)
        f:SetFrameStrata("FULLSCREEN_DIALOG")
        f:SetMovable(true)
        f:EnableMouse(true)
        f:SetClampedToScreen(true)
        f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", f.StartMoving)
        f:SetScript("OnDragStop", f.StopMovingOrSizing)
        f:SetBackdrop(BAR_BACKDROP)
        f:SetBackdropColor(0.06, 0.06, 0.08, 0.96)
        f:SetBackdropBorderColor(0.75, 0.60, 0.18, 0.95)
        if UISpecialFrames then table.insert(UISpecialFrames, "HourlyExportFrame") end

        f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        f.title:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -12)

        local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
        closeBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -2, -2)

        local sf = CreateFrame("ScrollFrame", "HourlyExportScroll", f, "UIPanelScrollFrameTemplate")
        sf:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -36)
        sf:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -32, 14)

        local eb = CreateFrame("EditBox", "HourlyExportEditBox", sf)
        eb:SetMultiLine(true)
        eb:SetFontObject("ChatFontSmall")
        eb:SetWidth(490)
        eb:SetAutoFocus(false)
        eb:SetScript("OnEscapePressed", function() f:Hide() end)
        sf:SetScrollChild(eb)
        f.editBox = eb

        exportFrame = f
        Hourly.exportFrame = f
    end

    exportFrame.title:SetText("|cffffd100" .. (titleText or self:L("EXPORT_TITLE")) .. "|r")
    exportFrame.editBox:SetText(tsvText or "")
    exportFrame:Show()
    if exportFrame.editBox.HighlightText then
        pcall(exportFrame.editBox.HighlightText, exportFrame.editBox)
    end
    if exportFrame.editBox.SetFocus then
        pcall(exportFrame.editBox.SetFocus, exportFrame.editBox)
    end
end

-- ============================================================================
-- Taint-Free Right-Click Context Menu for Loot Log Rows
-- ============================================================================

local function ShowLootRowContextMenu(row, entry)
    if not entry then return end
    if not lootContextMenu then
        local m = CreateFrame("Frame", "HourlyLootRowMenu", UIParent, "BackdropTemplate")
        m:SetSize(188, 108)
        m:SetFrameStrata("FULLSCREEN_DIALOG")
        m:SetClampedToScreen(true)
        m:EnableMouse(true)
        m:SetBackdrop(BAR_BACKDROP)
        m:SetBackdropColor(0.08, 0.08, 0.11, 0.97)
        m:SetBackdropBorderColor(0.80, 0.65, 0.22, 0.98)
        if UISpecialFrames then table.insert(UISpecialFrames, "HourlyLootRowMenu") end

        m.buttons = {}
        for idx = 1, 4 do
            local b = CreateFrame("Button", nil, m)
            b:SetSize(176, 22)
            b:SetPoint("TOPLEFT", m, "TOPLEFT", 6, -6 - ((idx - 1) * 24))
            local hl = b:CreateTexture(nil, "HIGHLIGHT")
            hl:SetAllPoints()
            hl:SetColorTexture(1, 0.82, 0.20, 0.22)
            b.lbl = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            b.lbl:SetPoint("LEFT", b, "LEFT", 6, 0)
            b.lbl:SetJustifyH("LEFT")
            m.buttons[idx] = b
        end
        m:Hide()
        lootContextMenu = m
        Hourly.lootContextMenu = m
    end

    local m = lootContextMenu
    local isPinned = Hourly.db and Hourly.db.settings.pinnedItemID == entry.itemID
    local curOverride = Hourly:GetItemOverride(entry.itemID)
    local entryCat = entry.category or (entry.fromPickPocket and "pickpocket" or "loot")

    -- 1) Pin / Unpin
    m.buttons[1].lbl:SetText("|cff55ff99" .. Hourly:L(isPinned and "MENU_UNPIN_ITEM" or "MENU_PIN_ITEM") .. "|r")
    m.buttons[1]:SetScript("OnClick", function()
        m:Hide()
        if isPinned then
            Hourly:ClearPinnedItem(false)
        else
            Hourly:SetPinnedItem(entry.itemID, entry.name, entry.icon, entry.link, false)
        end
    end)

    -- 2) Always Vendor-Only / Clear Override
    if curOverride == "vendor" then
        m.buttons[2].lbl:SetText("|cffffd100" .. Hourly:L("MENU_CLEAR_OVERRIDE") .. "|r")
        m.buttons[2]:SetScript("OnClick", function()
            m:Hide()
            Hourly:SetItemOverride(entry.itemID, nil, entry.link or entry.name)
        end)
    else
        m.buttons[2].lbl:SetText("|cffffaa33" .. Hourly:L("MENU_SET_VENDOR") .. "|r")
        m.buttons[2]:SetScript("OnClick", function()
            m:Hide()
            Hourly:SetItemOverride(entry.itemID, "vendor", entry.link or entry.name)
        end)
    end

    -- 3) Exclude (0g) / Clear Override
    if curOverride == "exclude" then
        m.buttons[3].lbl:SetText("|cffffd100" .. Hourly:L("MENU_CLEAR_OVERRIDE") .. "|r")
        m.buttons[3]:SetScript("OnClick", function()
            m:Hide()
            Hourly:SetItemOverride(entry.itemID, nil, entry.link or entry.name)
        end)
    else
        m.buttons[3].lbl:SetText("|cffff8866" .. Hourly:L("MENU_SET_EXCLUDE") .. "|r")
        m.buttons[3]:SetScript("OnClick", function()
            m:Hide()
            Hourly:SetItemOverride(entry.itemID, "exclude", entry.link or entry.name)
        end)
    end

    -- 4) Remove single row from session
    m.buttons[4].lbl:SetText("|cffff5555" .. Hourly:L("MENU_REMOVE_ENTRY") .. "|r")
    m.buttons[4]:SetScript("OnClick", function()
        m:Hide()
        Hourly:RemoveLootLogEntry(entry.itemID, entryCat)
    end)

    m:ClearAllPoints()
    if GetCursorPosition and UIParent and UIParent.GetEffectiveScale then
        local cx, cy = GetCursorPosition()
        local scale = UIParent:GetEffectiveScale() or 1
        m:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", cx / scale + 6, cy / scale)
    else
        m:SetPoint("TOPLEFT", row, "BOTTOMLEFT", 10, 0)
    end
    m:Show()
end

function Hourly:ShowGoalReachedBanner(targetText)
    if self.db and self.db.settings and self.db.settings.goalSound then
        local sid = (SOUNDKIT and SOUNDKIT.READY_CHECK) or 8960
        PlaySoundSafe(sid)
    end

    local f = GetOrCreateToastFrame()
    f:SetBackdropBorderColor(0.30, 0.95, 0.45, 1.0)
    f.icon:SetTexture(self.ICON_TEXTURE)
    f.title:SetText("|cff55ff55" .. self:L("GOAL_REACHED_TITLE") .. "|r")
    f.sub:SetText("|cffffd100Target achieved:|r " .. tostring(targetText or ""))
    f._timer = 0
    f:SetAlpha(1.0)
    f:Show()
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

local CATEGORY_SPECS = {
    { key = "all",        locale = "CAT_ALL",    width = 34, badge = nil },
    { key = "loot",       locale = "CAT_LOOT",   width = 40, badge = nil },
    { key = "mining",     locale = "CAT_MINING", width = 42, badge = "|cffcccccc[Mine]|r " },
    { key = "herbalism",  locale = "CAT_HERB",   width = 42, badge = "|cff55ff55[Herb]|r " },
    { key = "skinning",   locale = "CAT_SKIN",   width = 40, badge = "|cffffcc88[Skin]|r " },
    { key = "fishing",    locale = "CAT_FISH",   width = 38, badge = "|cff66ccff[Fish]|r " },
    { key = "pickpocket", locale = "CAT_PP",     width = 32, badge = "|cfffff468[PP]|r " },
    { key = "disenchant", locale = "CAT_DE",     width = 32, badge = "|cffb388ff[DE]|r " },
}

local CATEGORY_BADGES = {}
for _, sp in ipairs(CATEGORY_SPECS) do
    if sp.badge then CATEGORY_BADGES[sp.key] = sp.badge end
end

local function CreateCategoryBtn(parent, width, catKey)
    local btn = CreateFrame("Button", nil, parent, "BackdropTemplate")
    btn:SetSize(width, 17)
    btn:SetBackdrop(BAR_BACKDROP)

    local lbl = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    lbl:SetPoint("CENTER", btn, "CENTER", 0, 0)
    btn.label = lbl

    btn:SetScript("OnClick", function()
        Hourly.db.settings.lootLogCategory = catKey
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

    -- Quick History + Export buttons top-right below Close
    f.historyBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    f.historyBtn:SetSize(74, 19)
    f.historyBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -12, -31)
    f.historyBtn:SetScript("OnClick", function()
        if Hourly.ToggleHistoryFrame then Hourly:ToggleHistoryFrame() end
    end)

    f.exportBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    f.exportBtn:SetSize(56, 19)
    f.exportBtn:SetPoint("RIGHT", f.historyBtn, "LEFT", -4, 0)
    f.exportBtn:SetScript("OnClick", function()
        Hourly:ShowExportDialog(Hourly:L("EXPORT_TITLE"), Hourly:BuildSessionTSV())
    end)

    -- Category filter strip (All | Loot | Mine | Herb | Skin | Fish | PP | DE)
    f.catButtons = {}
    local prevCat = nil
    for _, sp in ipairs(CATEGORY_SPECS) do
        local cbtn = CreateCategoryBtn(f, sp.width, sp.key)
        if not prevCat then
            cbtn:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -56)
        else
            cbtn:SetPoint("LEFT", prevCat, "RIGHT", 3, 0)
        end
        f.catButtons[sp.key] = cbtn
        prevCat = cbtn
    end

    -- Column headers
    local hdrY = -78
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

    -- Footer summary + Share + Save + Reset buttons
    f.resetBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    f.resetBtn:SetSize(60, 22)
    f.resetBtn:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -24, 9)
    f.resetBtn:SetScript("OnClick", function()
        Hourly:ResetSession(false)
    end)

    f.saveBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    f.saveBtn:SetSize(72, 22)
    f.saveBtn:SetPoint("RIGHT", f.resetBtn, "LEFT", -4, 0)
    f.saveBtn:SetScript("OnClick", function()
        Hourly:SaveCurrentRun(nil, false)
    end)

    f.shareBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    f.shareBtn:SetSize(54, 22)
    f.shareBtn:SetPoint("RIGHT", f.saveBtn, "LEFT", -4, 0)
    f.shareBtn:SetScript("OnClick", function()
        Hourly:ShareSessionToChat(IsShiftKeyDown and IsShiftKeyDown())
    end)
    f.shareBtn:SetScript("OnEnter", function(selfBtn)
        if GameTooltip then
            GameTooltip:SetOwner(selfBtn, "ANCHOR_TOP")
            GameTooltip:ClearLines()
            GameTooltip:AddLine("|cffffd100Share Session Summary|r")
            GameTooltip:AddLine("|cff00ff00Click:|r Send to Raid / Party / Guild", 1, 1, 1)
            GameTooltip:AddLine("|cff00ff00Shift+Click:|r Insert into chat box", 1, 1, 1)
            GameTooltip:Show()
        end
    end)
    f.shareBtn:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)

    f.footerText = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.footerText:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 12, 14)
    f.footerText:SetPoint("RIGHT", f.shareBtn, "LEFT", -6, 0)
    f.footerText:SetJustifyH("LEFT")
    f.footerText:SetWordWrap(false)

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
    if lootLogFrame.exportBtn then
        lootLogFrame.exportBtn:SetText(self:L("BTN_EXPORT"))
    end

    local activeSort = self.db.settings.lootLogSort or "value"
    StyleSortBtn(lootLogFrame.btnSortValue, activeSort == "value")
    StyleSortBtn(lootLogFrame.btnSortRecent, activeSort == "recent")
    StyleSortBtn(lootLogFrame.btnSortQty, activeSort == "qty")

    local activeCat = self.db.settings.lootLogCategory or "all"
    if lootLogFrame.catButtons then
        for _, sp in ipairs(CATEGORY_SPECS) do
            local btn = lootLogFrame.catButtons[sp.key]
            if btn then
                btn.label:SetText(self:L(sp.locale))
                StyleSortBtn(btn, activeCat == sp.key)
            end
        end
    end

    lootLogFrame.colItem:SetText(self:L("COL_ITEM"))
    lootLogFrame.colQty:SetText(self:L("COL_QTY"))
    lootLogFrame.colSrc:SetText(self:L("COL_SOURCE"))
    lootLogFrame.colTotal:SetText(self:L("COL_TOTAL"))
    lootLogFrame.emptyText:SetText(self:L("NO_LOOT_YET"))
    lootLogFrame.resetBtn:SetText(self:L("BTN_RESET_SESSION"))
    lootLogFrame.saveBtn:SetText(self:L("BTN_SAVE_RUN"))
    if lootLogFrame.shareBtn then
        lootLogFrame.shareBtn:SetText(self:L("BTN_SHARE"))
    end

    local log = self:GetSortedLootLog(activeSort, activeCat)
    local m = self:GetMetrics()
    if activeCat == "all" then
        local footer = "|cff55ff55AH:|r " .. self:FormatMoney(m.ahLootGold, true) ..
            " |cff666666|| |r|cffccccccV:|r " .. self:FormatMoney(m.vendorLootGold, true) ..
            " |cff666666|| |r|cffffd100Coins:|r " .. self:FormatMoney(m.rawGold, true)
        if self:IsRogue() or m.pickPocketAllTotal > 0 then
            footer = footer .. " |cff666666|| |r|cfffff468PP:|r " .. self:FormatMoney(m.pickPocketAllTotal, true)
        end
        lootLogFrame.footerText:SetText(footer)
    else
        local catItems, catVal = 0, 0
        for _, e in ipairs(log) do
            catItems = catItems + (e.count or 0)
            catVal = catVal + (e.totalValue or 0)
        end
        local catName = activeCat
        for _, sp in ipairs(CATEGORY_SPECS) do
            if sp.key == activeCat then catName = self:L(sp.locale) break end
        end
        lootLogFrame.footerText:SetText(string.format(
            "|cffffd100%s:|r %d items |cff666666|| |r%s",
            catName, catItems, self:FormatMoney(catVal, true)
        ))
    end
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
                    GameTooltip:AddLine(" ")
                    GameTooltip:AddLine("|cff55ff99" .. Hourly:L("LOOT_HINT_PIN") .. "|r")
                    GameTooltip:Show()
                end
            end)
            row:SetScript("OnLeave", function()
                if GameTooltip then GameTooltip:Hide() end
            end)
            row:SetScript("OnMouseUp", function(selfRow, button)
                if button == "RightButton" and selfRow.entryData then
                    ShowLootRowContextMenu(selfRow, selfRow.entryData)
                elseif lootContextMenu and lootContextMenu:IsShown() then
                    lootContextMenu:Hide()
                end
            end)

            lootLogRows[i] = row
        end

        row:SetWidth(rowWidth)
        row:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -((i - 1) * rowHeight))
        local isPinned = self.db and self.db.settings.pinnedItemID == entry.itemID
        if isPinned then
            row.bg:SetColorTexture(0.15, 0.45, 0.25, 0.22)
        elseif i % 2 == 0 then
            row.bg:SetColorTexture(1, 1, 1, 0.04)
        else
            row.bg:SetColorTexture(0, 0, 0, 0)
        end

        row.entryData = entry
        row.itemLink = entry.link
        row.icon:SetTexture(entry.icon or self.ICON_TEXTURE)
        local pinPrefix = isPinned and "|cff55ff99[PIN]|r " or ""
        local entryCat = entry.category or (entry.fromPickPocket and "pickpocket" or "loot")
        local catPrefix = (activeCat == "all" and CATEGORY_BADGES[entryCat]) or ""
        row.name:SetText(pinPrefix .. catPrefix .. (entry.link or entry.name))
        row.qty:SetText("x" .. tostring(entry.count))

        local srcColor, srcTag
        if entry.source == "EXCLUDED" then
            srcColor = "|cffff6655"
            srcTag = self:L("SRC_EXCLUDED")
        elseif entry.source == "AH" then
            srcColor = "|cff55ff55"
            srcTag = self:L("SRC_AH")
        elseif entry.source == "EXTERNAL" then
            srcColor = "|cff55ff55"
            srcTag = self:L("SRC_EXTERNAL")
        else
            srcColor = "|cffaaaaaa"
            srcTag = self:L("SRC_VENDOR")
        end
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
