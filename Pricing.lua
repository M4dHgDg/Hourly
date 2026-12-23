local addonName, Hourly = ...

Hourly.atAuctionHouse = false
Hourly.ahScanInProgress = false

local REPLICATE_COOLDOWN = 910 -- 15 min 10 sec (Blizzard 15-min account throttle)
local CHUNK_SIZE = 450         -- Auctions processed per frame to avoid client freeze
local BIND_ON_PICKUP = 1       -- LE_ITEM_BIND_ON_ACQUIRE

local replicateQueue = nil
local replicateMins = nil
local replicateIndex = 0
local replicateTotal = 0
local passiveUpdatedCount = 0
local passiveNotifyTimer = nil

-- Pending item info requests (when an item drops before client caches it)
local pendingItemCallbacks = {}
local openableCache = {}
local scanTooltip = nil

-- Automatically detect openable containers (clams, strongboxes, lockboxes, bags, pouches)
-- using Blizzard's built-in ITEM_OPENABLE ("<Right Click to Open>") and LOCKED ("Locked") lines.
function Hourly:IsItemOpenable(itemID)
    if not itemID then return false end
    if openableCache[itemID] ~= nil then
        return openableCache[itemID]
    end

    local openableStr = ITEM_OPENABLE or "<Right Click to Open>"
    local lockedStr = LOCKED or "Locked"

    -- Modern WoW (16001 / 12.0+): C_TooltipInfo.GetItemByID
    if C_TooltipInfo and C_TooltipInfo.GetItemByID then
        local ok, data = pcall(C_TooltipInfo.GetItemByID, itemID)
        if ok and data and data.lines and #data.lines > 0 then
            local found = false
            for _, line in ipairs(data.lines) do
                local txt = line.leftText
                if (not self.IsSecret(txt)) and txt then
                    if txt == openableStr or txt == lockedStr then
                        found = true
                        break
                    end
                end
            end
            openableCache[itemID] = found
            return found
        end
    end

    -- Fallback: hidden GameTooltip scan
    if CreateFrame and WorldFrame then
        if not scanTooltip then
            scanTooltip = CreateFrame("GameTooltip", "HourlyScanTooltip", nil, "GameTooltipTemplate")
            scanTooltip:SetOwner(WorldFrame, "ANCHOR_NONE")
        end
        scanTooltip:ClearLines()
        local ok = pcall(scanTooltip.SetItemByID, scanTooltip, itemID)
        if ok then
            local numLines = scanTooltip:NumLines() or 0
            if numLines > 0 then
                local found = false
                for i = 1, numLines do
                    local fs = _G["HourlyScanTooltipTextLeft" .. i]
                    local txt = fs and fs:GetText()
                    if (not self.IsSecret(txt)) and txt then
                        if txt == openableStr or txt == lockedStr then
                            found = true
                            break
                        end
                    end
                end
                openableCache[itemID] = found
                return found
            end
        end
    end

    return false
end

-- ============================================================================
-- Price Database Access & Helpers
-- ============================================================================

function Hourly:RecountAHItems()
    if not self.db or not self.db.prices then return 0 end
    local count = 0
    for _, rec in pairs(self.db.prices) do
        if rec.ah and rec.ah > 0 then
            count = count + 1
        end
    end
    self.db.ahMeta.itemCount = count
    return count
end

function Hourly:SaveItemRecord(itemID, vendorPrice, ahPrice, itemName, itemQuality, isPartialUpdate)
    if self.IsSecret(itemID) then return nil end
    itemID = tonumber(itemID)
    if not itemID or itemID <= 0 then return nil end
    if not self.db or not self.db.prices then return nil end

    local rec = self.db.prices[itemID]
    if not rec then
        rec = {}
        self.db.prices[itemID] = rec
    end

    if itemName and itemName ~= "" then
        rec.name = itemName
    end
    if itemQuality ~= nil then
        rec.quality = itemQuality
    end
    if vendorPrice ~= nil and vendorPrice >= 0 then
        rec.vendor = math.floor(vendorPrice)
    end
    if ahPrice ~= nil and ahPrice > 0 then
        local newPrice = math.floor(ahPrice)
        local nowTs = time()
        -- Partial AH browse/page updates must NOT overwrite a fresh (< 24h) cheaper price with a more expensive page listing!
        if isPartialUpdate and rec.ah and rec.ah > 0 and rec.ahUpdated and (nowTs - rec.ahUpdated) < 86400 and newPrice > rec.ah then
            return rec
        end
        local wasEmpty = not (rec.ah and rec.ah > 0)
        rec.ah = newPrice
        rec.ahUpdated = nowTs
        if wasEmpty then
            self.db.ahMeta.itemCount = (self.db.ahMeta.itemCount or 0) + 1
        end
        self.db.ahMeta.lastAnyUpdate = rec.ahUpdated
    end

    return rec
end

local STALE_AH_DAYS = 7
local STALE_AH_SECONDS = STALE_AH_DAYS * 86400

local function IsAuctionatorPriceFresh(api, itemID, itemLink, usedLink)
    if not (Hourly.db and Hourly.db.settings and Hourly.db.settings.staleAHToVendor) then
        return true
    end
    if usedLink and itemLink and api.GetAuctionAgeByItemLink then
        local ok, age = pcall(api.GetAuctionAgeByItemLink, "Hourly", itemLink)
        if ok then
            return (type(age) == "number" and age <= STALE_AH_DAYS)
        end
    elseif itemID and api.GetAuctionAgeByItemID then
        local ok, age = pcall(api.GetAuctionAgeByItemID, "Hourly", itemID)
        if ok then
            return (type(age) == "number" and age <= STALE_AH_DAYS)
        end
    end
    return true
end

-- Optional fallback to Auctionator / TSM if our own AH DB does not have a price yet
function Hourly:GetExternalAHPrice(itemID, itemLink)
    if not itemID and not itemLink then return 0 end

    if Auctionator and Auctionator.API and Auctionator.API.v1 then
        local api = Auctionator.API.v1
        if itemLink and api.GetAuctionPriceByItemLink then
            local ok, price = pcall(api.GetAuctionPriceByItemLink, "Hourly", itemLink)
            if ok and type(price) == "number" and price > 0 and IsAuctionatorPriceFresh(api, itemID, itemLink, true) then
                return math.floor(price)
            end
        end
        if itemID and api.GetAuctionPriceByItemID then
            local ok, price = pcall(api.GetAuctionPriceByItemID, "Hourly", itemID)
            if ok and type(price) == "number" and price > 0 and IsAuctionatorPriceFresh(api, itemID, itemLink, false) then
                return math.floor(price)
            end
        end
    end

    if TSM_API and TSM_API.GetCustomPriceValue then
        if itemLink and TSM_API.ToItemString then
            local okStr, itemStr = pcall(TSM_API.ToItemString, itemLink)
            if okStr and itemStr then
                local ok, price = pcall(TSM_API.GetCustomPriceValue, "DBMinBuyout", itemStr)
                if ok and type(price) == "number" and price > 0 then
                    return math.floor(price)
                end
            end
        end
        if itemID then
            local ok, price = pcall(TSM_API.GetCustomPriceValue, "DBMinBuyout", "i:" .. tostring(itemID))
            if ok and type(price) == "number" and price > 0 then
                return math.floor(price)
            end
        end
    end

    return 0
end

-- Resolve unit price (copper) and source ("AH", "EXTERNAL", or "VENDOR") for an item.
-- Poor (Gray, quality == 0) and Soulbound/BoP items ALWAYS use Vendor price.
-- Common (White, quality >= 1) and higher tradeable items (herbs, ores, cloth, BoEs)
-- use net AH price (optionally minus 5% AH cut) when higher than Vendor price; otherwise Vendor price.
function Hourly:GetItemPrice(itemID, vendorOverride, qualityOverride, itemNameOverride, bindTypeOverride, itemLink)
    if not itemID then
        return 0, "VENDOR", 0, 0
    end

    local queryKey = itemLink or itemID
    local name, _, quality, _, _, _, _, _, _, _, sellPrice, _, _, bindType = self.GetItemInfoCompat(queryKey)
    if not name and queryKey ~= itemID then
        name, _, quality, _, _, _, _, _, _, _, sellPrice, _, _, bindType = self.GetItemInfoCompat(itemID)
    end
    local vendor = vendorOverride
    if vendor == nil then
        vendor = sellPrice
    end
    local qual = qualityOverride
    if qual == nil then
        qual = quality
    end
    local bType = bindTypeOverride
    if bType == nil then
        bType = bindType
    end
    local resolvedName = itemNameOverride or name

    local rec = self:SaveItemRecord(itemID, vendor, nil, resolvedName, qual)
    vendor = (vendor and vendor > 0) and math.floor(vendor) or ((rec and rec.vendor) or 0)
    qual = qual ~= nil and qual or (rec and rec.quality)

    -- Per-item user overrides (Exclude = 0g, Vendor-Only = Vendor price)
    local override = self.GetItemOverride and self:GetItemOverride(itemID)
    if override == "exclude" then
        return 0, "EXCLUDED", vendor, 0
    elseif override == "vendor" then
        return vendor, "VENDOR", vendor, 0
    end

    local isGray = (qual == 0)
    local isBoP = (bType == BIND_ON_PICKUP)
    if isGray or isBoP then
        return vendor, "VENDOR", vendor, 0
    end

    -- Optional: value BoE Weapons (classID=2) & Armor (classID=4) at Vendor price
    local cfg = self.db and self.db.settings
    if cfg and cfg.boeGearVendor and qual and qual >= 2 then
        local classID = nil
        if C_Item and C_Item.GetItemInfoInstant then
            local okC, _, _, _, _, _, cid = pcall(C_Item.GetItemInfoInstant, itemID)
            if okC then classID = cid end
        elseif GetItemInfoInstant then
            local okC, _, _, _, _, _, cid = pcall(GetItemInfoInstant, itemID)
            if okC then classID = cid end
        end
        if classID == 2 or classID == 4 then
            return vendor, "VENDOR", vendor, 0
        end
    end

    -- Prefer Auctionator / TSM when installed & fresh (exact market/min buyout),
    -- falling back to Hourly's built-in AH cache if no external AH addon has a price.
    local ahRaw = 0
    local ahSource = "AH"
    local ext = self:GetExternalAHPrice(itemID, itemLink)
    if ext > 0 then
        ahRaw = ext
        ahSource = "EXTERNAL"
    else
        ahRaw = (rec and rec.ah) or 0
        if ahRaw > 0 and cfg and cfg.staleAHToVendor and rec and rec.ahUpdated and rec.ahUpdated > 0 then
            if (time() - rec.ahUpdated) > STALE_AH_SECONDS then
                ahRaw = 0
            end
        end
    end

    local ahNet = ahRaw
    if ahRaw > 0 and self.db and self.db.settings and self.db.settings.subtractAHCut then
        ahNet = math.floor(ahRaw * 0.95)
    end

    if ahNet > vendor then
        return ahNet, ahSource, vendor, ahRaw
    end
    return vendor, "VENDOR", vendor, ahRaw
end

-- Asynchronous item info loader (handles uncached items cleanly)
function Hourly:WithItemInfo(itemID, callback, itemLink)
    if not itemID or not callback then return end

    local queryKey = itemLink or itemID
    local name, link, quality, _, _, _, _, _, _, icon, sellPrice, _, _, bindType = self.GetItemInfoCompat(queryKey)
    if not name and queryKey ~= itemID then
        name, link, quality, _, _, _, _, _, _, icon, sellPrice, _, _, bindType = self.GetItemInfoCompat(itemID)
    end
    if name then
        callback(name, link or itemLink, quality, icon, sellPrice or 0, bindType)
        return
    end

    if Item and (Item.CreateFromItemLink or Item.CreateFromItemID) then
        local itemObj = (itemLink and Item.CreateFromItemLink) and Item:CreateFromItemLink(itemLink) or Item:CreateFromItemID(itemID)
        itemObj:ContinueOnItemLoad(function()
            local n, l, q, _, _, _, _, _, _, ic, sp, _, _, bt = self.GetItemInfoCompat(queryKey)
            if not n and queryKey ~= itemID then
                n, l, q, _, _, _, _, _, _, ic, sp, _, _, bt = self.GetItemInfoCompat(itemID)
            end
            callback(n, l or itemLink, q, ic, sp or 0, bt)
        end)
        return
    end

    if not pendingItemCallbacks[itemID] then
        pendingItemCallbacks[itemID] = {}
    end
    table.insert(pendingItemCallbacks[itemID], callback)
    if C_Item and C_Item.RequestLoadItemDataByID then
        C_Item.RequestLoadItemDataByID(itemID)
    end
end

function Hourly:ClearAHCache()
    if not self.db or not self.db.prices then return end
    for itemID, rec in pairs(self.db.prices) do
        rec.ah = nil
        rec.ahUpdated = nil
        if not rec.vendor or rec.vendor <= 0 then
            self.db.prices[itemID] = nil
        end
    end
    self.db.ahMeta.lastFullScan = 0
    self.db.ahMeta.lastAnyUpdate = 0
    self.db.ahMeta.itemCount = 0
    self:Print(self:L("MSG_AH_CLEARED"))
    if self.RefreshSettingsUI then
        self:RefreshSettingsUI()
    end
end

-- ============================================================================
-- Auction House Price Updating (Modern C_AuctionHouse + Legacy Fallback)
-- ============================================================================

local chunkFrame = CreateFrame("Frame")
chunkFrame:Hide()

local function FinishReplicateScan()
    chunkFrame:Hide()
    Hourly.ahScanInProgress = false

    local updated = 0
    if replicateMins then
        for itemID, info in pairs(replicateMins) do
            Hourly:SaveItemRecord(itemID, nil, info.price, info.name, info.quality)
            updated = updated + 1
        end
    end

    replicateMins = nil
    replicateQueue = nil

    if Hourly.db and Hourly.db.ahMeta then
        Hourly.db.ahMeta.lastFullScan = time()
        Hourly.db.ahMeta.lastAnyUpdate = Hourly.db.ahMeta.lastFullScan
    end
    local totalCached = Hourly:RecountAHItems()

    if Hourly.db and Hourly.db.settings.notifyAHScan then
        Hourly:Print(string.format(Hourly:L("MSG_AH_SCAN_DONE"), updated, totalCached))
    end
    if Hourly.RefreshSettingsUI then
        Hourly:RefreshSettingsUI()
    end
end

chunkFrame:SetScript("OnUpdate", function()
    if not C_AuctionHouse or not C_AuctionHouse.GetReplicateItemInfo then
        FinishReplicateScan()
        return
    end

    local stopAt = math.min(replicateIndex + CHUNK_SIZE - 1, replicateTotal - 1)
    for i = replicateIndex, stopAt do
        -- C_AuctionHouse.GetReplicateItemInfo returns 18 values:
        -- 1:name, 3:count, 4:quality, 10:buyoutPrice, 14:owner, 15:ownerFullName, 16:saleStatus, 17:itemID, 18:hasAllInfo
        local itemName, _, count, quality, _, _, _, _, _, buyoutPrice, _, _, _, _, _, saleStatus, itemID = C_AuctionHouse.GetReplicateItemInfo(i)
        -- Require count > 0 and unsold (saleStatus ~= 1) so incomplete/stack rows never inflate unit prices!
        if type(itemID) == "number" and itemID > 0
            and type(buyoutPrice) == "number" and buyoutPrice > 0
            and type(count) == "number" and count > 0
            and saleStatus ~= 1
        then
            local unitPrice = math.floor(buyoutPrice / count)
            if unitPrice > 0 then
                local existing = replicateMins[itemID]
                if not existing or unitPrice < existing.price then
                    replicateMins[itemID] = {
                        price = unitPrice,
                        name = (type(itemName) == "string" and itemName ~= "") and itemName or nil,
                        quality = (type(quality) == "number" and quality >= 0) and quality or nil,
                    }
                end
            end
        end
    end

    replicateIndex = stopAt + 1
    if replicateIndex >= replicateTotal then
        FinishReplicateScan()
    end
end)

local function SchedulePassiveNotify()
    if not Hourly.db or not Hourly.db.settings.notifyAHScan then
        passiveUpdatedCount = 0
        return
    end
    if passiveNotifyTimer and passiveNotifyTimer.Cancel then
        passiveNotifyTimer:Cancel()
    end
    if C_Timer and C_Timer.NewTimer then
        passiveNotifyTimer = C_Timer.NewTimer(3.0, function()
            if passiveUpdatedCount > 0 then
                local total = Hourly.db and Hourly.db.ahMeta and Hourly.db.ahMeta.itemCount or 0
                Hourly:Print(string.format(Hourly:L("MSG_AH_PASSIVE_UPDATE"), total))
                passiveUpdatedCount = 0
            end
            passiveNotifyTimer = nil
        end)
    end
end

local function CaptureBrowseResults()
    if not C_AuctionHouse or not C_AuctionHouse.GetBrowseResults then return end
    local ok, results = pcall(C_AuctionHouse.GetBrowseResults)
    if not ok or type(results) ~= "table" then return end

    local updated = 0
    for _, res in ipairs(results) do
        local itemID = res.itemKey and res.itemKey.itemID
        local minPrice = res.minPrice
        if itemID and minPrice and minPrice > 0 then
            Hourly:SaveItemRecord(itemID, nil, minPrice, nil, nil, true)
            updated = updated + 1
        end
    end
    if updated > 0 then
        passiveUpdatedCount = passiveUpdatedCount + updated
        SchedulePassiveNotify()
    end
end

local function CaptureCommodityResult(itemID)
    if not itemID or not C_AuctionHouse or not C_AuctionHouse.GetCommoditySearchResultInfo then return end
    local num = (C_AuctionHouse.GetNumCommoditySearchResults and C_AuctionHouse.GetNumCommoditySearchResults(itemID)) or 1
    local minUnit = nil
    for idx = 1, math.min(num, 25) do
        local ok, info = pcall(C_AuctionHouse.GetCommoditySearchResultInfo, itemID, idx)
        if ok and info and type(info.unitPrice) == "number" and info.unitPrice > 0 then
            if not minUnit or info.unitPrice < minUnit then
                minUnit = info.unitPrice
            end
        end
    end
    if minUnit and minUnit > 0 then
        Hourly:SaveItemRecord(itemID, nil, minUnit, nil, nil, true)
        passiveUpdatedCount = passiveUpdatedCount + 1
        SchedulePassiveNotify()
    end
end

local function CaptureItemSearchResult(itemKey)
    if not itemKey or not itemKey.itemID or not C_AuctionHouse or not C_AuctionHouse.GetItemSearchResultInfo then return end
    local num = (C_AuctionHouse.GetNumItemSearchResults and C_AuctionHouse.GetNumItemSearchResults(itemKey)) or 1
    local minUnit = nil
    for idx = 1, math.min(num, 25) do
        local ok, info = pcall(C_AuctionHouse.GetItemSearchResultInfo, itemKey, idx)
        if ok and info and type(info.buyoutAmount) == "number" and info.buyoutAmount > 0 then
            local qty = (type(info.quantity) == "number" and info.quantity > 0) and info.quantity or 1
            local unit = math.floor(info.buyoutAmount / qty)
            if unit > 0 and (not minUnit or unit < minUnit) then
                minUnit = unit
            end
        end
    end
    if minUnit and minUnit > 0 then
        Hourly:SaveItemRecord(itemKey.itemID, nil, minUnit, nil, nil, true)
        passiveUpdatedCount = passiveUpdatedCount + 1
        SchedulePassiveNotify()
    end
end

local function CaptureLegacyAuctionPage()
    if not GetNumAuctionItems or not GetAuctionItemInfo then return end
    local numBatch = GetNumAuctionItems("list") or 0
    if numBatch <= 0 then return end

    local pageMins = {}
    for i = 1, numBatch do
        local name, _, count, quality, _, _, _, _, _, buyoutPrice, _, _, _, _, _, saleStatus, itemID = GetAuctionItemInfo("list", i)
        if type(itemID) == "number" and itemID > 0 and type(buyoutPrice) == "number" and buyoutPrice > 0
            and type(count) == "number" and count > 0 and saleStatus ~= 1
        then
            local unitPrice = math.floor(buyoutPrice / count)
            if unitPrice > 0 then
                local existing = pageMins[itemID]
                if not existing or unitPrice < existing.price then
                    pageMins[itemID] = { price = unitPrice, name = name, quality = quality }
                end
            end
        end
    end

    local updated = 0
    for itemID, info in pairs(pageMins) do
        Hourly:SaveItemRecord(itemID, nil, info.price, info.name, info.quality, true)
        updated = updated + 1
    end
    if updated > 0 then
        passiveUpdatedCount = passiveUpdatedCount + updated
        SchedulePassiveNotify()
    end
end

function Hourly:TriggerAHScan(manual)
    if not self.atAuctionHouse then
        if manual then
            self:Print(self:L("MSG_AH_NOT_OPEN"))
        end
        return
    end
    if self.ahScanInProgress then return end

    if C_AuctionHouse and C_AuctionHouse.ReplicateItems then
        local lastScan = (self.db and self.db.ahMeta and self.db.ahMeta.lastFullScan) or 0
        local elapsed = time() - lastScan
        if elapsed < REPLICATE_COOLDOWN then
            if manual then
                local minsLeft = math.ceil((REPLICATE_COOLDOWN - elapsed) / 60)
                self:Print(string.format(self:L("MSG_AH_COOLDOWN"), minsLeft))
            end
            return
        end

        self.ahScanInProgress = true
        replicateQueue = true
        if manual or (self.db and self.db.settings.notifyAHScan) then
            self:Print(self:L("MSG_AH_SCAN_START"))
        end
        local ok = pcall(C_AuctionHouse.ReplicateItems)
        if not ok then
            self.ahScanInProgress = false
            replicateQueue = nil
        end
    elseif C_AuctionHouse and C_AuctionHouse.SendBrowseQuery then
        pcall(C_AuctionHouse.SendBrowseQuery, {
            searchString = "",
            sorts = {},
            filters = {},
        })
    elseif GetNumAuctionItems then
        CaptureLegacyAuctionPage()
    end
end

-- ============================================================================
-- Pricing Event Frame
-- ============================================================================

local function SafeRegister(frame, eventName)
    pcall(frame.RegisterEvent, frame, eventName)
end

function Hourly:InitPricing()
    local f = CreateFrame("Frame")
    SafeRegister(f, "AUCTION_HOUSE_SHOW")
    SafeRegister(f, "AUCTION_HOUSE_CLOSED")
    SafeRegister(f, "REPLICATE_ITEM_LIST_UPDATE")
    SafeRegister(f, "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
    SafeRegister(f, "AUCTION_HOUSE_BROWSE_RESULTS_ADDED")
    SafeRegister(f, "COMMODITY_SEARCH_RESULTS_UPDATED")
    SafeRegister(f, "ITEM_SEARCH_RESULTS_UPDATED")
    SafeRegister(f, "AUCTION_ITEM_LIST_UPDATE")
    SafeRegister(f, "GET_ITEM_INFO_RECEIVED")

    f:SetScript("OnEvent", function(_, event, arg1, arg2)
        if event == "AUCTION_HOUSE_SHOW" then
            Hourly.atAuctionHouse = true
            passiveUpdatedCount = 0
            if Hourly.db and Hourly.db.settings.autoScanAH then
                if C_Timer and C_Timer.After then
                    C_Timer.After(0.4, function()
                        if Hourly.atAuctionHouse then
                            Hourly:TriggerAHScan(false)
                        end
                    end)
                else
                    Hourly:TriggerAHScan(false)
                end
            end

        elseif event == "AUCTION_HOUSE_CLOSED" then
            Hourly.atAuctionHouse = false
            if passiveUpdatedCount > 0 and Hourly.db and Hourly.db.settings.notifyAHScan then
                if passiveNotifyTimer and passiveNotifyTimer.Cancel then
                    passiveNotifyTimer:Cancel()
                    passiveNotifyTimer = nil
                end
                local total = Hourly.db and Hourly.db.ahMeta and Hourly.db.ahMeta.itemCount or 0
                Hourly:Print(string.format(Hourly:L("MSG_AH_PASSIVE_UPDATE"), total))
                passiveUpdatedCount = 0
            end

        elseif event == "REPLICATE_ITEM_LIST_UPDATE" then
            if replicateQueue and C_AuctionHouse and C_AuctionHouse.GetNumReplicateItems then
                replicateQueue = false
                replicateTotal = C_AuctionHouse.GetNumReplicateItems() or 0
                replicateIndex = 0
                replicateMins = {}
                if replicateTotal > 0 then
                    chunkFrame:Show()
                else
                    FinishReplicateScan()
                end
            end

        elseif event == "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED" or event == "AUCTION_HOUSE_BROWSE_RESULTS_ADDED" then
            CaptureBrowseResults()

        elseif event == "COMMODITY_SEARCH_RESULTS_UPDATED" then
            CaptureCommodityResult(arg1)

        elseif event == "ITEM_SEARCH_RESULTS_UPDATED" then
            CaptureItemSearchResult(arg1)

        elseif event == "AUCTION_ITEM_LIST_UPDATE" then
            CaptureLegacyAuctionPage()

        elseif event == "GET_ITEM_INFO_RECEIVED" then
            local itemID, success = arg1, arg2
            if itemID and pendingItemCallbacks[itemID] then
                local cbs = pendingItemCallbacks[itemID]
                pendingItemCallbacks[itemID] = nil
                if success then
                    local n, l, q, _, _, _, _, _, _, ic, sp, _, _, bt = Hourly.GetItemInfoCompat(itemID)
                    for _, cb in ipairs(cbs) do
                        cb(n, l, q, ic, sp or 0, bt)
                    end
                end
            end
        end
    end)

    self:InitTooltipPrices()
    self:InitMobTooltipDropRate()
end

-- ============================================================================
-- Item Tooltip Price Injection (Modern TooltipDataProcessor + Legacy Fallback)
-- ============================================================================

local function AppendHourlyTooltipPrice(tooltip, itemID, itemLink)
    if not tooltip or not Hourly.db or not Hourly.db.settings.showItemTooltipPrices then return end
    if tooltip ~= GameTooltip and tooltip ~= ItemRefTooltip and tooltip ~= ShoppingTooltip1 and tooltip ~= ShoppingTooltip2 then
        return
    end
    if Hourly.IsSecret(itemID) or not itemID then return end

    local _, _, quality, _, _, _, _, _, _, _, sellPrice, _, _, bindType = Hourly.GetItemInfoCompat(itemLink or itemID)
    if quality == nil then
        _, _, quality, _, _, _, _, _, _, _, sellPrice, _, _, bindType = Hourly.GetItemInfoCompat(itemID)
    end

    local rec = Hourly.db.prices and Hourly.db.prices[itemID]
    local vendor = (sellPrice and sellPrice > 0) and math.floor(sellPrice) or ((rec and rec.vendor) or 0)

    local ahRaw = 0
    local ahUpdated = 0
    if quality ~= 0 and bindType ~= BIND_ON_PICKUP then
        local ext = Hourly:GetExternalAHPrice(itemID, itemLink)
        if ext > 0 then
            ahRaw = ext
        else
            ahRaw = (rec and rec.ah) or 0
            ahUpdated = (rec and rec.ahUpdated) or 0
        end
    end

    local override = Hourly.GetItemOverride and Hourly:GetItemOverride(itemID)
    if override == "exclude" then
        tooltip:AddDoubleLine("|cffffd100Hourly|r", "|cffff6655Excluded (0g)|r")
        return
    end

    if vendor <= 0 and ahRaw <= 0 then return end

    local parts = {}
    if override == "vendor" then
        table.insert(parts, "|cffffaa33[Vendor-Only]|r")
    elseif ahRaw > 0 and quality ~= 0 and bindType ~= BIND_ON_PICKUP then
        local ageStr = (ahUpdated and ahUpdated > 0) and (" |cff888888(" .. Hourly:FormatRelativeTime(ahUpdated) .. ")|r") or ""
        table.insert(parts, "|cff55ff55AH:|r " .. Hourly:FormatMoney(ahRaw, true) .. ageStr)
    end
    if vendor > 0 then
        table.insert(parts, "|cffccccccVendor:|r " .. Hourly:FormatMoney(vendor, true))
    end

    if #parts > 0 then
        tooltip:AddDoubleLine("|cffffd100Hourly|r", table.concat(parts, "  |cff555555|| |r"))
    end
end

function Hourly:InitTooltipPrices()
    if self._tooltipPricesInit then return end
    self._tooltipPricesInit = true

    if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType and Enum.TooltipDataType.Item then
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tooltip, data)
            if Hourly.IsSecret(data) or not data then return end
            local itemID = data.id
            local itemLink = data.hyperlink
            if Hourly.IsSecret(itemID) then itemID = nil end
            if Hourly.IsSecret(itemLink) then itemLink = nil end
            if not itemID and itemLink then
                itemID = tonumber(itemLink:match("item:(%d+)"))
            end
            if itemID then
                AppendHourlyTooltipPrice(tooltip, itemID, itemLink)
            end
        end)
    elseif GameTooltip and GameTooltip.HookScript then
        GameTooltip:HookScript("OnTooltipSetItem", function(tooltip)
            if not tooltip.GetItem then return end
            local _, link = tooltip:GetItem()
            if (not Hourly.IsSecret(link)) and link then
                local itemID = tonumber(link:match("item:(%d+)"))
                if itemID then
                    AppendHourlyTooltipPrice(tooltip, itemID, link)
                end
            end
        end)
    end
end

-- ============================================================================
-- Mob Tooltip Pinned Item Drop Rate Estimate (TooltipDataProcessor + Legacy)
-- ============================================================================

local function AppendMobDropTooltip(tooltip, unit)
    if tooltip ~= GameTooltip then return end
    if not Hourly.db or not Hourly.db.settings.showMobTooltipDropRate then return end
    local s = Hourly.db.settings
    local pinID = s.pinnedItemID
    if not pinID or pinID <= 0 then return end

    unit = unit or "mouseover"
    if UnitIsPlayer then
        local okP, isPlayer = pcall(UnitIsPlayer, unit)
        if okP and not Hourly.IsSecret(isPlayer) and isPlayer then return end
    end
    if UnitIsFriend then
        local okF, isFriend = pcall(UnitIsFriend, "player", unit)
        if okF and not Hourly.IsSecret(isFriend) and isFriend then return end
    end

    local mobName = nil
    if tooltip.GetUnit then
        local okU, n = pcall(tooltip.GetUnit, tooltip)
        if okU and (not Hourly.IsSecret(n)) and n and n ~= "" then
            mobName = n
        end
    end
    if not mobName and UnitName then
        local okN, n = pcall(UnitName, unit)
        if okN and (not Hourly.IsSecret(n)) and n and n ~= "" then
            mobName = n
        end
    end
    if not mobName then return end

    local drops, kills, pct, isMobSpecific = Hourly:GetMobDropEstimate(mobName, pinID)
    if not kills or kills <= 0 then return end

    local pinName = (s.pinnedItemName ~= "" and s.pinnedItemName) or ("Item #" .. tostring(pinID))
    local pinIcon = (s.pinnedItemIcon and s.pinnedItemIcon ~= 0) and s.pinnedItemIcon or Hourly.ICON_TEXTURE
    local iconStr = "|T" .. tostring(pinIcon) .. ":13:13:0:0|t "

    if isMobSpecific then
        local pctColor = (pct > 0) and "|cff55ff55" or "|cffaaaaaa"
        tooltip:AddDoubleLine(
            "|cffffd100Hourly|r " .. iconStr .. pinName,
            string.format("%s%.1f%%|r |cffaaaaaa(%d/%d kills)|r", pctColor, pct, drops, kills)
        )
    else
        tooltip:AddDoubleLine(
            "|cffffd100Hourly|r " .. iconStr .. pinName,
            string.format("|cffffd100~%.1f%%|r |cffaaaaaa(session %d/%d)|r", pct, drops, kills)
        )
    end
end

function Hourly:InitMobTooltipDropRate()
    if self._mobTooltipInit then return end
    self._mobTooltipInit = true

    if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType and Enum.TooltipDataType.Unit then
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, function(tooltip, data)
            if not tooltip or Hourly.IsSecret(data) then return end
            local unit = "mouseover"
            if tooltip.GetUnit then
                local ok, _, u = pcall(tooltip.GetUnit, tooltip)
                if ok and (not Hourly.IsSecret(u)) and u then unit = u end
            end
            AppendMobDropTooltip(tooltip, unit)
        end)
    elseif GameTooltip and GameTooltip.HookScript then
        GameTooltip:HookScript("OnTooltipSetUnit", function(tooltip)
            local unit = "mouseover"
            if tooltip.GetUnit then
                local ok, _, u = pcall(tooltip.GetUnit, tooltip)
                if ok and (not Hourly.IsSecret(u)) and u then unit = u end
            end
            AppendMobDropTooltip(tooltip, unit)
        end)
    end
end
