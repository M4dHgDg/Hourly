local addonName, Hourly = ...

_G.Hourly = Hourly

Hourly.ADDON_NAME = addonName
Hourly.VERSION = "1.0.2"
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

        -- Pricing & AH
        subtractAHCut = true, -- Subtract 5% AH cut for realistic net G/h
        includeRawGold = true,
        autoScanAH = true,
        notifyAHScan = true,
        autoStart = true,
        autoPauseAFK = true,
        idlePauseMinutes = 2,
        autoPauseCity = false,
        autoPauseFlying = false,
        autoSaveOnReset = true,
        restoreSession = true,

        -- UI & Appearance
        showBar = true,
        locked = false,
        showMinimap = true,
        minimapAngle = 220,
        scale = 1.0,
        bgAlpha = 0.78,
        point = { "CENTER", "UIParent", "CENTER", 0, 180 },
        lootLogScale = 1.0,
        lootLogWidth = 460,
        lootLogHeight = 325,
        lootLogPoint = { "CENTER", "UIParent", "CENTER", 0, 0 },
        lootLogSort = "value", -- "value" | "recent" | "qty"
        historyWidth = 580,
        historyHeight = 450,
        historyPoint = { "CENTER", "UIParent", "CENTER", 0, 0 },
    },
    prices = {},
    ahMeta = {
        lastFullScan = 0,
        lastAnyUpdate = 0,
        itemCount = 0,
    },
    history = {},
    pickPocketByChar = {},
    activeSessionByChar = {},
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
    if gold >= 100 and compact then
        return string.format("%s|cffffd100%s|r%s", sign, self:FormatCompactNumber(gold), self.GOLD_ICON)
    elseif gold > 0 then
        if compact then
            if silver > 0 then
                return string.format("%s|cffffd100%d|r%s |cffc7c7cf%d|r%s", sign, gold, self.GOLD_ICON, silver, self.SILVER_ICON)
            else
                return string.format("%s|cffffd100%d|r%s", sign, gold, self.GOLD_ICON)
            end
        else
            return string.format("%s|cffffd100%d|r%s |cffc7c7cf%02d|r%s |cffeda55f%02d|r%s",
                sign, gold, self.GOLD_ICON, silver, self.SILVER_ICON, cop, self.COPPER_ICON)
        end
    elseif silver > 0 then
        if compact then
            return string.format("%s|cffc7c7cf%d|r%s |cffeda55f%d|r%s", sign, silver, self.SILVER_ICON, cop, self.COPPER_ICON)
        else
            return string.format("%s|cffc7c7cf%d|r%s |cffeda55f%02d|r%s", sign, silver, self.SILVER_ICON, cop, self.COPPER_ICON)
        end
    else
        return string.format("%s|cffeda55f%d|r%s", sign, cop, self.COPPER_ICON)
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
        if ok and onTaxi and not self.IsSecret(onTaxi) then
            return true
        end
    end
    if IsFlying then
        local ok, flying = pcall(IsFlying)
        if ok and flying and not self.IsSecret(flying) then
            return true
        end
    end
    return false
end

function Hourly:IsPlayerAFK()
    if UnitIsAFK then
        local ok, afk = pcall(UnitIsAFK, "player")
        if ok and afk and not self.IsSecret(afk) then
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

function Hourly:GetCharKey()
    local name = (UnitName and UnitName("player")) or "Player"
    local realm = (GetRealmName and GetRealmName()) or "Realm"
    return name .. "-" .. realm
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
    pickPocketCoins = 0,
    pickPocketLoot = 0,
    ahItemsCount = 0,
    vendorItemsCount = 0,
    itemsLooted = 0,
    xpGained = 0,
    honorGained = 0,
    repGained = 0,
    repByFaction = {},
    lootLog = {},
    openables = {},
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
    s.pickPocketCoins = 0
    s.pickPocketLoot = 0
    s.ahItemsCount = 0
    s.vendorItemsCount = 0
    s.itemsLooted = 0
    s.xpGained = 0
    s.honorGained = 0
    s.repGained = 0
    s.repByFaction = {}
    s.lootLog = {}
    s.openables = {}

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
    if self.UpdateDisplay then
        self:UpdateDisplay()
    end
    if self.RefreshLootLog then
        self:RefreshLootLog()
    end
end

-- Aggregated Loot Log: merges identical items (same itemID) into one row
function Hourly:AddLootedItem(itemID, link, count, unitPrice, source, itemName, itemIcon, itemQuality, fromPickPocket)
    count = (count and count > 0) and count or 1
    unitPrice = math.max(0, math.floor(unitPrice or 0))
    local totalValue = unitPrice * count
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
        if entry.itemID == itemID then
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
        }
        table.insert(self.session.lootLog, 1, resultEntry)
        if #self.session.lootLog > 250 then
            table.remove(self.session.lootLog)
        end
    end

    if self.UpdateDisplay then
        self:UpdateDisplay()
    end
    if self.RefreshLootLog then
        self:RefreshLootLog()
    end
    return resultEntry
end

-- Returns a sorted copy of session.lootLog by "value" | "recent" | "qty"
function Hourly:GetSortedLootLog(sortMode)
    local mode = sortMode or (self.db and self.db.settings and self.db.settings.lootLogSort) or "value"
    local list = {}
    for i, entry in ipairs(self.session.lootLog) do
        list[i] = entry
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
    if self.UpdateDisplay then self:UpdateDisplay() end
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
    local totalGold = ahTotal + vendorTotal
    local pickPocketSession = s.pickPocketLoot + (includeRaw and s.pickPocketCoins or 0)
    local allPP = self:GetAllTimePickPocket()
    local pickPocketAllCoins = allPP.coins or 0
    local pickPocketAllLoot = allPP.loot or 0
    local pickPocketAllTotal = pickPocketAllCoins + pickPocketAllLoot

    local denomSec = elapsed > 0 and math.max(elapsed, 1) or 0
    local gph, xpm, xph, hph, rph = 0, 0, 0, 0, 0
    if denomSec > 0 then
        gph = (totalGold / denomSec) * 3600
        xpm = (s.xpGained / denomSec) * 60
        xph = (s.xpGained / denomSec) * 3600
        hph = (s.honorGained / denomSec) * 3600
        rph = (s.repGained / denomSec) * 3600
    end

    local level = UnitLevel and UnitLevel("player") or 1
    local maxLevel = self.GetMaxPlayerLevelCompat()
    local isMaxLevel = level >= maxLevel
    local ttlSeconds = nil
    if not isMaxLevel and s.xpGained > 0 and denomSec > 0 and UnitXP and UnitXPMax then
        local curXP = UnitXP("player") or 0
        local maxXP = UnitXPMax("player") or 0
        local remXP = math.max(0, maxXP - curXP)
        local xpPerSec = s.xpGained / denomSec
        if xpPerSec > 0 then
            ttlSeconds = remXP / xpPerSec
        end
    end

    return {
        elapsed = elapsed,
        started = s.started,
        paused = s.paused,
        autoPaused = s.autoPaused,
        autoPauseReason = s.autoPauseReason,
        ahTotal = ahTotal,
        vendorTotal = vendorTotal,
        totalGold = totalGold,
        rawGold = s.rawGold,
        ahLootGold = s.ahLootGold,
        vendorLootGold = s.vendorLootGold,
        pickPocketCoins = s.pickPocketCoins,
        pickPocketLoot = s.pickPocketLoot,
        pickPocketSession = pickPocketSession,
        pickPocketAllCoins = pickPocketAllCoins,
        pickPocketAllLoot = pickPocketAllLoot,
        pickPocketAllTotal = pickPocketAllTotal,
        ahItemsCount = s.ahItemsCount,
        vendorItemsCount = s.vendorItemsCount,
        itemsLooted = s.itemsLooted,
        gph = gph,
        xpGained = s.xpGained,
        xpm = xpm,
        xph = xph,
        ttlSeconds = ttlSeconds,
        isMaxLevel = isMaxLevel,
        honorGained = s.honorGained,
        hph = hph,
        repGained = s.repGained,
        rph = rph,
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

    local zone = (GetRealZoneText and GetRealZoneText()) or (GetZoneText and GetZoneText()) or "Unknown"
    if zone == "" then zone = "Unknown" end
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
    }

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

    local zone = (GetRealZoneText and GetRealZoneText()) or (GetZoneText and GetZoneText()) or "Unknown"
    if zone == "" then zone = "Unknown" end
    local subzone = (GetSubZoneText and GetSubZoneText()) or ""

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
        pickPocketCoins = s.pickPocketCoins,
        pickPocketLoot = s.pickPocketLoot,
        ahItemsCount = s.ahItemsCount,
        vendorItemsCount = s.vendorItemsCount,
        itemsLooted = s.itemsLooted,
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
    }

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
    s.pickPocketCoins = snap.pickPocketCoins or 0
    s.pickPocketLoot = snap.pickPocketLoot or 0
    s.ahItemsCount = snap.ahItemsCount or 0
    s.vendorItemsCount = snap.vendorItemsCount or 0
    s.itemsLooted = snap.itemsLooted or 0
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
    elseif cmd == "pause" or cmd == "resume" then
        self:TogglePause(false)
    elseif cmd == "log" or cmd == "loot" then
        if self.ToggleLootLog then self:ToggleLootLog() end
    elseif cmd == "history" or cmd == "compare" then
        if self.ToggleHistoryFrame then self:ToggleHistoryFrame() end
    elseif cmd == "save" then
        self:SaveCurrentRun(rest ~= "" and rest or nil, false)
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
        if Hourly.InitMinimap then Hourly:InitMinimap() end
        if Hourly.InitSettings then Hourly:InitSettings() end

        Hourly:Print(Hourly:L("LOADED_MSG"))

    elseif event == "PLAYER_LOGOUT" then
        Hourly:SaveActiveSessionSnapshot()
    end
end)
