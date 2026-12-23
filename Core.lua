local addonName, Hourly = ...

_G.Hourly = Hourly

Hourly.ADDON_NAME = addonName
Hourly.VERSION = "1.2.0"
local SESSION_RESTORE_MAX_OFFLINE = 1800 -- 30 minutes
local SESSION_QUICK_RELOAD_SEC = 15      -- <= 15s = quick /reload (keep running)
local lastPeriodicSnapshotTime = 0
Hourly.ICON_TEXTURE = 133785 -- INV_Misc_Coin_02 (numeric FileDataID for 16001/12.0 compatibility)
Hourly.GOLD_ICON = "|TInterface\\MoneyFrame\\UI-GoldIcon:11:11:0:0|t"
Hourly.SILVER_ICON = "|TInterface\\MoneyFrame\\UI-SilverIcon:11:11:0:0|t"
Hourly.COPPER_ICON = "|TInterface\\MoneyFrame\\UI-CopperIcon:11:11:0:0|t"

Hourly.DEFAULTS = {
    settings = {
        -- Displayed metrics (independently selectable)
        showGoldPerHour = true,
        showXPPerMin = false,
        showXPPerHour = false,
        showXPTTL = true,
        showHonorPerHour = false,
        showRepPerHour = false,
        showPickPocketTotal = false,
        showKillsToLevel = false,
        showKillsInTooltip = true,
        showInstanceLockout = false,
        showGoalOnBar = false,
        showPinnedItemOnBar = true,
        showMobTooltipDropRate = true,
        pinnedItemID = 0,
        pinnedItemName = "",
        pinnedItemIcon = 0,
        pinnedItemLink = "",
        trackGathering = true,
        trackDisenchant = true,
        trackTips = true,
        showTipsOnBar = false,
        tipMaxGold = 50,

        -- Pricing, Tooltip & Alerts
        subtractAHCut = true, -- Subtract 5% AH cut for realistic net G/h
        includeRawGold = true,
        deductExpenses = false,
        staleAHToVendor = true, -- Fall back to Vendor if AH price is older than 7 days
        boeGearVendor = false,  -- Optional: value BoE weapons/armor at Vendor price
        showItemTooltipPrices = true,
        autoScanAH = true,
        notifyAHScan = true,
        bigDropAlert = true,
        bigDropThresholdGold = 5,
        bigDropTier2Gold = 25,
        bigDropTier3Gold = 100,
        bigDropSound = true,

        -- Session, Auto-Pause & Goals
        autoStart = true,
        autoPauseAFK = true,
        idlePauseMinutes = 2,
        autoPauseCity = false,
        autoPauseFlying = false,
        autoSaveOnReset = true,
        restoreSession = true,
        trackInstances = true,
        showMapStats = true,
        goalType = "none", -- "none" | "gold" | "honor"
        goalAmount = 100,
        goalSound = true,

        -- UI & Appearance
        theme = "classic", -- "classic" | "dark" | "transparent"
        steadyEarlyGph = true,
        colorblindMoney = false,
        showBar = true,
        locked = false,
        showMinimap = true,
        minimapAngle = 220,
        minimap = {
            hide = false,
            minimapPos = 220,
        },
        scale = 1.0,
        bgAlpha = 0.78,
        point = { "CENTER", "UIParent", "CENTER", 0, 180 },
        lootLogScale = 1.0,
        lootLogWidth = 460,
        lootLogHeight = 325,
        lootLogPoint = { "CENTER", "UIParent", "CENTER", 0, 0 },
        lootLogSort = "value", -- "value" | "recent" | "qty"
        lootLogCategory = "all", -- "all" | "loot" | "mining" | "herbalism" | "skinning" | "fishing" | "pickpocket" | "disenchant"
        historyWidth = 580,
        historyHeight = 450,
        historyPoint = { "CENTER", "UIParent", "CENTER", 0, 0 },
    },
    prices = {},
    itemOverrides = {},
    ahMeta = {
        lastFullScan = 0,
        lastAnyUpdate = 0,
        itemCount = 0,
    },
    history = {},
    pickPocketByChar = {},
    tipsByChar = {},
    gatheringByChar = {},
    disenchantByChar = {},
    recordsByChar = {},
    mobStats = {},
    activeSessionByChar = {},
    instanceLockouts = {},
    debugLog = {},
}

-- ============================================================================
-- API Compatibility Helpers (WoW Forever 1.60.1 / Interface 16001)
-- ============================================================================

function Hourly.IsSecret(val)
    if issecretvalue and issecretvalue(val) then
        return true
    end
    return false
end

function Hourly.GetItemInfoCompat(item)
    if C_Item and C_Item.GetItemInfo then
        return C_Item.GetItemInfo(item)
    elseif GetItemInfo then
        return GetItemInfo(item)
    end
    return nil
end

function Hourly.GetItemCountCompat(item)
    if C_Item and C_Item.GetItemCount then
        return C_Item.GetItemCount(item, false) or 0
    elseif GetItemCount then
        return GetItemCount(item, false) or 0
    end
    return 0
end

function Hourly.GetMaxPlayerLevelCompat()
    if GetMaxLevelForPlayerExpansion then
        local lvl = GetMaxLevelForPlayerExpansion()
        if lvl and lvl > 0 then return lvl end
    end
    if GetMaxPlayerLevel then
        local lvl = GetMaxPlayerLevel()
        if lvl and lvl > 0 then return lvl end
    end
    if MAX_PLAYER_LEVEL and MAX_PLAYER_LEVEL > 0 then
        return MAX_PLAYER_LEVEL
    end
    return 60
end

-- ============================================================================
-- Safe Recursive Default Merge
-- ============================================================================

local function MergeDefaults(target, defaults)
    if type(target) ~= "table" then
        target = {}
    end
    for k, v in pairs(defaults) do
        if type(v) == "table" then
            if type(target[k]) ~= "table" then
                target[k] = {}
            end
            MergeDefaults(target[k], v)
        elseif target[k] == nil then
            target[k] = v
        end
    end
    return target
end

function Hourly:Print(msg)
    local prefix = "|cffffd100[Hourly]|r "
    if DEFAULT_CHAT_FRAME then
        DEFAULT_CHAT_FRAME:AddMessage(prefix .. tostring(msg))
    end
end

-- ============================================================================
-- Formatting Helpers
-- ============================================================================

function Hourly:FormatMoney(copper, compact)
    copper = math.floor(tonumber(copper) or 0)
    local negative = copper < 0
    if negative then
        copper = -copper
    end

    local gold = math.floor(copper / 10000)
    local silver = math.floor((copper % 10000) / 100)
    local cop = copper % 100

    local sign = negative and "-" or ""
    local useLetters = self.db and self.db.settings and self.db.settings.colorblindMoney
    local gSym = useLetters and "|cffffd100g|r" or self.GOLD_ICON
    local sSym = useLetters and "|cffc7c7cfs|r" or self.SILVER_ICON
    local cSym = useLetters and "|cffeda55fc|r" or self.COPPER_ICON

    if gold >= 100 and compact then
        return string.format("%s|cffffd100%s|r%s", sign, self:FormatCompactNumber(gold), gSym)
    elseif gold > 0 then
        if compact then
            if silver > 0 then
                return string.format("%s|cffffd100%d|r%s |cffc7c7cf%d|r%s", sign, gold, gSym, silver, sSym)
            else
                return string.format("%s|cffffd100%d|r%s", sign, gold, gSym)
            end
        else
            return string.format("%s|cffffd100%d|r%s |cffc7c7cf%02d|r%s |cffeda55f%02d|r%s",
                sign, gold, gSym, silver, sSym, cop, cSym)
        end
    elseif silver > 0 then
        if compact then
            return string.format("%s|cffc7c7cf%d|r%s |cffeda55f%d|r%s", sign, silver, sSym, cop, cSym)
        else
            return string.format("%s|cffc7c7cf%d|r%s |cffeda55f%02d|r%s", sign, silver, sSym, cop, cSym)
        end
    else
        return string.format("%s|cffeda55f%d|r%s", sign, cop, cSym)
    end
end

-- Plain text money formatting (no |T texture escapes — safe for SendChatMessage!)
function Hourly:FormatMoneyPlain(copper)
    copper = math.floor(tonumber(copper) or 0)
    local negative = copper < 0
    if negative then copper = -copper end

    local gold = math.floor(copper / 10000)
    local silver = math.floor((copper % 10000) / 100)
    local cop = copper % 100
    local sign = negative and "-" or ""

    if gold > 0 then
        if silver > 0 then
            return string.format("%s%dg %ds", sign, gold, silver)
        end
        return string.format("%s%dg", sign, gold)
    elseif silver > 0 then
        if cop > 0 then
            return string.format("%s%ds %dc", sign, silver, cop)
        end
        return string.format("%s%ds", sign, silver)
    else
        return string.format("%s%dc", sign, cop)
    end
end

function Hourly:FormatCompactNumber(num)
    num = tonumber(num) or 0
    local absNum = math.abs(num)
    if absNum >= 1000000 then
        return string.format("%.2fM", num / 1000000)
    elseif absNum >= 10000 then
        return string.format("%.1fk", num / 1000)
    elseif absNum >= 1000 then
        return string.format("%.2fk", num / 1000)
    else
        return string.format("%d", math.floor(num + 0.5))
    end
end

function Hourly:FormatTTL(seconds)
    if not seconds or seconds <= 0 or seconds == math.huge then
        return "--"
    end
    local uMin = self:L("UNIT_MIN")
    local uHour = self:L("UNIT_HOUR")
    local uDay = self:L("UNIT_DAY")

    if seconds < 60 then
        return "<1" .. uMin
    elseif seconds < 3600 then
        return string.format("%d%s", math.floor(seconds / 60 + 0.5), uMin)
    elseif seconds < 86400 then
        local h = math.floor(seconds / 3600)
        local m = math.floor((seconds % 3600) / 60)
        if m > 0 then
            return string.format("%d%s %d%s", h, uHour, m, uMin)
        end
        return string.format("%d%s", h, uHour)
    else
        local d = math.floor(seconds / 86400)
        local h = math.floor((seconds % 86400) / 3600)
        if h > 0 then
            return string.format("%d%s %d%s", d, uDay, h, uHour)
        end
        return string.format("%d%s", d, uDay)
    end
end

function Hourly:FormatElapsed(seconds)
    seconds = math.max(0, math.floor(seconds or 0))
    local h = math.floor(seconds / 3600)
    local m = math.floor((seconds % 3600) / 60)
    local s = seconds % 60
    if h > 0 then
        return string.format("%d:%02d:%02d", h, m, s)
    end
    return string.format("%02d:%02d", m, s)
end

function Hourly:FormatRelativeTime(timestamp)
    if not timestamp or timestamp <= 0 then
        return self:L("AH_NEVER_SCANNED")
    end
    local diff = math.max(0, time() - timestamp)
    local uMin = self:L("UNIT_MIN")
    local uHour = self:L("UNIT_HOUR")
    local uDay = self:L("UNIT_DAY")
    if diff < 60 then
        return "<1" .. uMin
    elseif diff < 3600 then
        return string.format("%d%s", math.floor(diff / 60), uMin)
    elseif diff < 86400 then
        return string.format("%d%s %d%s", math.floor(diff / 3600), uHour, math.floor((diff % 3600) / 60), uMin)
    else
        return string.format("%d%s", math.floor(diff / 86400), uDay)
    end
end

Hourly.MAJOR_CITIES = {
    ["Stormwind City"] = true,
    ["Stormwind"] = true,
    ["Ironforge"] = true,
    ["Darnassus"] = true,
}

function Hourly:IsInMajorCity()
    local rz = GetRealZoneText and GetRealZoneText()
    if rz and self.MAJOR_CITIES[rz] then return true end
    local z = GetZoneText and GetZoneText()
    if z and self.MAJOR_CITIES[z] then return true end
    return false
end

function Hourly:IsPlayerFlying()
    if UnitOnTaxi then
        local ok, onTaxi = pcall(UnitOnTaxi, "player")
        if ok and (not self.IsSecret(onTaxi)) and onTaxi then
            return true
        end
    end
    if IsFlying then
        local ok, flying = pcall(IsFlying)
        if ok and (not self.IsSecret(flying)) and flying then
            return true
        end
    end
    return false
end

function Hourly:IsPlayerAFK()
    if UnitIsAFK then
        local ok, afk = pcall(UnitIsAFK, "player")
        if ok and (not self.IsSecret(afk)) and afk then
            return true
        end
    end
    return false
end

function Hourly:IsRogue()
    if UnitClass then
        local _, classFile = UnitClass("player")
        return classFile == "ROGUE"
    end
    return false
end

local cachedCharKey = nil
function Hourly:GetCharKey()
    if cachedCharKey then return cachedCharKey end
    local name = UnitName and UnitName("player")
    local realm = GetRealmName and GetRealmName()
    if name and name ~= "" and name ~= "Unknown" and name ~= UNKNOWNOBJECT and realm and realm ~= "" then
        cachedCharKey = name .. "-" .. realm
        return cachedCharKey
    end
    return (name or "Player") .. "-" .. (realm or "Realm")
end

-- Normalized Zone name: uses Instance Name inside dungeons/raids and avoids cave/building micro-map fragmentation
function Hourly:GetNormalizedZone()
    if IsInInstance then
        local okI, inInst, instType = pcall(IsInInstance)
        if okI and (not self.IsSecret(inInst)) and inInst and (instType == "party" or instType == "raid") then
            if GetInstanceInfo then
                local okN, instName = pcall(GetInstanceInfo)
                if okN and (not self.IsSecret(instName)) and instName and instName ~= "" then
                    return instName
                end
            end
        end
    end
    if C_Map and C_Map.GetBestMapForUnit and C_Map.GetMapInfo then
        local okM, mapID = pcall(C_Map.GetBestMapForUnit, "player")
        if okM and (not self.IsSecret(mapID)) and mapID then
            local okInfo, info = pcall(C_Map.GetMapInfo, mapID)
            local microType = Enum and Enum.UIMapType and Enum.UIMapType.Micro
            local hops = 0
            while okInfo and info and microType and info.mapType == microType and info.parentMapID and info.parentMapID > 0 and hops < 4 do
                hops = hops + 1
                okInfo, info = pcall(C_Map.GetMapInfo, info.parentMapID)
            end
            if okInfo and info and info.name and info.name ~= "" then
                return info.name
            end
        end
    end
    local zone = (GetRealZoneText and GetRealZoneText()) or (GetZoneText and GetZoneText()) or "Unknown"
    if self.IsSecret(zone) or not zone or zone == "" then return "Unknown" end
    return zone
end

function Hourly:GetAllTimePickPocket()
    if not self.db then
        return { coins = 0, loot = 0 }
    end
    self.db.pickPocketByChar = self.db.pickPocketByChar or {}
    local key = self:GetCharKey()
    local rec = self.db.pickPocketByChar[key]
    if not rec then
        rec = { coins = 0, loot = 0 }
        self.db.pickPocketByChar[key] = rec
    end
    return rec
end

function Hourly:ResetAllTimePickPocket()
    if not self.db then return end
    self.db.pickPocketByChar = self.db.pickPocketByChar or {}
    self.db.pickPocketByChar[self:GetCharKey()] = { coins = 0, loot = 0 }
    self:Print(self:L("MSG_PP_RESET"))
    if self.UpdateDisplay then self:UpdateDisplay() end
    if self.RefreshLootLog then self:RefreshLootLog() end
end

-- ============================================================================
-- Session Engine
-- ============================================================================

Hourly.session = {
    started = false,
    paused = false,
    autoPaused = false,
    autoPauseReason = nil,
    skipCityPause = false,
    skipFlyPause = false,
    accumulatedTime = 0,
    lastResumeTime = 0,
    lastActivityTime = 0,
    rawGold = 0,
    ahLootGold = 0,
    vendorLootGold = 0,
    expenses = 0,
    pickPocketCoins = 0,
    pickPocketLoot = 0,
    ahItemsCount = 0,
    vendorItemsCount = 0,
    itemsLooted = 0,
    kills = 0,
    xpKills = 0,
    killXP = 0,
    xpGained = 0,
    honorGained = 0,
    repGained = 0,
    repByFaction = {},
    lootLog = {},
    openables = {},
    goalReachedFired = false,
    currentInstanceName = nil,
    currentInstanceStart = 0,
    instanceRunsCount = 0,
}

function Hourly:GetElapsedSeconds()
    local s = self.session
    if not s.started then
        return 0
    end
    if s.paused then
        return s.accumulatedTime
    end
    local now = GetTime()
    return s.accumulatedTime + math.max(0, now - s.lastResumeTime)
end

function Hourly:MarkActivity()
    local s = self.session
    local now = GetTime()
    s.lastActivityTime = now

    if s.paused and s.autoPaused then
        -- Do not auto-resume on activity if still blocked by City or Flying auto-pause
        local cfg = self.db and self.db.settings
        if cfg then
            if cfg.autoPauseFlying and self:IsPlayerFlying() and not s.skipFlyPause then
                return
            end
            if cfg.autoPauseCity and self:IsInMajorCity() and not s.skipCityPause then
                return
            end
        end
        s.paused = false
        s.autoPaused = false
        s.autoPauseReason = nil
        s.lastResumeTime = now
        self:Print(self:L("MSG_AUTO_RESUMED"))
        if self.UpdateDisplay then self:UpdateDisplay() end
        if self.RefreshSettingsUI then self:RefreshSettingsUI() end
    end
end

function Hourly:AutoPause(reason, rewindSeconds)
    local s = self.session
    local cfg = self.db and self.db.settings
    if not cfg then return end

    if (reason == "AFK" or reason == "IDLE") and not cfg.autoPauseAFK then return end
    if reason == "CITY" and not cfg.autoPauseCity then return end
    if reason == "FLY" and not cfg.autoPauseFlying then return end
    if not s.started or s.paused then return end

    local now = GetTime()
    local total = s.accumulatedTime + math.max(0, now - s.lastResumeTime)
    if rewindSeconds and rewindSeconds > 0 then
        total = math.max(1, total - rewindSeconds)
    end
    s.accumulatedTime = total
    s.paused = true
    s.autoPaused = true
    s.autoPauseReason = reason

    if reason == "CITY" then
        self:Print(self:L("MSG_AUTO_PAUSED_CITY"))
    elseif reason == "FLY" then
        self:Print(self:L("MSG_AUTO_PAUSED_FLY"))
    else
        self:Print(self:L("MSG_AUTO_PAUSED"))
    end
    if self.UpdateDisplay then self:UpdateDisplay() end
    if self.RefreshSettingsUI then self:RefreshSettingsUI() end
end

function Hourly:CheckAutoPause()
    local s = self.session
    local cfg = self.db and self.db.settings
    if not cfg then return end

    local inCity = self:IsInMajorCity()
    local isFlying = self:IsPlayerFlying()
    local isAFK = self:IsPlayerAFK()

    if not inCity then s.skipCityPause = false end
    if not isFlying then s.skipFlyPause = false end

    if not s.started then return end

    -- Periodic crash-safe snapshot every 30s while running
    local nowT = GetTime()
    if (nowT - lastPeriodicSnapshotTime) >= 30 then
        lastPeriodicSnapshotTime = nowT
        self:SaveActiveSessionSnapshot()
    end

    local flyBlocks = cfg.autoPauseFlying and isFlying and not s.skipFlyPause
    local cityBlocks = cfg.autoPauseCity and inCity and not s.skipCityPause
    local afkBlocks = cfg.autoPauseAFK and isAFK

    if not s.paused then
        if flyBlocks then
            self:AutoPause("FLY", 0)
        elseif cityBlocks then
            self:AutoPause("CITY", 0)
        elseif afkBlocks then
            self:AutoPause("AFK", 0)
        elseif cfg.autoPauseAFK then
            if InCombatLockdown and InCombatLockdown() then
                s.lastActivityTime = GetTime()
            else
                local mins = tonumber(cfg.idlePauseMinutes) or 2
                if mins < 1 then mins = 1 end
                local idleSec = GetTime() - (s.lastActivityTime or s.lastResumeTime)
                if idleSec >= mins * 60 then
                    self:AutoPause("IDLE", idleSec)
                end
            end
        end
    elseif s.autoPaused then
        local prevReason = s.autoPauseReason
        if flyBlocks then
            s.autoPauseReason = "FLY"
        elseif cityBlocks then
            s.autoPauseReason = "CITY"
        elseif afkBlocks then
            s.autoPauseReason = "AFK"
        elseif (prevReason == "IDLE" and cfg.autoPauseAFK) or prevReason == "RELOG" then
            -- Stay paused until activity (MarkActivity) or manual Play
            return
        else
            -- All blocking auto-pause conditions cleared -> auto-resume!
            local now = GetTime()
            s.paused = false
            s.autoPaused = false
            s.autoPauseReason = nil
            s.lastResumeTime = now
            s.lastActivityTime = now
            self:Print(self:L("MSG_AUTO_RESUMED"))
            if self.UpdateDisplay then self:UpdateDisplay() end
            if self.RefreshSettingsUI then self:RefreshSettingsUI() end
            return
        end

        if s.autoPauseReason ~= prevReason and self.UpdateDisplay then
            self:UpdateDisplay()
        end
    end
end

-- Backwards-compatible alias
function Hourly:CheckIdlePause()
    self:CheckAutoPause()
end

function Hourly:EnsureSessionStarted()
    local s = self.session
    local now = GetTime()

    if s.paused and s.autoPaused then
        self:MarkActivity()
    elseif s.paused then
        return false
    end

    if not s.started then
        s.started = true
        s.accumulatedTime = 0
        s.lastResumeTime = now
    end
    s.lastActivityTime = now
    return true
end

function Hourly:ResetSession(silent, skipAutoSave)
    local s = self.session

    -- Auto-save qualifying runs (>= 2 min) before wiping on manual reset
    if not silent and not skipAutoSave and self.db and self.db.settings.autoSaveOnReset then
        local elapsed = self:GetElapsedSeconds()
        if elapsed >= 120 then
            self:SaveCurrentRun(nil, false)
        end
    end

    local autoStart = self.db and self.db.settings.autoStart
    local now = GetTime()
    s.started = not autoStart
    s.paused = false
    s.autoPaused = false
    s.autoPauseReason = nil
    s.skipCityPause = false
    s.skipFlyPause = false
    s.accumulatedTime = 0
    s.lastResumeTime = now
    s.lastActivityTime = now
    s.rawGold = 0
    s.ahLootGold = 0
    s.vendorLootGold = 0
    s.expenses = 0
    s.pickPocketCoins = 0
    s.pickPocketLoot = 0
    s.ahItemsCount = 0
    s.vendorItemsCount = 0
    s.itemsLooted = 0
    s.kills = 0
    s.xpKills = 0
    s.killXP = 0
    s.baseXPKills = 0
    s.baseKillXP = 0
    s.xpGained = 0
    s.honorGained = 0
    s.repGained = 0
    s.repByFaction = {}
    s.lootLog = {}
    s.openables = {}
    s.goalReachedFired = false
    s.instanceRunsCount = 0

    self:ClearActiveSessionSnapshot()

    if self.SyncTrackingBaselines then
        self:SyncTrackingBaselines()
    end
    if self.UpdateDisplay then
        self:UpdateDisplay()
    end
    if self.RefreshLootLog then
        self:RefreshLootLog()
    end
    if self.RefreshSettingsUI then
        self:RefreshSettingsUI()
    end
    if not silent then
        self:Print(self:L("MSG_SESSION_RESET"))
    end
end

function Hourly:TogglePause(silent)
    local s = self.session
    local now = GetTime()
    if not s.started then
        s.started = true
        s.accumulatedTime = 0
        s.lastResumeTime = now
        s.lastActivityTime = now
        s.paused = false
        s.autoPaused = false
        s.autoPauseReason = nil
        if self:IsInMajorCity() then s.skipCityPause = true end
        if self:IsPlayerFlying() then s.skipFlyPause = true end
        if not silent then
            self:Print(self:L("MSG_SESSION_RESUMED"))
        end
    elseif s.paused then
        s.paused = false
        s.autoPaused = false
        s.autoPauseReason = nil
        s.lastResumeTime = now
        s.lastActivityTime = now
        if self:IsInMajorCity() then s.skipCityPause = true end
        if self:IsPlayerFlying() then s.skipFlyPause = true end
        if not silent then
            self:Print(self:L("MSG_SESSION_RESUMED"))
        end
    else
        s.accumulatedTime = s.accumulatedTime + math.max(0, now - s.lastResumeTime)
        s.paused = true
        s.autoPaused = false
        s.autoPauseReason = nil
        if not silent then
            self:Print(self:L("MSG_SESSION_PAUSED"))
        end
    end

    if self.UpdateDisplay then
        self:UpdateDisplay()
    end
    if self.RefreshSettingsUI then
        self:RefreshSettingsUI()
    end
end

function Hourly:AddRawGold(copper, fromPickPocket)
    if not copper or copper <= 0 then return end
    -- Always update All-Time Pick Pocket (even if session timer is paused)
    if fromPickPocket then
        local allPP = self:GetAllTimePickPocket()
        allPP.coins = (allPP.coins or 0) + copper
    end

    if self.db and not self.db.settings.includeRawGold then
        if fromPickPocket and self.UpdateDisplay then self:UpdateDisplay() end
        return
    end
    if not self:EnsureSessionStarted() then
        if fromPickPocket and self.UpdateDisplay then self:UpdateDisplay() end
        return
    end

    self.session.rawGold = self.session.rawGold + copper
    if fromPickPocket then
        self.session.pickPocketCoins = self.session.pickPocketCoins + copper
    end
    self:AddRecordGold(copper)
    self:CheckGoalProgress()
    if self.UpdateDisplay then
        self:UpdateDisplay()
    end
    if self.RefreshLootLog then
        self:RefreshLootLog()
    end
end

function Hourly:AddExpense(copper)
    if not copper or copper <= 0 then return end
    if not self.session.started or self.session.paused then return end

    self.session.expenses = (self.session.expenses or 0) + math.floor(copper)
    if self.UpdateDisplay then
        self:UpdateDisplay()
    end
end

function Hourly:AddKill(xpAmount, mobName, baseXP, isSolo)
    if not self:EnsureSessionStarted() then return end
    self.session.kills = (self.session.kills or 0) + 1
    if xpAmount and xpAmount > 0 then
        self.session.xpKills = (self.session.xpKills or 0) + 1
        self.session.killXP = (self.session.killXP or 0) + xpAmount
        local bXP = (baseXP and baseXP > 0) and baseXP or xpAmount
        self.session.baseXPKills = (self.session.baseXPKills or 0) + 1
        self.session.baseKillXP = (self.session.baseKillXP or 0) + bXP
    end
    self:AddRecordKill()
    if isSolo ~= false and mobName and mobName ~= "" then
        self:RecordMobKill(mobName)
    end
    if self.UpdateDisplay then
        self:UpdateDisplay()
    end
end

-- Aggregated Loot Log: merges identical items (same itemID + category) into one row
function Hourly:AddLootedItem(itemID, link, count, unitPrice, source, itemName, itemIcon, itemQuality, fromPickPocket, category)
    count = (count and count > 0) and count or 1
    unitPrice = math.max(0, math.floor(unitPrice or 0))
    local totalValue = unitPrice * count
    if not category or category == "" then
        category = fromPickPocket and "pickpocket" or "loot"
    end
    if fromPickPocket then
        local allPP = self:GetAllTimePickPocket()
        allPP.loot = (allPP.loot or 0) + totalValue
    end

    if not self:EnsureSessionStarted() then
        if fromPickPocket and self.UpdateDisplay then self:UpdateDisplay() end
        return
    end

    local isAHBucket = (source == "AH" or source == "EXTERNAL")

    if isAHBucket then
        self.session.ahLootGold = self.session.ahLootGold + totalValue
        self.session.ahItemsCount = self.session.ahItemsCount + count
    else
        self.session.vendorLootGold = self.session.vendorLootGold + totalValue
        self.session.vendorItemsCount = self.session.vendorItemsCount + count
    end
    if fromPickPocket then
        self.session.pickPocketLoot = self.session.pickPocketLoot + totalValue
    end
    self.session.itemsLooted = self.session.itemsLooted + count

    local nowTs = time()
    local existing = nil
    for _, entry in ipairs(self.session.lootLog) do
        local entryCat = entry.category or (entry.fromPickPocket and "pickpocket" or "loot")
        if entry.itemID == itemID and entryCat == category then
            existing = entry
            break
        end
    end

    local resultEntry
    if existing then
        existing.count = existing.count + count
        existing.totalValue = existing.totalValue + totalValue
        existing.unitPrice = math.floor(existing.totalValue / math.max(1, existing.count))
        existing.timestamp = nowTs
        existing.category = category
        if isAHBucket then
            existing.source = source
        end
        if fromPickPocket then
            existing.fromPickPocket = true
        end
        if link then existing.link = link end
        if itemName then existing.name = itemName end
        if itemIcon then existing.icon = itemIcon end
        resultEntry = existing
    else
        resultEntry = {
            timestamp = nowTs,
            itemID = itemID,
            link = link,
            name = itemName or link or ("Item #" .. tostring(itemID)),
            icon = itemIcon or self.ICON_TEXTURE,
            quality = itemQuality or 1,
            count = count,
            unitPrice = unitPrice,
            source = source or "VENDOR",
            totalValue = totalValue,
            fromPickPocket = fromPickPocket and true or false,
            category = category,
        }
        table.insert(self.session.lootLog, 1, resultEntry)
        if #self.session.lootLog > 250 then
            table.remove(self.session.lootLog)
        end
    end

    -- Update Hall of Fame lifetime gold & Best Drop Ever
    if totalValue > 0 then
        self:AddRecordGold(totalValue)
        self:CheckBestDropRecord(itemID, itemName, link, itemIcon, unitPrice, count)
    end

    -- Trigger 3-Tier Big Drop alert if value meets threshold (Nice / Great / Huge)
    local cfg = self.db and self.db.settings
    if cfg and cfg.bigDropAlert then
        local t1 = math.max(1, tonumber(cfg.bigDropThresholdGold) or 5) * 10000
        local t2 = math.max(t1 / 10000, tonumber(cfg.bigDropTier2Gold) or 25) * 10000
        local t3 = math.max(t2 / 10000, tonumber(cfg.bigDropTier3Gold) or 100) * 10000
        local tier = nil
        if totalValue >= t3 then
            tier = 3
        elseif totalValue >= t2 then
            tier = 2
        elseif totalValue >= t1 then
            tier = 1
        end
        if tier and self.ShowBigDropAlert then
            self:ShowBigDropAlert(link or itemName, itemIcon, totalValue, source, count, tier)
        end
    end

    self:CheckGoalProgress()

    if self.UpdateDisplay then
        self:UpdateDisplay()
    end
    if self.RefreshLootLog then
        self:RefreshLootLog()
    end
    return resultEntry
end

-- Returns a sorted copy of session.lootLog by "value" | "recent" | "qty", optionally filtered by category
function Hourly:GetSortedLootLog(sortMode, categoryFilter)
    local mode = sortMode or (self.db and self.db.settings and self.db.settings.lootLogSort) or "value"
    local catFilter = categoryFilter or "all"
    local list = {}
    for _, entry in ipairs(self.session.lootLog) do
        local entryCat = entry.category or (entry.fromPickPocket and "pickpocket" or "loot")
        if catFilter == "all" or entryCat == catFilter then
            table.insert(list, entry)
        end
    end

    if mode == "recent" then
        table.sort(list, function(a, b)
            if a.timestamp ~= b.timestamp then
                return (a.timestamp or 0) > (b.timestamp or 0)
            end
            return (a.totalValue or 0) > (b.totalValue or 0)
        end)
    elseif mode == "qty" then
        table.sort(list, function(a, b)
            if a.count ~= b.count then
                return (a.count or 0) > (b.count or 0)
            end
            return (a.totalValue or 0) > (b.totalValue or 0)
        end)
    else -- "value"
        table.sort(list, function(a, b)
            if a.totalValue ~= b.totalValue then
                return (a.totalValue or 0) > (b.totalValue or 0)
            end
            return (a.timestamp or 0) > (b.timestamp or 0)
        end)
    end

    return list
end

-- Deducts previously recorded container value when a looted clam/strongbox/bag/junkbox is opened
function Hourly:DeductOpenedContainer(itemID, count)
    if not itemID or not count or count <= 0 then return 0, false end
    local stack = self.session.openables and self.session.openables[itemID]
    if not stack or #stack == 0 then return 0, false end

    local deducted = 0
    local hadPickPocket = false
    for _ = 1, count do
        local rec = table.remove(stack)
        if not rec then break end
        deducted = deducted + 1

        local isAHBucket = (rec.source == "AH" or rec.source == "EXTERNAL")
        if isAHBucket then
            self.session.ahLootGold = math.max(0, self.session.ahLootGold - rec.unitPrice)
            self.session.ahItemsCount = math.max(0, self.session.ahItemsCount - 1)
        else
            self.session.vendorLootGold = math.max(0, self.session.vendorLootGold - rec.unitPrice)
            self.session.vendorItemsCount = math.max(0, self.session.vendorItemsCount - 1)
        end
        if rec.fromPickPocket then
            hadPickPocket = true
            self.session.pickPocketLoot = math.max(0, self.session.pickPocketLoot - rec.unitPrice)
            local allPP = self:GetAllTimePickPocket()
            allPP.loot = math.max(0, (allPP.loot or 0) - rec.unitPrice)
        end
        self.session.itemsLooted = math.max(0, self.session.itemsLooted - 1)

        for idx, logEntry in ipairs(self.session.lootLog) do
            if logEntry.itemID == itemID then
                if logEntry.count > 1 then
                    logEntry.count = logEntry.count - 1
                    logEntry.totalValue = math.max(0, logEntry.totalValue - rec.unitPrice)
                    logEntry.unitPrice = math.floor(logEntry.totalValue / math.max(1, logEntry.count))
                else
                    table.remove(self.session.lootLog, idx)
                end
                break
            end
        end
    end

    if #stack == 0 then
        self.session.openables[itemID] = nil
    end

    if deducted > 0 then
        if self.UpdateDisplay then self:UpdateDisplay() end
        if self.RefreshLootLog then self:RefreshLootLog() end
    end
    return deducted, hadPickPocket
end

-- Deducts value from current session GPH and Loot Log when a looted item is destroyed/deleted
function Hourly:DeductDeletedItem(itemID, count)
    if not itemID or not count or count <= 0 then return 0 end

    local logIdx, logEntry
    for idx, entry in ipairs(self.session.lootLog) do
        if entry.itemID == itemID then
            logIdx = idx
            logEntry = entry
            break
        end
    end
    if not logEntry or (logEntry.count or 0) <= 0 then
        return 0
    end

    local toRemove = math.min(math.floor(count), logEntry.count)
    if toRemove <= 0 then return 0 end

    local valueToRemove
    if toRemove >= logEntry.count then
        valueToRemove = logEntry.totalValue or 0
    else
        valueToRemove = math.floor((logEntry.unitPrice or 0) * toRemove)
    end

    local isAHBucket = (logEntry.source == "AH" or logEntry.source == "EXTERNAL")
    if isAHBucket then
        self.session.ahLootGold = math.max(0, self.session.ahLootGold - valueToRemove)
        self.session.ahItemsCount = math.max(0, self.session.ahItemsCount - toRemove)
    else
        self.session.vendorLootGold = math.max(0, self.session.vendorLootGold - valueToRemove)
        self.session.vendorItemsCount = math.max(0, self.session.vendorItemsCount - toRemove)
    end
    self.session.itemsLooted = math.max(0, self.session.itemsLooted - toRemove)

    if toRemove >= logEntry.count then
        table.remove(self.session.lootLog, logIdx)
    else
        logEntry.count = logEntry.count - toRemove
        logEntry.totalValue = math.max(0, (logEntry.totalValue or 0) - valueToRemove)
        logEntry.unitPrice = math.floor(logEntry.totalValue / math.max(1, logEntry.count))
    end

    -- Keep openables stack in sync if a Clam/Lockbox/Junkbox was deleted without opening
    local openStack = self.session.openables and self.session.openables[itemID]
    if openStack then
        for _ = 1, toRemove do
            table.remove(openStack)
        end
        if #openStack == 0 then
            self.session.openables[itemID] = nil
        end
    end

    if self.UpdateDisplay then self:UpdateDisplay() end
    if self.RefreshLootLog then self:RefreshLootLog() end
    return toRemove
end

-- ============================================================================
-- Per-Item Price Overrides (Vendor-Only / Excluded) & Surgical Loot Removal
-- ============================================================================

function Hourly:GetItemOverride(itemID)
    if not self.db or not self.db.itemOverrides or not itemID then return nil end
    return self.db.itemOverrides[itemID]
end

function Hourly:GetItemOverridesCount()
    if not self.db or not self.db.itemOverrides then return 0 end
    local n = 0
    for _ in pairs(self.db.itemOverrides) do n = n + 1 end
    return n
end

-- Live-recalculates all active session lootLog entries & totals using current pricing/override rules
function Hourly:RecalculateSessionLoot()
    if not self.session or not self.session.lootLog then return end
    local ahGold, vendGold = 0, 0
    local ahCount, vendCount = 0, 0
    local ppLoot = 0

    for _, entry in ipairs(self.session.lootLog) do
        local name, link, quality, _, _, _, _, _, _, _, sellPrice, _, _, bindType = self.GetItemInfoCompat(entry.link or entry.itemID)
        if not name then
            name, link, quality, _, _, _, _, _, _, _, sellPrice, _, _, bindType = self.GetItemInfoCompat(entry.itemID)
        end
        local unitPrice, source = self:GetItemPrice(entry.itemID, sellPrice or 0, quality or entry.quality, name or entry.name, bindType, link or entry.link)
        local cnt = entry.count or 1
        entry.unitPrice = unitPrice or 0
        entry.source = source or "VENDOR"
        entry.totalValue = entry.unitPrice * cnt

        local isAH = (entry.source == "AH" or entry.source == "EXTERNAL")
        if isAH then
            ahGold = ahGold + entry.totalValue
            ahCount = ahCount + cnt
        else
            vendGold = vendGold + entry.totalValue
            vendCount = vendCount + cnt
        end
        if entry.fromPickPocket then
            ppLoot = ppLoot + entry.totalValue
        end
    end

    self.session.ahLootGold = ahGold
    self.session.vendorLootGold = vendGold
    self.session.ahItemsCount = ahCount
    self.session.vendorItemsCount = vendCount
    self.session.pickPocketLoot = ppLoot

    if self.UpdateDisplay then self:UpdateDisplay() end
    if self.RefreshLootLog then self:RefreshLootLog() end
    if self.RefreshSettingsUI then self:RefreshSettingsUI() end
end

function Hourly:SetItemOverride(itemID, mode, displayLabel)
    if not self.db or not itemID or itemID <= 0 then return end
    self.db.itemOverrides = self.db.itemOverrides or {}
    local label = displayLabel or ("Item #" .. tostring(itemID))

    if mode == "vendor" or mode == "exclude" then
        self.db.itemOverrides[itemID] = mode
        local modeText = (mode == "exclude") and "Excluded (0g)" or "Vendor-Only"
        self:Print(string.format(self:L("MSG_OVERRIDE_SET"), label, modeText))
    else
        self.db.itemOverrides[itemID] = nil
        self:Print(string.format(self:L("MSG_OVERRIDE_CLEARED"), label))
    end
    self:RecalculateSessionLoot()
end

function Hourly:ClearAllItemOverrides()
    if not self.db then return end
    self.db.itemOverrides = {}
    self:Print(self:L("MSG_OVERRIDES_CLEARED"))
    self:RecalculateSessionLoot()
end

function Hourly:RemoveLootLogEntry(itemID, category)
    if not self.session or not self.session.lootLog or not itemID then return false end
    for idx, entry in ipairs(self.session.lootLog) do
        local entryCat = entry.category or (entry.fromPickPocket and "pickpocket" or "loot")
        if entry.itemID == itemID and (not category or entryCat == category) then
            local val = entry.totalValue or 0
            local cnt = entry.count or 1
            local isAH = (entry.source == "AH" or entry.source == "EXTERNAL")
            if isAH then
                self.session.ahLootGold = math.max(0, self.session.ahLootGold - val)
                self.session.ahItemsCount = math.max(0, self.session.ahItemsCount - cnt)
            else
                self.session.vendorLootGold = math.max(0, self.session.vendorLootGold - val)
                self.session.vendorItemsCount = math.max(0, self.session.vendorItemsCount - cnt)
            end
            if entry.fromPickPocket then
                self.session.pickPocketLoot = math.max(0, self.session.pickPocketLoot - val)
            end
            self.session.itemsLooted = math.max(0, self.session.itemsLooted - cnt)
            local label = entry.link or entry.name or ("Item #" .. tostring(itemID))
            table.remove(self.session.lootLog, idx)

            self:Print(string.format(self:L("MSG_ENTRY_REMOVED"), label))
            if self.UpdateDisplay then self:UpdateDisplay() end
            if self.RefreshLootLog then self:RefreshLootLog() end
            return true
        end
    end
    return false
end

-- ============================================================================
-- Spreadsheet TSV Export Builders (Excel / Google Sheets)
-- ============================================================================

function Hourly:BuildSessionTSV()
    local lines = {
        "ItemID\tItem\tCategory\tQty\tSource\tUnitCopper\tTotalCopper\tTotalGold",
    }
    for _, e in ipairs(self:GetSortedLootLog("value", "all")) do
        local cleanName = tostring(e.name or ""):gsub("[\t\r\n]", " ")
        local cat = e.category or (e.fromPickPocket and "pickpocket" or "loot")
        local tot = math.floor(e.totalValue or 0)
        table.insert(lines, string.format(
            "%d\t%s\t%s\t%d\t%s\t%d\t%d\t%.2f",
            e.itemID or 0, cleanName, cat, e.count or 1, e.source or "VENDOR",
            math.floor(e.unitPrice or 0), tot, tot / 10000
        ))
    end
    return table.concat(lines, "\n")
end

function Hourly:BuildHistoryTSV()
    local lines = {
        "Date\tZone\tElapsedSec\tTotalGold\tGoldPerHour\tXPPerHour\tHonorPerHour\tRepPerHour\tTopDrop",
    }
    for _, r in ipairs((self.db and self.db.history) or {}) do
        local z = tostring(r.zone or "Unknown"):gsub("[\t\r\n]", " ")
        local top = (r.topDrops and r.topDrops[1] and r.topDrops[1].name) or ""
        top = tostring(top):gsub("[\t\r\n]", " ")
        table.insert(lines, string.format(
            "%s\t%s\t%d\t%.2f\t%.2f\t%d\t%d\t%d\t%s",
            r.dateStr or "", z, r.elapsed or 0,
            (r.totalGold or 0) / 10000, (r.gph or 0) / 10000,
            r.xph or 0, r.hph or 0, r.rph or 0, top
        ))
    end
    return table.concat(lines, "\n")
end

-- ============================================================================
-- Pinned Target Item Watch + Mob Drop Rate Stats
-- ============================================================================

function Hourly:SetPinnedItem(itemID, name, icon, link, silent)
    if not self.db or not itemID or itemID <= 0 then return false end
    local s = self.db.settings
    local n, l, _, _, _, _, _, _, _, ic = self.GetItemInfoCompat(link or itemID)
    if not n then
        n, l, _, _, _, _, _, _, _, ic = self.GetItemInfoCompat(itemID)
    end
    local rec = self.db.prices and self.db.prices[itemID]

    s.pinnedItemID = itemID
    s.pinnedItemName = n or name or (rec and rec.name) or ("Item #" .. tostring(itemID))
    s.pinnedItemIcon = ic or icon or self.ICON_TEXTURE
    s.pinnedItemLink = l or link or s.pinnedItemName

    if not silent then
        self:Print(string.format(self:L("MSG_ITEM_PINNED"), s.pinnedItemLink or s.pinnedItemName))
    end
    if self.UpdateDisplay then self:UpdateDisplay() end
    if self.RefreshLootLog then self:RefreshLootLog() end
    if self.RefreshSettingsUI then self:RefreshSettingsUI() end
    return true
end

function Hourly:ClearPinnedItem(silent)
    if not self.db then return end
    local s = self.db.settings
    s.pinnedItemID = 0
    s.pinnedItemName = ""
    s.pinnedItemIcon = 0
    s.pinnedItemLink = ""
    if not silent then
        self:Print(self:L("MSG_ITEM_UNPINNED"))
    end
    if self.UpdateDisplay then self:UpdateDisplay() end
    if self.RefreshLootLog then self:RefreshLootLog() end
    if self.RefreshSettingsUI then self:RefreshSettingsUI() end
end

function Hourly:PinItemByQuery(query)
    if not query or query == "" then return false end
    local trimmed = strtrim and strtrim(query) or query:match("^%s*(.-)%s*$")
    if trimmed == "" then return false end

    -- 1) Item link?
    local linkID = tonumber(trimmed:match("item:(%d+)"))
    if linkID then
        return self:SetPinnedItem(linkID, nil, nil, trimmed, false)
    end

    -- 2) Numeric Item ID?
    local numID = tonumber(trimmed)
    if numID and numID > 0 then
        return self:SetPinnedItem(math.floor(numID), nil, nil, nil, false)
    end

    -- 3) Search current session lootLog, history itemCounts, AH cache, or WoW item cache by name
    local qLow = string.lower(trimmed)
    for _, e in ipairs(self.session.lootLog or {}) do
        if e.name and string.lower(e.name):find(qLow, 1, true) then
            return self:SetPinnedItem(e.itemID, e.name, e.icon, e.link, false)
        end
    end
    for _, run in ipairs((self.db and self.db.history) or {}) do
        if type(run.itemCounts) == "table" then
            for id, info in pairs(run.itemCounts) do
                if info.name and string.lower(info.name):find(qLow, 1, true) then
                    return self:SetPinnedItem(tonumber(id), info.name, info.icon, info.link, false)
                end
            end
        end
    end
    if self.db and self.db.prices then
        for id, rec in pairs(self.db.prices) do
            if rec.name and string.lower(rec.name):find(qLow, 1, true) then
                return self:SetPinnedItem(tonumber(id), rec.name, nil, nil, false)
            end
        end
    end
    local n, l, _, _, _, _, _, _, _, ic = self.GetItemInfoCompat(trimmed)
    if l then
        local id = tonumber(l:match("item:(%d+)"))
        if id then
            return self:SetPinnedItem(id, n, ic, l, false)
        end
    end

    self:Print(string.format(self:L("MSG_PIN_NOT_FOUND"), trimmed))
    return false
end

function Hourly:GetPinnedItemMetrics()
    local s = self.db and self.db.settings
    if not s or not s.pinnedItemID or s.pinnedItemID <= 0 then return nil end

    local itemID = s.pinnedItemID
    local count, totalValue = 0, 0
    local name = (s.pinnedItemName ~= "" and s.pinnedItemName) or ("Item #" .. tostring(itemID))
    local icon = (s.pinnedItemIcon and s.pinnedItemIcon ~= 0) and s.pinnedItemIcon or self.ICON_TEXTURE
    local link = (s.pinnedItemLink ~= "" and s.pinnedItemLink) or name

    for _, e in ipairs(self.session.lootLog or {}) do
        if e.itemID == itemID then
            count = count + (e.count or 0)
            totalValue = totalValue + (e.totalValue or 0)
            if e.name then name = e.name end
            if e.icon then icon = e.icon end
            if e.link then link = e.link end
        end
    end

    local elapsed = self:GetElapsedSeconds()
    local denom = elapsed > 0 and math.max(elapsed, 1) or 0
    local perHour = denom > 0 and ((count / denom) * 3600) or 0
    local valuePerHour = denom > 0 and ((totalValue / denom) * 3600) or 0
    local kills = self.session.kills or 0
    local dropRatePct = (kills > 0 and count > 0) and ((count / kills) * 100) or nil

    return {
        id = itemID,
        name = name,
        icon = icon,
        link = link,
        count = count,
        perHour = perHour,
        totalValue = totalValue,
        valuePerHour = valuePerHour,
        kills = kills,
        dropRatePct = dropRatePct,
    }
end

function Hourly:RecordMobKill(mobName)
    if not self.db or self.IsSecret(mobName) or not mobName or mobName == "" then return end
    self.db.mobStats = self.db.mobStats or {}
    local entry = self.db.mobStats[mobName]
    if not entry then
        -- Cap mobStats size to 500 entries so SavedVariables stays tiny
        local totalMobs = 0
        local oldestName, oldestTs = nil, nil
        for k, v in pairs(self.db.mobStats) do
            totalMobs = totalMobs + 1
            local ts = v.lastSeen or 0
            if not oldestTs or ts < oldestTs then
                oldestTs = ts
                oldestName = k
            end
        end
        if totalMobs >= 500 and oldestName then
            self.db.mobStats[oldestName] = nil
        end
        entry = { kills = 0, drops = {}, lastSeen = time() }
        self.db.mobStats[mobName] = entry
    end
    entry.kills = (entry.kills or 0) + 1
    entry.lastSeen = time()
end

function Hourly:RecordMobDrop(mobName, itemID, count)
    if not self.db or self.IsSecret(mobName) or self.IsSecret(itemID) or not mobName or mobName == "" or not itemID then return end
    count = (count and count > 0) and count or 1
    self.db.mobStats = self.db.mobStats or {}
    local entry = self.db.mobStats[mobName]
    if not entry then
        entry = { kills = 0, drops = {}, lastSeen = time() }
        self.db.mobStats[mobName] = entry
    end
    entry.drops = entry.drops or {}
    entry.drops[itemID] = (entry.drops[itemID] or 0) + count
    entry.lastSeen = time()
end

-- Returns drops, kills, pct, isMobSpecific
function Hourly:GetMobDropEstimate(mobName, itemID)
    if not itemID or itemID <= 0 then return nil end
    local entry = self.db and self.db.mobStats and mobName and self.db.mobStats[mobName]
    if entry and (entry.kills or 0) > 0 then
        local d = (entry.drops and entry.drops[itemID]) or 0
        local k = entry.kills
        return d, k, (d / k) * 100, true
    end
    -- Fallback to current session drop rate if player has kills & drops of this item
    local pin = self:GetPinnedItemMetrics()
    if pin and pin.id == itemID and pin.kills > 0 and pin.count > 0 then
        return pin.count, pin.kills, (pin.count / pin.kills) * 100, false
    end
    return nil
end

-- ============================================================================
-- All-Time Gathering / Fishing & Disenchanting Trackers
-- ============================================================================

function Hourly:GetAllTimeGathering()
    if not self.db then
        return {
            mining = { count = 0, value = 0 },
            herbalism = { count = 0, value = 0 },
            skinning = { count = 0, value = 0 },
            fishing = { count = 0, value = 0 },
        }
    end
    self.db.gatheringByChar = self.db.gatheringByChar or {}
    local key = self:GetCharKey()
    local g = self.db.gatheringByChar[key]
    if type(g) ~= "table" then
        g = {}
        self.db.gatheringByChar[key] = g
    end
    for _, prof in ipairs({ "mining", "herbalism", "skinning", "fishing" }) do
        if type(g[prof]) ~= "table" then
            g[prof] = { count = 0, value = 0 }
        end
    end
    return g
end

function Hourly:AddGatheringLoot(profKey, count, totalValue)
    if not self.db or not self.db.settings.trackGathering then return end
    local g = self:GetAllTimeGathering()
    local bucket = g[profKey]
    if not bucket then return end
    bucket.count = (bucket.count or 0) + math.max(1, math.floor(count or 1))
    bucket.value = (bucket.value or 0) + math.max(0, math.floor(totalValue or 0))
    if self.RefreshSettingsUI then self:RefreshSettingsUI() end
end

function Hourly:GetAllTimeDisenchant()
    if not self.db then
        return { count = 0, inputValue = 0, outputValue = 0, netProfit = 0 }
    end
    self.db.disenchantByChar = self.db.disenchantByChar or {}
    local key = self:GetCharKey()
    local d = self.db.disenchantByChar[key]
    if type(d) ~= "table" then
        d = { count = 0, inputValue = 0, outputValue = 0, netProfit = 0 }
        self.db.disenchantByChar[key] = d
    end
    return d
end

function Hourly:RecordDisenchant(inputValue, outputValue)
    if not self.db or not self.db.settings.trackDisenchant then return end
    local d = self:GetAllTimeDisenchant()
    inputValue = math.max(0, math.floor(inputValue or 0))
    outputValue = math.max(0, math.floor(outputValue or 0))
    d.count = (d.count or 0) + 1
    d.inputValue = (d.inputValue or 0) + inputValue
    d.outputValue = (d.outputValue or 0) + outputValue
    d.netProfit = d.outputValue - d.inputValue
    if self.RefreshSettingsUI then self:RefreshSettingsUI() end
end

function Hourly:ResetAllTimeProfStats()
    if not self.db then return end
    local key = self:GetCharKey()
    self.db.gatheringByChar = self.db.gatheringByChar or {}
    self.db.gatheringByChar[key] = {
        mining = { count = 0, value = 0 },
        herbalism = { count = 0, value = 0 },
        skinning = { count = 0, value = 0 },
        fishing = { count = 0, value = 0 },
    }
    self.db.disenchantByChar = self.db.disenchantByChar or {}
    self.db.disenchantByChar[key] = { count = 0, inputValue = 0, outputValue = 0, netProfit = 0 }
    self:Print(self:L("MSG_PROFS_RESET"))
    if self.RefreshSettingsUI then self:RefreshSettingsUI() end
end

-- ============================================================================
-- All-Time Service & Trade Tips Tracker (Enchanting, Lockpicking, Portals)
-- ============================================================================

function Hourly:GetAllTimeTips()
    if not self.db then
        return { total = 0, count = 0, serviceTotal = 0, serviceCount = 0, directTotal = 0, directCount = 0 }
    end
    self.db.tipsByChar = self.db.tipsByChar or {}
    local key = self:GetCharKey()
    local t = self.db.tipsByChar[key]
    if type(t) ~= "table" then
        t = { total = 0, count = 0, serviceTotal = 0, serviceCount = 0, directTotal = 0, directCount = 0 }
        self.db.tipsByChar[key] = t
    end
    return t
end

function Hourly:RecordTip(copper, isService, fromPlayer)
    if not self.db or not self.db.settings.trackTips then return false end
    copper = math.floor(tonumber(copper) or 0)
    if copper <= 0 then return false end

    local t = self:GetAllTimeTips()
    t.total = (t.total or 0) + copper
    t.count = (t.count or 0) + 1
    if isService then
        t.serviceTotal = (t.serviceTotal or 0) + copper
        t.serviceCount = (t.serviceCount or 0) + 1
    else
        t.directTotal = (t.directTotal or 0) + copper
        t.directCount = (t.directCount or 0) + 1
    end

    local kindLabel = isService and "Service" or "Direct"
    if fromPlayer and fromPlayer ~= "" then
        kindLabel = kindLabel .. " - " .. fromPlayer
    end
    self:Print(string.format(self:L("MSG_TIP_RECEIVED"), kindLabel, self:FormatMoney(copper, true)))

    if self.UpdateDisplay then self:UpdateDisplay() end
    if self.RefreshSettingsUI then self:RefreshSettingsUI() end
    return true
end

function Hourly:ResetAllTimeTips()
    if not self.db then return end
    self.db.tipsByChar = self.db.tipsByChar or {}
    self.db.tipsByChar[self:GetCharKey()] = {
        total = 0, count = 0,
        serviceTotal = 0, serviceCount = 0,
        directTotal = 0, directCount = 0,
    }
    self:Print(self:L("MSG_TIPS_RESET"))
    if self.UpdateDisplay then self:UpdateDisplay() end
    if self.RefreshSettingsUI then self:RefreshSettingsUI() end
end

-- ============================================================================
-- Hall of Fame (Personal Bests / Lifetime Records)
-- ============================================================================

function Hourly:GetRecords()
    if not self.db then
        return { allTimeGold = 0, allTimeKills = 0, bestDrop = nil, bestGph = nil, longestSession = nil }
    end
    self.db.recordsByChar = self.db.recordsByChar or {}
    local key = self:GetCharKey()
    local r = self.db.recordsByChar[key]
    if type(r) ~= "table" then
        r = { allTimeGold = 0, allTimeKills = 0, bestDrop = nil, bestGph = nil, longestSession = nil }
        self.db.recordsByChar[key] = r
    end
    return r
end

function Hourly:AddRecordGold(copper)
    if not copper or copper <= 0 or not self.db then return end
    local r = self:GetRecords()
    r.allTimeGold = (r.allTimeGold or 0) + math.floor(copper)
end

function Hourly:AddRecordKill()
    if not self.db then return end
    local r = self:GetRecords()
    r.allTimeKills = (r.allTimeKills or 0) + 1
end

function Hourly:CheckBestDropRecord(itemID, name, link, icon, unitPrice, count)
    if not self.db or not unitPrice or unitPrice <= 0 then return end
    local r = self:GetRecords()
    if not r.bestDrop or unitPrice > (r.bestDrop.value or 0) then
        local zone = (GetRealZoneText and GetRealZoneText()) or (GetZoneText and GetZoneText()) or "Unknown"
        local nowTs = time()
        r.bestDrop = {
            itemID = itemID,
            name = name or link or ("Item #" .. tostring(itemID)),
            link = link,
            icon = icon or self.ICON_TEXTURE,
            value = math.floor(unitPrice),
            zone = zone,
            dateStr = (date and date("%Y-%m-%d", nowTs)) or tostring(nowTs),
        }
    end
end

function Hourly:UpdateRunRecords(elapsed, gph, zone)
    if not self.db then return end
    local r = self:GetRecords()
    local nowTs = time()
    local dateStr = (date and date("%Y-%m-%d", nowTs)) or tostring(nowTs)
    zone = (zone and zone ~= "") and zone or "Unknown"

    if elapsed and elapsed >= 300 and gph and gph > 0 then
        if not r.bestGph or gph > (r.bestGph.gph or 0) then
            r.bestGph = {
                gph = math.floor(gph),
                elapsed = math.floor(elapsed),
                zone = zone,
                dateStr = dateStr,
            }
        end
    end
    if elapsed and elapsed > 0 then
        if not r.longestSession or elapsed > (r.longestSession.elapsed or 0) then
            r.longestSession = {
                elapsed = math.floor(elapsed),
                zone = zone,
                dateStr = dateStr,
            }
        end
    end
end

function Hourly:ResetRecords()
    if not self.db then return end
    self.db.recordsByChar = self.db.recordsByChar or {}
    self.db.recordsByChar[self:GetCharKey()] = {
        allTimeGold = 0,
        allTimeKills = 0,
        bestDrop = nil,
        bestGph = nil,
        longestSession = nil,
    }
    self:Print(self:L("MSG_HOF_RESET"))
    if self.RefreshSettingsUI then self:RefreshSettingsUI() end
end

function Hourly:AddXP(amount)
    if not amount or amount <= 0 then return end
    if not self:EnsureSessionStarted() then return end

    self.session.xpGained = self.session.xpGained + amount
    if self.UpdateDisplay then self:UpdateDisplay() end
end

function Hourly:AddHonor(amount)
    if not amount or amount <= 0 then return end
    if not self:EnsureSessionStarted() then return end

    self.session.honorGained = self.session.honorGained + amount
    self:CheckGoalProgress()
    if self.UpdateDisplay then self:UpdateDisplay() end
end

-- ============================================================================
-- Instance Lockout Tracker (5 instances/hour) & Farm Goal Engine
-- ============================================================================

function Hourly:GetActiveLockoutInfo()
    local nowTs = time()
    local list = (self.db and self.db.instanceLockouts) or {}
    local active = {}
    local oldestTs = nil

    for _, rec in ipairs(list) do
        if rec.timestamp and (nowTs - rec.timestamp) < 3600 then
            table.insert(active, rec)
            if not oldestTs or rec.timestamp < oldestTs then
                oldestTs = rec.timestamp
            end
        end
    end

    if self.db then
        self.db.instanceLockouts = active
    end

    local nextExpirySec = oldestTs and math.max(0, 3600 - (nowTs - oldestTs)) or nil
    return #active, nextExpirySec, active
end

function Hourly:RecordInstanceEntry(instanceName)
    if not self.db or not self.db.settings.trackInstances then return end
    if not instanceName or instanceName == "" then return end

    local nowTs = time()
    self.db.instanceLockouts = self.db.instanceLockouts or {}
    table.insert(self.db.instanceLockouts, 1, {
        timestamp = nowTs,
        name = instanceName,
    })
    -- Prune > 1 hour
    self:GetActiveLockoutInfo()

    self.session.currentInstanceName = instanceName
    self.session.currentInstanceStart = GetTime()
    self.session.instanceRunsCount = (self.session.instanceRunsCount or 0) + 1
    if self.UpdateDisplay then self:UpdateDisplay() end
end

function Hourly:ClearCurrentInstance()
    self.session.currentInstanceName = nil
    self.session.currentInstanceStart = 0
    if self.UpdateDisplay then self:UpdateDisplay() end
end

function Hourly:CheckGoalProgress()
    local cfg = self.db and self.db.settings
    if not cfg or cfg.goalType == "none" or self.session.goalReachedFired then return end

    local m = self:GetMetrics()
    if m.goalTarget and m.goalTarget > 0 and m.goalCurrent >= m.goalTarget then
        self.session.goalReachedFired = true
        local targetText = (cfg.goalType == "gold")
            and self:FormatMoney(m.goalTarget, true)
            or (self:FormatCompactNumber(m.goalTarget) .. " Honor")
        self:Print(string.format(self:L("MSG_GOAL_REACHED"), targetText))
        if self.ShowGoalReachedBanner then
            self:ShowGoalReachedBanner(targetText)
        end
    end
end

-- ============================================================================
-- Share Summary to Chat (Party / Raid / Guild or Chat EditBox)
-- ============================================================================

local function DispatchChatSummary(text, insertToEditBox)
    if insertToEditBox then
        if ChatEdit_ActivateChat and ChatFrame1EditBox then
            ChatEdit_ActivateChat(ChatFrame1EditBox)
            ChatFrame1EditBox:Insert(text)
            return
        elseif ChatFrame_OpenChat then
            ChatFrame_OpenChat(text)
            return
        end
    end

    local channel = nil
    if IsInRaid and IsInRaid() then
        channel = "RAID"
    elseif IsInGroup and IsInGroup() then
        channel = "PARTY"
    elseif IsInGuild and IsInGuild() then
        channel = "GUILD"
    end

    if channel and SendChatMessage then
        pcall(SendChatMessage, text, channel)
        Hourly:Print(string.format(Hourly:L("MSG_SHARED_CHAT"), channel))
    else
        Hourly:Print(text)
    end
end

function Hourly:ShareSessionToChat(insertToEditBox)
    local m = self:GetMetrics()
    local zone = (GetRealZoneText and GetRealZoneText()) or (GetZoneText and GetZoneText()) or "Farm"
    if zone == "" then zone = "Farm" end

    local parts = {
        string.format("[Hourly] %s (%s): %s/h", zone, self:FormatElapsed(m.elapsed), self:FormatMoneyPlain(m.gph)),
        "Total: " .. self:FormatMoneyPlain(m.totalGold),
    }
    if m.xpGained > 0 then
        table.insert(parts, self:FormatCompactNumber(m.xph) .. " XP/h")
    end
    if m.honorGained > 0 then
        table.insert(parts, self:FormatCompactNumber(m.hph) .. " Honor/h")
    end

    local top = self:GetSortedLootLog("value")[1]
    if top and top.totalValue > 0 then
        local itemLabel = top.link or top.name
        local qty = (top.count and top.count > 1) and ("x" .. top.count) or ""
        table.insert(parts, "Top: " .. itemLabel .. qty .. " (" .. self:FormatMoneyPlain(top.totalValue) .. ")")
    end

    DispatchChatSummary(table.concat(parts, " | "), insertToEditBox)
end

function Hourly:ShareRunToChat(run, insertToEditBox)
    if not run then return end
    local parts = {
        string.format("[Hourly] %s (%s): %s/h", run.zone or "Farm", self:FormatElapsed(run.elapsed or 0), self:FormatMoneyPlain(run.gph or 0)),
        "Total: " .. self:FormatMoneyPlain(run.totalGold or 0),
    }
    if (run.xpGained or 0) > 0 then
        table.insert(parts, self:FormatCompactNumber(run.xph or 0) .. " XP/h")
    end
    if run.topDrops and run.topDrops[1] then
        local d = run.topDrops[1]
        local qty = (d.count and d.count > 1) and ("x" .. d.count) or ""
        table.insert(parts, "Top: " .. (d.link or d.name) .. qty .. " (" .. self:FormatMoneyPlain(d.totalValue or 0) .. ")")
    end
    DispatchChatSummary(table.concat(parts, " | "), insertToEditBox)
end

function Hourly:AddReputation(faction, amount)
    if not amount or amount <= 0 then return end
    if not self:EnsureSessionStarted() then return end

    self.session.repGained = self.session.repGained + amount
    if faction and faction ~= "" then
        self.session.repByFaction[faction] = (self.session.repByFaction[faction] or 0) + amount
    end
    if self.UpdateDisplay then self:UpdateDisplay() end
end

function Hourly:GetMetrics()
    local elapsed = self:GetElapsedSeconds()
    local s = self.session
    local includeRaw = self.db.settings.includeRawGold

    local ahTotal = s.ahLootGold
    local vendorTotal = s.vendorLootGold + (includeRaw and s.rawGold or 0)
    local grossGold = ahTotal + vendorTotal
    local expenses = s.expenses or 0
    local totalGold = self.db.settings.deductExpenses and (grossGold - expenses) or grossGold
    local pickPocketSession = s.pickPocketLoot + (includeRaw and s.pickPocketCoins or 0)
    local allPP = self:GetAllTimePickPocket()
    local pickPocketAllCoins = allPP.coins or 0
    local pickPocketAllLoot = allPP.loot or 0
    local pickPocketAllTotal = pickPocketAllCoins + pickPocketAllLoot
    local allTips = self:GetAllTimeTips()

    -- Vendor Floor: guaranteed minimum value if every looted item were vendored
    local itemVendorFloor = 0
    for _, entry in ipairs(s.lootLog or {}) do
        if entry.source ~= "EXCLUDED" then
            local sellPrice = select(11, self.GetItemInfoCompat(entry.itemID))
            if not sellPrice or sellPrice <= 0 then
                local rec = self.db.prices and self.db.prices[entry.itemID]
                sellPrice = rec and rec.vendor or 0
            end
            itemVendorFloor = itemVendorFloor + math.floor(sellPrice or 0) * (entry.count or 1)
        end
    end
    local grossFloor = itemVendorFloor + (includeRaw and s.rawGold or 0)
    local vendorFloor = self.db.settings.deductExpenses and (grossFloor - expenses) or grossFloor

    local denomSec = elapsed > 0 and math.max(elapsed, 1) or 0
    local gph, xpm, xph, hph, rph, kph = 0, 0, 0, 0, 0, 0
    local displayGph, isSteadyGph = 0, false
    if denomSec > 0 then
        gph = (totalGold / denomSec) * 3600
        if self.db.settings.steadyEarlyGph and denomSec < 600 then
            displayGph = (totalGold / 600) * 3600
            isSteadyGph = true
        else
            displayGph = gph
        end
        xpm = (s.xpGained / denomSec) * 60
        xph = (s.xpGained / denomSec) * 3600
        hph = (s.honorGained / denomSec) * 3600
        rph = (s.repGained / denomSec) * 3600
        kph = ((s.kills or 0) / denomSec) * 3600
    end

    local level = UnitLevel and UnitLevel("player") or 1
    local maxLevel = self.GetMaxPlayerLevelCompat()
    local isMaxLevel = level >= maxLevel
    local ttlSeconds = nil
    local killsToLevel = nil
    if not isMaxLevel and UnitXP and UnitXPMax then
        local curXP = UnitXP("player") or 0
        local maxXP = UnitXPMax("player") or 0
        local remXP = math.max(0, maxXP - curXP)
        if s.xpGained > 0 and denomSec > 0 then
            local xpPerSec = s.xpGained / denomSec
            if xpPerSec > 0 then
                ttlSeconds = remXP / xpPerSec
            end
        end
        -- Rested-aware Kills to Level using GetXPExhaustion() & per-mob base XP
        local avgBaseXP = nil
        if (s.baseXPKills or 0) > 0 and (s.baseKillXP or 0) > 0 then
            avgBaseXP = s.baseKillXP / s.baseXPKills
        elseif (s.xpKills or 0) > 0 and (s.killXP or 0) > 0 then
            avgBaseXP = s.killXP / s.xpKills
        end
        if avgBaseXP and avgBaseXP > 0 then
            local rested = (GetXPExhaustion and GetXPExhaustion()) or 0
            if rested and rested > 0 then
                local restedPortion = math.min(remXP, rested)
                local normalPortion = math.max(0, remXP - restedPortion)
                local killsRested = restedPortion / (avgBaseXP * 2)
                local killsNormal = normalPortion / avgBaseXP
                killsToLevel = math.ceil(killsRested + killsNormal)
            else
                killsToLevel = math.ceil(remXP / avgBaseXP)
            end
        end
    end

    -- Farm Goal metrics
    local goalType = self.db.settings.goalType or "none"
    local goalAmount = math.max(1, tonumber(self.db.settings.goalAmount) or 100)
    local goalCurrent, goalTarget, goalPct, goalEtaSec = 0, 0, 0, nil
    if goalType == "gold" then
        goalTarget = goalAmount * 10000
        goalCurrent = math.max(0, totalGold)
        goalPct = math.min(100, (goalCurrent / goalTarget) * 100)
        if goalCurrent < goalTarget and gph > 0 then
            goalEtaSec = ((goalTarget - goalCurrent) / (gph / 3600))
        end
    elseif goalType == "honor" then
        goalTarget = goalAmount
        goalCurrent = math.max(0, s.honorGained or 0)
        goalPct = math.min(100, (goalCurrent / goalTarget) * 100)
        if goalCurrent < goalTarget and hph > 0 then
            goalEtaSec = ((goalTarget - goalCurrent) / (hph / 3600))
        end
    end

    -- Instance Lockout info
    local lockoutCount, lockoutNextSec = self:GetActiveLockoutInfo()
    local instElapsed = (s.currentInstanceName and s.currentInstanceStart and s.currentInstanceStart > 0)
        and math.max(0, GetTime() - s.currentInstanceStart) or 0

    return {
        elapsed = elapsed,
        started = s.started,
        paused = s.paused,
        autoPaused = s.autoPaused,
        autoPauseReason = s.autoPauseReason,
        ahTotal = ahTotal,
        vendorTotal = vendorTotal,
        totalGold = totalGold,
        grossGold = grossGold,
        vendorFloor = vendorFloor,
        expenses = expenses,
        rawGold = s.rawGold,
        ahLootGold = s.ahLootGold,
        vendorLootGold = s.vendorLootGold,
        pickPocketCoins = s.pickPocketCoins,
        pickPocketLoot = s.pickPocketLoot,
        pickPocketSession = pickPocketSession,
        pickPocketAllCoins = pickPocketAllCoins,
        pickPocketAllLoot = pickPocketAllLoot,
        pickPocketAllTotal = pickPocketAllTotal,
        tipsAllTotal = allTips.total or 0,
        tipsAllCount = allTips.count or 0,
        tipsServiceTotal = allTips.serviceTotal or 0,
        tipsServiceCount = allTips.serviceCount or 0,
        tipsDirectTotal = allTips.directTotal or 0,
        tipsDirectCount = allTips.directCount or 0,
        ahItemsCount = s.ahItemsCount,
        vendorItemsCount = s.vendorItemsCount,
        itemsLooted = s.itemsLooted,
        gph = gph,
        displayGph = displayGph,
        isSteadyGph = isSteadyGph,
        xpGained = s.xpGained,
        xpm = xpm,
        xph = xph,
        ttlSeconds = ttlSeconds,
        killsToLevel = killsToLevel,
        kills = s.kills or 0,
        kph = kph,
        isMaxLevel = isMaxLevel,
        honorGained = s.honorGained,
        hph = hph,
        repGained = s.repGained,
        rph = rph,
        goalType = goalType,
        goalCurrent = goalCurrent,
        goalTarget = goalTarget,
        goalPct = goalPct,
        goalEtaSec = goalEtaSec,
        lockoutCount = lockoutCount,
        lockoutNextSec = lockoutNextSec,
        currentInstanceName = s.currentInstanceName,
        currentInstanceElapsed = instElapsed,
    }
end

-- ============================================================================
-- Farm History Engine (Save & Compare Runs / Zones)
-- ============================================================================

function Hourly:SaveCurrentRun(customLabel, silent)
    if not self.db then return nil end
    local m = self:GetMetrics()
    if m.elapsed <= 0 and m.totalGold <= 0 and m.xpGained <= 0 and m.honorGained <= 0 and m.repGained <= 0 then
        if not silent then
            self:Print(self:L("MSG_RUN_TOO_SHORT"))
        end
        return nil
    end

    local zone = self:GetNormalizedZone()
    local subzone = (GetSubZoneText and GetSubZoneText()) or ""
    if customLabel and customLabel ~= "" then
        zone = customLabel
    end

    local sortedLoot = self:GetSortedLootLog("value")
    local topDrops = {}
    for i = 1, math.min(#sortedLoot, 3) do
        local e = sortedLoot[i]
        table.insert(topDrops, {
            itemID = e.itemID,
            name = e.name,
            link = e.link,
            count = e.count,
            totalValue = e.totalValue,
            source = e.source,
        })
    end

    -- Compact per-item counts (top 40) so History "By Item" can rank zones for any farmed ore/fish/herb/drop
    local itemCounts = {}
    local itemCountKeys = 0
    for _, e in ipairs(sortedLoot) do
        if e.itemID and (e.count or 0) > 0 then
            if itemCounts[e.itemID] then
                itemCounts[e.itemID].count = itemCounts[e.itemID].count + e.count
                itemCounts[e.itemID].value = itemCounts[e.itemID].value + (e.totalValue or 0)
            elseif itemCountKeys < 40 then
                itemCountKeys = itemCountKeys + 1
                itemCounts[e.itemID] = {
                    count = e.count,
                    name = e.name,
                    icon = e.icon,
                    link = e.link,
                    value = e.totalValue or 0,
                }
            end
        end
    end

    local nowTs = time()
    local dateStr = (date and date("%Y-%m-%d %H:%M", nowTs)) or tostring(nowTs)
    local run = {
        id = tostring(nowTs) .. "_" .. tostring(math.random(1000, 9999)),
        timestamp = nowTs,
        dateStr = dateStr,
        zone = zone,
        subzone = subzone,
        elapsed = math.max(1, math.floor(m.elapsed)),
        totalGold = math.floor(m.totalGold),
        ahLootGold = math.floor(m.ahLootGold),
        vendorLootGold = math.floor(m.vendorLootGold),
        rawGold = math.floor(m.rawGold),
        pickPocketTotal = math.floor(m.pickPocketSession),
        itemsLooted = m.itemsLooted,
        gph = math.floor(m.gph),
        xpGained = math.floor(m.xpGained),
        xph = math.floor(m.xph),
        honorGained = math.floor(m.honorGained),
        hph = math.floor(m.hph),
        repGained = math.floor(m.repGained),
        rph = math.floor(m.rph),
        topDrops = topDrops,
        itemCounts = itemCounts,
    }

    self:UpdateRunRecords(run.elapsed, run.gph, run.zone)

    self.db.history = self.db.history or {}
    table.insert(self.db.history, 1, run)
    if #self.db.history > 100 then
        table.remove(self.db.history)
    end

    if not silent then
        self:Print(string.format(self:L("MSG_RUN_SAVED"), run.zone, self:FormatElapsed(run.elapsed), self:FormatMoney(run.gph, true)))
    end
    if self.RefreshHistoryUI then
        self:RefreshHistoryUI()
    end
    return run
end

-- ============================================================================
-- Active Session Persistence (30-min smart reload/relog restore + archive)
-- ============================================================================

local function CopyLootLog(log)
    local out = {}
    if type(log) ~= "table" then return out end
    for i, e in ipairs(log) do
        out[i] = {
            timestamp = e.timestamp,
            itemID = e.itemID,
            link = e.link,
            name = e.name,
            icon = e.icon,
            quality = e.quality,
            count = e.count,
            unitPrice = e.unitPrice,
            source = e.source,
            totalValue = e.totalValue,
            fromPickPocket = e.fromPickPocket,
            category = e.category,
        }
    end
    return out
end

local function CopyFlatTable(tbl)
    local out = {}
    if type(tbl) ~= "table" then return out end
    for k, v in pairs(tbl) do
        out[k] = v
    end
    return out
end

function Hourly:ClearActiveSessionSnapshot()
    if not self.db or not self.db.activeSessionByChar then return end
    self.db.activeSessionByChar[self:GetCharKey()] = nil
end

function Hourly:SaveActiveSessionSnapshot()
    if not self.db then return end
    local s = self.session
    if not s or not s.started then
        self:ClearActiveSessionSnapshot()
        return
    end

    local elapsed = math.floor(self:GetElapsedSeconds())
    if elapsed <= 0 and s.rawGold <= 0 and s.ahLootGold <= 0 and s.vendorLootGold <= 0
        and s.xpGained <= 0 and s.honorGained <= 0 and s.repGained <= 0
    then
        self:ClearActiveSessionSnapshot()
        return
    end

    local zone = self:GetNormalizedZone()
    local subzone = (GetSubZoneText and GetSubZoneText()) or ""

    local m = self:GetMetrics()
    self:UpdateRunRecords(elapsed, m.gph, zone)

    self.db.activeSessionByChar = self.db.activeSessionByChar or {}
    self.db.activeSessionByChar[self:GetCharKey()] = {
        savedAt = time(),
        elapsed = elapsed,
        started = true,
        manualPaused = (s.paused and not s.autoPaused) and true or false,
        zone = zone,
        subzone = subzone,
        rawGold = s.rawGold,
        ahLootGold = s.ahLootGold,
        vendorLootGold = s.vendorLootGold,
        expenses = s.expenses or 0,
        pickPocketCoins = s.pickPocketCoins,
        pickPocketLoot = s.pickPocketLoot,
        ahItemsCount = s.ahItemsCount,
        vendorItemsCount = s.vendorItemsCount,
        itemsLooted = s.itemsLooted,
        kills = s.kills or 0,
        xpKills = s.xpKills or 0,
        killXP = s.killXP or 0,
        xpGained = s.xpGained,
        honorGained = s.honorGained,
        repGained = s.repGained,
        repByFaction = CopyFlatTable(s.repByFaction),
        lootLog = CopyLootLog(s.lootLog),
    }
end

function Hourly:ArchiveSnapshotToHistory(snap)
    if not self.db or not snap then return nil end
    local elapsed = math.max(1, math.floor(snap.elapsed or 0))
    local includeRaw = self.db.settings.includeRawGold
    local totalGold = (snap.ahLootGold or 0) + (snap.vendorLootGold or 0) + (includeRaw and (snap.rawGold or 0) or 0)
    local ppTotal = (snap.pickPocketLoot or 0) + (includeRaw and (snap.pickPocketCoins or 0) or 0)

    local sortedLoot = CopyLootLog(snap.lootLog)
    table.sort(sortedLoot, function(a, b) return (a.totalValue or 0) > (b.totalValue or 0) end)
    local topDrops = {}
    for i = 1, math.min(#sortedLoot, 3) do
        local e = sortedLoot[i]
        table.insert(topDrops, {
            itemID = e.itemID,
            name = e.name,
            link = e.link,
            count = e.count,
            totalValue = e.totalValue,
            source = e.source,
        })
    end
    local itemCounts = {}
    for i = 1, math.min(#sortedLoot, 40) do
        local e = sortedLoot[i]
        if e.itemID and (e.count or 0) > 0 then
            itemCounts[e.itemID] = {
                count = e.count,
                name = e.name,
                icon = e.icon,
                link = e.link,
                value = e.totalValue or 0,
            }
        end
    end

    local ts = snap.savedAt or time()
    local run = {
        id = tostring(ts) .. "_" .. tostring(math.random(1000, 9999)),
        timestamp = ts,
        dateStr = (date and date("%Y-%m-%d %H:%M", ts)) or tostring(ts),
        zone = snap.zone or "Unknown",
        subzone = snap.subzone or "",
        elapsed = elapsed,
        totalGold = math.floor(totalGold),
        ahLootGold = math.floor(snap.ahLootGold or 0),
        vendorLootGold = math.floor(snap.vendorLootGold or 0),
        rawGold = math.floor(snap.rawGold or 0),
        pickPocketTotal = math.floor(ppTotal),
        itemsLooted = snap.itemsLooted or 0,
        gph = math.floor((totalGold / elapsed) * 3600),
        xpGained = math.floor(snap.xpGained or 0),
        xph = math.floor(((snap.xpGained or 0) / elapsed) * 3600),
        honorGained = math.floor(snap.honorGained or 0),
        hph = math.floor(((snap.honorGained or 0) / elapsed) * 3600),
        repGained = math.floor(snap.repGained or 0),
        rph = math.floor(((snap.repGained or 0) / elapsed) * 3600),
        topDrops = topDrops,
        itemCounts = itemCounts,
    }
    self:UpdateRunRecords(run.elapsed, run.gph, run.zone)

    self.db.history = self.db.history or {}
    table.insert(self.db.history, 1, run)
    if #self.db.history > 100 then
        table.remove(self.db.history)
    end
    return run
end

function Hourly:RestoreOrArchiveActiveSession()
    if not self.db or not self.db.settings.restoreSession then
        return false
    end
    local byChar = self.db.activeSessionByChar
    local snap = byChar and byChar[self:GetCharKey()]
    if not snap or not snap.started then
        return false
    end

    local offlineSec = math.max(0, time() - (snap.savedAt or 0))
    if offlineSec > SESSION_RESTORE_MAX_OFFLINE then
        -- Older than 30 min -> archive to Farm History (if >= 2 min) and start clean
        if (snap.elapsed or 0) >= 120 and self.db.settings.autoSaveOnReset then
            local archived = self:ArchiveSnapshotToHistory(snap)
            if archived then
                self:Print(string.format(self:L("MSG_SESSION_ARCHIVED"), archived.zone, self:FormatElapsed(archived.elapsed)))
            end
        end
        self:ClearActiveSessionSnapshot()
        return false
    end

    -- Restore session seamlessly (offline time excluded!)
    local now = GetTime()
    local s = self.session
    s.started = true
    s.accumulatedTime = math.max(0, snap.elapsed or 0)
    s.lastResumeTime = now
    s.lastActivityTime = now
    s.rawGold = snap.rawGold or 0
    s.ahLootGold = snap.ahLootGold or 0
    s.vendorLootGold = snap.vendorLootGold or 0
    s.expenses = snap.expenses or 0
    s.pickPocketCoins = snap.pickPocketCoins or 0
    s.pickPocketLoot = snap.pickPocketLoot or 0
    s.ahItemsCount = snap.ahItemsCount or 0
    s.vendorItemsCount = snap.vendorItemsCount or 0
    s.itemsLooted = snap.itemsLooted or 0
    s.kills = snap.kills or 0
    s.xpKills = snap.xpKills or 0
    s.killXP = snap.killXP or 0
    s.xpGained = snap.xpGained or 0
    s.honorGained = snap.honorGained or 0
    s.repGained = snap.repGained or 0
    s.repByFaction = CopyFlatTable(snap.repByFaction)
    s.lootLog = CopyLootLog(snap.lootLog)
    s.openables = {}

    if snap.manualPaused then
        s.paused = true
        s.autoPaused = false
        s.autoPauseReason = nil
    elseif offlineSec <= SESSION_QUICK_RELOAD_SEC then
        -- Quick /reload: keep running immediately
        s.paused = false
        s.autoPaused = false
        s.autoPauseReason = nil
    else
        -- Relog / DC (15s..30m): wait paused until activity or Play click
        s.paused = true
        s.autoPaused = true
        s.autoPauseReason = "RELOG"
    end

    local m = self:GetMetrics()
    self:Print(string.format(self:L("MSG_SESSION_RESTORED"), self:FormatElapsed(m.elapsed), self:FormatMoney(m.gph, true)))
    return true
end

function Hourly:ResumeHistoryRun(runID)
    if not self.db or not self.db.history then return false end
    local targetRun
    for _, run in ipairs(self.db.history) do
        if run.id == runID then
            targetRun = run
            break
        end
    end
    if not targetRun then return false end

    local now = GetTime()
    local s = self.session
    s.started = true
    s.paused = true
    s.autoPaused = true
    s.autoPauseReason = "RELOG"
    s.skipCityPause = false
    s.skipFlyPause = false
    s.accumulatedTime = math.max(1, targetRun.elapsed or 1)
    s.lastResumeTime = now
    s.lastActivityTime = now
    s.rawGold = targetRun.rawGold or 0
    s.ahLootGold = targetRun.ahLootGold or 0
    s.vendorLootGold = targetRun.vendorLootGold or 0
    s.pickPocketCoins = 0
    s.pickPocketLoot = targetRun.pickPocketTotal or 0
    s.ahItemsCount = 0
    s.vendorItemsCount = 0
    s.itemsLooted = targetRun.itemsLooted or 0
    s.xpGained = targetRun.xpGained or 0
    s.honorGained = targetRun.honorGained or 0
    s.repGained = targetRun.repGained or 0
    s.repByFaction = {}
    s.openables = {}
    s.lootLog = {}

    if type(targetRun.topDrops) == "table" then
        for _, d in ipairs(targetRun.topDrops) do
            table.insert(s.lootLog, {
                timestamp = targetRun.timestamp or time(),
                itemID = d.itemID,
                link = d.link,
                name = d.name,
                icon = self.ICON_TEXTURE,
                quality = 1,
                count = d.count or 1,
                unitPrice = math.floor((d.totalValue or 0) / math.max(1, d.count or 1)),
                source = d.source or "VENDOR",
                totalValue = d.totalValue or 0,
            })
        end
    end

    if self.SyncTrackingBaselines then self:SyncTrackingBaselines() end
    self:SaveActiveSessionSnapshot()
    if self.UpdateDisplay then self:UpdateDisplay() end
    if self.RefreshLootLog then self:RefreshLootLog() end
    if self.RefreshSettingsUI then self:RefreshSettingsUI() end

    self:Print(string.format(self:L("MSG_RUN_RESUMED"), targetRun.zone or "Unknown", self:FormatElapsed(s.accumulatedTime)))
    return true
end

function Hourly:CombineHistoryRuns(runs)
    if not self.db or type(runs) ~= "table" or #runs < 2 then return nil end

    local totalElapsed, totalGold, ahLoot, vendorLoot, rawGold = 0, 0, 0, 0, 0
    local totalXP, totalHonor, totalRep, totalPP, totalItems = 0, 0, 0, 0, 0
    local zoneSet, zoneName = {}, nil
    local dropMap = {}
    local itemCounts = {}

    for _, r in ipairs(runs) do
        totalElapsed = totalElapsed + math.max(1, r.elapsed or 0)
        totalGold = totalGold + (r.totalGold or 0)
        ahLoot = ahLoot + (r.ahLootGold or 0)
        vendorLoot = vendorLoot + (r.vendorLootGold or 0)
        rawGold = rawGold + (r.rawGold or 0)
        totalXP = totalXP + (r.xpGained or 0)
        totalHonor = totalHonor + (r.honorGained or 0)
        totalRep = totalRep + (r.repGained or 0)
        totalPP = totalPP + (r.pickPocketTotal or 0)
        totalItems = totalItems + (r.itemsLooted or 0)

        local z = r.zone or "Unknown"
        zoneSet[z] = true
        zoneName = z

        if type(r.itemCounts) == "table" then
            for id, info in pairs(r.itemCounts) do
                local numId = tonumber(id)
                if numId then
                    if not itemCounts[numId] then
                        itemCounts[numId] = {
                            count = 0,
                            name = info.name,
                            icon = info.icon,
                            link = info.link,
                            value = 0,
                        }
                    end
                    itemCounts[numId].count = itemCounts[numId].count + (info.count or 0)
                    itemCounts[numId].value = itemCounts[numId].value + (info.value or 0)
                end
            end
        end

        if type(r.topDrops) == "table" then
            for _, d in ipairs(r.topDrops) do
                local key = d.itemID or d.name
                if key then
                    if not dropMap[key] then
                        dropMap[key] = {
                            itemID = d.itemID,
                            name = d.name,
                            link = d.link,
                            count = 0,
                            totalValue = 0,
                            source = d.source,
                        }
                    end
                    dropMap[key].count = dropMap[key].count + (d.count or 1)
                    dropMap[key].totalValue = dropMap[key].totalValue + (d.totalValue or 0)
                end
            end
        end
    end

    local uniqueZones = 0
    for _ in pairs(zoneSet) do uniqueZones = uniqueZones + 1 end
    local label = (uniqueZones == 1 and zoneName or "Combined") .. " (" .. #runs .. " runs)"

    local dropsList = {}
    for _, d in pairs(dropMap) do table.insert(dropsList, d) end
    table.sort(dropsList, function(a, b) return (a.totalValue or 0) > (b.totalValue or 0) end)
    local topDrops = {}
    for i = 1, math.min(#dropsList, 3) do topDrops[i] = dropsList[i] end

    local denom = math.max(1, totalElapsed)
    local nowTs = time()
    local combined = {
        id = tostring(nowTs) .. "_" .. tostring(math.random(1000, 9999)),
        timestamp = nowTs,
        dateStr = (date and date("%Y-%m-%d %H:%M", nowTs)) or tostring(nowTs),
        zone = label,
        subzone = "",
        elapsed = totalElapsed,
        totalGold = math.floor(totalGold),
        ahLootGold = math.floor(ahLoot),
        vendorLootGold = math.floor(vendorLoot),
        rawGold = math.floor(rawGold),
        pickPocketTotal = math.floor(totalPP),
        itemsLooted = totalItems,
        gph = math.floor((totalGold / denom) * 3600),
        xpGained = math.floor(totalXP),
        xph = math.floor((totalXP / denom) * 3600),
        honorGained = math.floor(totalHonor),
        hph = math.floor((totalHonor / denom) * 3600),
        repGained = math.floor(totalRep),
        rph = math.floor((totalRep / denom) * 3600),
        topDrops = topDrops,
        itemCounts = itemCounts,
    }

    self.db.history = self.db.history or {}
    table.insert(self.db.history, 1, combined)
    if #self.db.history > 100 then
        table.remove(self.db.history)
    end

    self:Print(string.format(self:L("MSG_RUNS_COMBINED"), #runs, self:FormatElapsed(combined.elapsed), self:FormatMoney(combined.gph, true)))
    if self.RefreshHistoryUI then
        self:RefreshHistoryUI()
    end
    return combined
end

function Hourly:DeleteHistoryRun(runID)
    if not self.db or not self.db.history then return end
    for i, run in ipairs(self.db.history) do
        if run.id == runID then
            table.remove(self.db.history, i)
            break
        end
    end
    if self.RefreshHistoryUI then
        self:RefreshHistoryUI()
    end
end

function Hourly:ClearHistory()
    if not self.db then return end
    self.db.history = {}
    self:Print(self:L("MSG_HISTORY_CLEARED"))
    if self.RefreshHistoryUI then
        self:RefreshHistoryUI()
    end
end

function Hourly:GetZoneAggregates()
    local byZone = {}
    local list = {}
    local history = (self.db and self.db.history) or {}

    for _, run in ipairs(history) do
        local z = run.zone or "Unknown"
        local agg = byZone[z]
        if not agg then
            agg = {
                zone = z,
                runs = 0,
                totalElapsed = 0,
                totalGold = 0,
                totalXP = 0,
                totalHonor = 0,
                totalRep = 0,
                bestGph = 0,
            }
            byZone[z] = agg
            table.insert(list, agg)
        end
        agg.runs = agg.runs + 1
        agg.totalElapsed = agg.totalElapsed + math.max(1, run.elapsed or 0)
        agg.totalGold = agg.totalGold + (run.totalGold or 0)
        agg.totalXP = agg.totalXP + (run.xpGained or 0)
        agg.totalHonor = agg.totalHonor + (run.honorGained or 0)
        agg.totalRep = agg.totalRep + (run.repGained or 0)
        if (run.gph or 0) > agg.bestGph then
            agg.bestGph = run.gph or 0
        end
    end

    for _, agg in ipairs(list) do
        local denom = math.max(1, agg.totalElapsed)
        agg.avgGph = (agg.totalGold / denom) * 3600
        agg.avgXph = (agg.totalXP / denom) * 3600
        agg.avgHph = (agg.totalHonor / denom) * 3600
        agg.avgRph = (agg.totalRep / denom) * 3600
    end

    table.sort(list, function(a, b)
        return a.avgGph > b.avgGph
    end)

    return list
end

-- Returns list of unique farmed items across saved History (+ pinned item) for History "By Item" tab
function Hourly:GetKnownHistoryItems()
    local byId = {}
    local list = {}
    local pinnedID = self.db and self.db.settings and self.db.settings.pinnedItemID or 0

    local function TouchItem(id, name, icon, link, count, value)
        id = tonumber(id)
        if not id or id <= 0 then return end
        local rec = byId[id]
        if not rec then
            rec = {
                itemID = id,
                name = name or ("Item #" .. tostring(id)),
                icon = icon or self.ICON_TEXTURE,
                link = link or name,
                totalCount = 0,
                totalValue = 0,
                isPinned = (id == pinnedID),
            }
            byId[id] = rec
            table.insert(list, rec)
        end
        rec.totalCount = rec.totalCount + (count or 0)
        rec.totalValue = rec.totalValue + (value or 0)
        if name and name ~= "" then rec.name = name end
        if icon and icon ~= 0 then rec.icon = icon end
        if link and link ~= "" then rec.link = link end
    end

    if pinnedID > 0 then
        local s = self.db.settings
        TouchItem(pinnedID, s.pinnedItemName, s.pinnedItemIcon, s.pinnedItemLink, 0, 0)
    end

    for _, run in ipairs((self.db and self.db.history) or {}) do
        if type(run.itemCounts) == "table" then
            for id, info in pairs(run.itemCounts) do
                TouchItem(id, info.name, info.icon, info.link, info.count or 0, info.value or 0)
            end
        elseif type(run.topDrops) == "table" then
            for _, d in ipairs(run.topDrops) do
                TouchItem(d.itemID, d.name, nil, d.link, d.count or 1, d.totalValue or 0)
            end
        end
    end

    table.sort(list, function(a, b)
        if a.isPinned ~= b.isPinned then return a.isPinned end
        if a.totalCount ~= b.totalCount then return a.totalCount > b.totalCount end
        return a.totalValue > b.totalValue
    end)

    return list
end

-- Ranks zones by avg Items/hour for a specific itemID across saved runs
function Hourly:GetItemZoneAggregates(itemID)
    itemID = tonumber(itemID)
    if not itemID or itemID <= 0 then return {} end

    local byZone = {}
    local list = {}
    local history = (self.db and self.db.history) or {}

    for _, run in ipairs(history) do
        local info = run.itemCounts and (run.itemCounts[itemID] or run.itemCounts[tostring(itemID)])
        local cnt, val = 0, 0
        if info then
            cnt = info.count or 0
            val = info.value or 0
        elseif type(run.topDrops) == "table" then
            for _, d in ipairs(run.topDrops) do
                if d.itemID == itemID then
                    cnt = cnt + (d.count or 1)
                    val = val + (d.totalValue or 0)
                end
            end
        end

        if cnt > 0 then
            local z = run.zone or "Unknown"
            local elapsed = math.max(1, run.elapsed or 1)
            local runPerHour = (cnt / elapsed) * 3600
            local agg = byZone[z]
            if not agg then
                agg = {
                    zone = z,
                    runs = 0,
                    totalElapsed = 0,
                    totalCount = 0,
                    totalValue = 0,
                    bestPerHour = 0,
                }
                byZone[z] = agg
                table.insert(list, agg)
            end
            agg.runs = agg.runs + 1
            agg.totalElapsed = agg.totalElapsed + elapsed
            agg.totalCount = agg.totalCount + cnt
            agg.totalValue = agg.totalValue + val
            if runPerHour > agg.bestPerHour then
                agg.bestPerHour = runPerHour
            end
        end
    end

    for _, agg in ipairs(list) do
        local denom = math.max(1, agg.totalElapsed)
        agg.avgPerHour = (agg.totalCount / denom) * 3600
        agg.avgValuePerHour = (agg.totalValue / denom) * 3600
    end

    table.sort(list, function(a, b)
        return a.avgPerHour > b.avgPerHour
    end)
    return list
end

-- ============================================================================
-- Slash Commands
-- ============================================================================

function Hourly:HandleSlashCommand(msg)
    local trimmed = strtrim and strtrim(msg or "") or (msg or ""):match("^%s*(.-)%s*$")
    local cmd, rest = trimmed:match("^(%S+)%s*(.*)$")
    cmd = string.lower(cmd or "")

    if cmd == "" or cmd == "config" or cmd == "settings" or cmd == "options" then
        if self.ToggleSettingsFrame then self:ToggleSettingsFrame() end
    elseif cmd == "toggle" or cmd == "show" or cmd == "hide" then
        self.db.settings.showBar = not self.db.settings.showBar
        if self.ApplyBarSettings then self:ApplyBarSettings() end
        if self.RefreshSettingsUI then self:RefreshSettingsUI() end
    elseif cmd == "reset" then
        self:ResetSession(false)
    elseif cmd == "resetpp" then
        self:ResetAllTimePickPocket()
    elseif cmd == "debugpp" then
        self.debugPP = not self.debugPP
        self:Print("Pick Pocket debug: " .. (self.debugPP and "|cff55ff55ON|r (saved to SavedVariables on /reload)" or "|cffff5555OFF|r"))
    elseif cmd == "debugclear" then
        if self.db then self.db.debugLog = {} end
        self:Print("Debug log cleared.")
    elseif cmd == "debugmm" then
        local b = self.minimapButton
        local hasStub = LibStub ~= nil
        local hasLDB = hasStub and (LibStub("LibDataBroker-1.1", true) ~= nil)
        local hasLDBI = hasStub and (LibStub("LibDBIcon-1.0", true) ~= nil)
        local bName = b and b:GetName() or "nil"
        local pName = (b and b:GetParent() and b:GetParent():GetName()) or "nil"
        local ic = b and b.icon
        self:Print(string.format(
            "MM v%s | LDB=%s LDBIcon=%s usedLDB=%s | btn=%s parent=%s | iconTex=%s",
            tostring(self.VERSION),
            tostring(hasLDB),
            tostring(hasLDBI),
            tostring(self.ldbDataObj ~= nil),
            tostring(bName),
            tostring(pName),
            tostring(ic and ic:GetTexture())
        ))
    elseif cmd == "pause" or cmd == "resume" then
        self:TogglePause(false)
    elseif cmd == "log" or cmd == "loot" then
        if self.ToggleLootLog then self:ToggleLootLog() end
    elseif cmd == "history" or cmd == "compare" then
        if self.ToggleHistoryFrame then self:ToggleHistoryFrame() end
    elseif cmd == "save" then
        self:SaveCurrentRun(rest ~= "" and rest or nil, false)
    elseif cmd == "share" then
        self:ShareSessionToChat(false)
    elseif cmd == "pin" then
        if rest and rest ~= "" then
            self:PinItemByQuery(rest)
        else
            self:ClearPinnedItem(false)
        end
    elseif cmd == "unpin" then
        self:ClearPinnedItem(false)
    elseif cmd == "testdrop" then
        if self.ShowBigDropAlert then
            self:ShowBigDropAlert("|cffa335ee[Test Epic Sword]|r", self.ICON_TEXTURE, 330000, "AH", 1)
        end
    elseif cmd == "scan" or cmd == "ah" then
        if self.TriggerAHScan then self:TriggerAHScan(true) end
    elseif cmd == "lock" then
        self.db.settings.locked = not self.db.settings.locked
        if self.ApplyBarSettings then self:ApplyBarSettings() end
        if self.RefreshSettingsUI then self:RefreshSettingsUI() end
    else
        self:Print(self:L("MSG_HELP_HEADER"))
        self:Print("  " .. self:L("MSG_HELP_CONFIG"))
        self:Print("  " .. self:L("MSG_HELP_TOGGLE"))
        self:Print("  " .. self:L("MSG_HELP_RESET"))
        self:Print("  " .. self:L("MSG_HELP_PAUSE"))
        self:Print("  " .. self:L("MSG_HELP_LOG"))
        self:Print("  " .. self:L("MSG_HELP_HISTORY"))
        self:Print("  " .. self:L("MSG_HELP_SAVE"))
        self:Print("  " .. self:L("MSG_HELP_SHARE"))
        self:Print("  " .. self:L("MSG_HELP_PIN"))
        self:Print("  " .. self:L("MSG_HELP_SCAN"))
        self:Print("  " .. self:L("MSG_HELP_LOCK"))
    end
end

-- ============================================================================
-- Addon Bootstrap
-- ============================================================================

local initFrame = CreateFrame("Frame")
initFrame:RegisterEvent("ADDON_LOADED")
initFrame:RegisterEvent("PLAYER_LOGIN")
initFrame:RegisterEvent("PLAYER_LOGOUT")

initFrame:SetScript("OnEvent", function(self, event, arg1)
    if event == "ADDON_LOADED" and arg1 == addonName then
        HourlyDB = MergeDefaults(HourlyDB, Hourly.DEFAULTS)
        Hourly.db = HourlyDB

        if Hourly.RecountAHItems then
            Hourly:RecountAHItems()
        end

        SLASH_HOURLY1 = "/hourly"
        SLASH_HOURLY2 = "/hr"
        SlashCmdList["HOURLY"] = function(msg)
            Hourly:HandleSlashCommand(msg)
        end

    elseif event == "PLAYER_LOGIN" then
        if not Hourly:RestoreOrArchiveActiveSession() then
            Hourly:ResetSession(true, true)
        end

        if Hourly.InitPricing then Hourly:InitPricing() end
        if Hourly.InitTracking then Hourly:InitTracking() end
        if Hourly.InitDisplay then Hourly:InitDisplay() end
        if Hourly.InitMapStats then Hourly:InitMapStats() end
        if Hourly.InitMinimap then Hourly:InitMinimap() end
        if Hourly.InitSettings then Hourly:InitSettings() end

        Hourly:Print(Hourly:L("LOADED_MSG"))

    elseif event == "PLAYER_LOGOUT" then
        Hourly:SaveActiveSessionSnapshot()
    end
end)
