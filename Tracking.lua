local addonName, Hourly = ...

local atMerchant = false
local atMail = false
local atTrade = false
local atBank = false
local atGuildBank = false
local lastTransferCloseTime = 0

local lastMoney = 0
local lastXP = 0
local lastXPMax = 0
local lastLevel = 0

local honorCurrencyID = nil
local lastHonorCurrency = 0
local lastSessionHonor = 0
local lastChatHonorTime = 0
local lastCurrencyHonorTime = 0

local lastLootActivityTime = 0
local trackedOpenableBagCounts = {}

-- Deleted item tracking (deducts destroyed items from session GPH & Loot Log)
local lastCursorItem = nil
local pendingDeletedItems = {}

-- Money reconciliation (CHAT_MSG_MONEY + PLAYER_MONEY, zero double-counting)
local pendingChatMoneyCredit = 0
local pendingChatMoneyTime = 0
local recentPlayerMoneyDelta = 0
local recentPlayerMoneyTime = 0

-- Rogue Pick Pocket & Junkbox tracking
local PICK_POCKET_SPELL_ID = 921
local lastPickPocketCastTime = 0
local lastPickPocketBoxOpenTime = 0

-- ============================================================================
-- Global String Pattern Builder (Locale-Independent)
-- ============================================================================

local function BuildPattern(globalStr)
    if type(globalStr) ~= "string" or globalStr == "" then
        return nil
    end
    -- Escape Lua pattern magic characters
    local pat = globalStr:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1")
    -- Replace format tokens (standard and positional)
    pat = pat:gsub("%%%%%d+%$s", "(.+)")
    pat = pat:gsub("%%%%%d+%$d", "(%%d+)")
    pat = pat:gsub("%%%%s", "(.+)")
    pat = pat:gsub("%%%%d", "(%%d+)")
    return "^" .. pat .. "$"
end

local lootPatterns = {}
local honorPatterns = {}
local repPatterns = {}

local function InitPatterns()
    lootPatterns = {}
    local lootDefs = {
        { str = LOOT_ITEM_SELF_MULTIPLE, hasCount = true, isPushed = false },
        { str = LOOT_ITEM_PUSHED_SELF_MULTIPLE, hasCount = true, isPushed = true },
        { str = LOOT_ITEM_BONUS_ROLL_SELF_MULTIPLE, hasCount = true, isPushed = false },
        { str = LOOT_ITEM_SELF, hasCount = false, isPushed = false },
        { str = LOOT_ITEM_PUSHED_SELF, hasCount = false, isPushed = true },
        { str = LOOT_ITEM_BONUS_ROLL_SELF, hasCount = false, isPushed = false },
    }
    for _, def in ipairs(lootDefs) do
        local pat = BuildPattern(def.str)
        if pat then
            table.insert(lootPatterns, { pattern = pat, hasCount = def.hasCount, isPushed = def.isPushed })
        end
    end

    -- Fallback English patterns if globals were unavailable
    if #lootPatterns == 0 then
        table.insert(lootPatterns, { pattern = "^You receive loot: (.+)x(%d+)%.$", hasCount = true, isPushed = false })
        table.insert(lootPatterns, { pattern = "^You receive item: (.+)x(%d+)%.$", hasCount = true, isPushed = true })
        table.insert(lootPatterns, { pattern = "^You receive loot: (.+)%.$", hasCount = false, isPushed = false })
        table.insert(lootPatterns, { pattern = "^You receive item: (.+)%.$", hasCount = false, isPushed = true })
    end

    honorPatterns = {}
    local honorGlobals = {
        COMBATLOG_HONORAWARD,
        COMBATLOG_HONORGAIN,
        COMBATLOG_HONORGAIN_NO_RANK,
        COMBATLOG_HONORGAIN_EXACT,
    }
    for _, gStr in ipairs(honorGlobals) do
        local pat = BuildPattern(gStr)
        if pat then
            table.insert(honorPatterns, pat)
        end
    end

    repPatterns = {}
    local repGlobals = {
        FACTION_STANDING_INCREASED,
        FACTION_STANDING_INCREASED_ACH_BONUS,
        FACTION_STANDING_INCREASED_BONUS,
        FACTION_STANDING_INCREASED_ACCOUNT_WIDE,
        FACTION_STANDING_INCREASED_GENERIC,
    }
    for _, gStr in ipairs(repGlobals) do
        local pat = BuildPattern(gStr)
        if pat then
            table.insert(repPatterns, pat)
        end
    end
    if #repPatterns == 0 then
        table.insert(repPatterns, "^Your reputation with (.+) has increased by (%d+)%.$")
    end
end

local function DebugPP(msg)
    if Hourly.debugPP then
        local ts = string.format("%.2f", GetTime())
        local line = "[" .. ts .. "] " .. tostring(msg)
        Hourly:Print("|cfffff468[PP-Debug]|r " .. line)
        if Hourly.db then
            Hourly.db.debugLog = Hourly.db.debugLog or {}
            table.insert(Hourly.db.debugLog, line)
            if #Hourly.db.debugLog > 300 then
                table.remove(Hourly.db.debugLog, 1)
            end
        end
    end
end

local function ParseMoneyFromChat(msg)
    if not msg or Hourly.IsSecret(msg) then return 0 end
    local clean = msg:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    local g = tonumber(clean:match("(%d+)%s*[Gg]old"))
        or tonumber(clean:match("(%d+)%s*|T.-UI%-GoldIcon.-|t"))
        or 0
    local s = tonumber(clean:match("(%d+)%s*[Ss]ilver"))
        or tonumber(clean:match("(%d+)%s*|T.-UI%-SilverIcon.-|t"))
        or 0
    local c = tonumber(clean:match("(%d+)%s*[Cc]opper"))
        or tonumber(clean:match("(%d+)%s*|T.-UI%-CopperIcon.-|t"))
        or 0
    return g * 10000 + s * 100 + c
end

local function IsPickPocketContext()
    local now = GetTime()
    return ((now - lastPickPocketCastTime) <= 3.5) or ((now - lastPickPocketBoxOpenTime) <= 3.5)
end

local function IsPickPocketSpell(spellID)
    if not spellID or Hourly.IsSecret(spellID) then
        return false
    end
    if spellID == PICK_POCKET_SPELL_ID then
        return true
    end
    local name
    if C_Spell and C_Spell.GetSpellInfo then
        local ok, info = pcall(C_Spell.GetSpellInfo, spellID)
        if ok and info then name = info.name end
    elseif GetSpellInfo then
        local ok, n = pcall(GetSpellInfo, spellID)
        if ok then name = n end
    end
    return name and (not Hourly.IsSecret(name)) and string.lower(name) == "pick pocket"
end

local function CheckIfPickPocketContainer(itemID)
    if not itemID then return end
    local stack = Hourly.session and Hourly.session.openables and Hourly.session.openables[itemID]
    if stack and #stack > 0 then
        for i = #stack, 1, -1 do
            if stack[i].fromPickPocket then
                lastPickPocketBoxOpenTime = GetTime()
                DebugPP("Opening tracked PP container #" .. tostring(itemID))
                return
            end
        end
    end
    -- Junkboxes in WoW exclusively come from Rogue Pick Pocket
    local itemName = Hourly.GetItemInfoCompat(itemID)
    if itemName and not Hourly.IsSecret(itemName) and string.lower(itemName):find("junkbox") then
        lastPickPocketBoxOpenTime = GetTime()
        DebugPP("Opening Junkbox: " .. tostring(itemName))
    end
end

-- ============================================================================
-- Baseline Synchronization
-- ============================================================================

local function DetectHonorCurrency()
    if not C_CurrencyInfo or not C_CurrencyInfo.GetCurrencyInfo then
        return nil, 0
    end
    -- Try Retail/Modern Honor (1792) and Classic Honor (392)
    local candidates = { 1792, 392 }
    for _, cid in ipairs(candidates) do
        local ok, info = pcall(C_CurrencyInfo.GetCurrencyInfo, cid)
        if ok and info and info.name and info.name ~= "" then
            return cid, info.quantity or 0
        end
    end
    return nil, 0
end

function Hourly:SyncTrackingBaselines()
    lastMoney = (GetMoney and GetMoney()) or 0
    lastXP = (UnitXP and UnitXP("player")) or 0
    lastXPMax = (UnitXPMax and UnitXPMax("player")) or 0
    lastLevel = (UnitLevel and UnitLevel("player")) or 1

    local cid, qty = DetectHonorCurrency()
    honorCurrencyID = cid
    lastHonorCurrency = qty

    if GetPVPSessionStats then
        local ok, _, sessionHonor = pcall(GetPVPSessionStats)
        if ok and type(sessionHonor) == "number" then
            lastSessionHonor = sessionHonor
        end
    end

    trackedOpenableBagCounts = {}
    lastLootActivityTime = 0
    lastCursorItem = nil
    pendingDeletedItems = {}
    pendingChatMoneyCredit = 0
    pendingChatMoneyTime = 0
    recentPlayerMoneyDelta = 0
    recentPlayerMoneyTime = 0
    lastPickPocketCastTime = 0
    lastPickPocketBoxOpenTime = 0
end

-- ============================================================================
-- Event Handlers
-- ============================================================================

local function IsFrameVisibleSafe(frame)
    if not frame then return false end
    if frame.IsVisible then
        return frame:IsVisible() and true or false
    end
    return frame.IsShown and frame:IsShown() and true or false
end

local function IsTransferWindowOpen()
    if atMerchant or atMail or atTrade or atBank or atGuildBank or Hourly.atAuctionHouse then
        return true
    end
    if IsFrameVisibleSafe(MerchantFrame)
        or IsFrameVisibleSafe(MailFrame)
        or IsFrameVisibleSafe(TradeFrame)
    then
        return true
    end
    return false
end

local function ClearStaleTransferFlags()
    atMerchant = false
    atMail = false
    atTrade = false
    atBank = false
    atGuildBank = false
    Hourly.atAuctionHouse = false
end

local function HandleLootMessage(msg)
    if not msg or Hourly.IsSecret(msg) then return end

    local itemLink, countStr, isPushed
    for _, entry in ipairs(lootPatterns) do
        if entry.hasCount then
            local a, b = msg:match(entry.pattern)
            if a and b then
                -- Handle localized order where count might appear before link
                if a:find("|Hitem:") then
                    itemLink, countStr = a, b
                elseif b:find("|Hitem:") then
                    itemLink, countStr = b, a
                end
                if itemLink then
                    isPushed = entry.isPushed
                    break
                end
            end
        else
            local a = msg:match(entry.pattern)
            if a and a:find("|Hitem:") then
                itemLink = a
                countStr = "1"
                isPushed = entry.isPushed
                break
            end
        end
    end

    if not itemLink then return end

    -- Vendor purchases, bank withdrawals, mail, and trades always fire "You receive item:" (isPushed=true).
    -- Never block real mob/chest/boss drops ("You receive loot:", isPushed=false) even if a bag/AH addon keeps a frame shown!
    if isPushed and (IsTransferWindowOpen() or (GetTime() - lastTransferCloseTime) <= 1.5) then
        return
    end

    local itemID = tonumber(itemLink:match("|Hitem:(%d+):"))
    if not itemID then return end

    local count = tonumber(countStr) or 1
    if count < 1 then count = 1 end

    lastLootActivityTime = GetTime()
    local fromPP = IsPickPocketContext()
    DebugPP("CHAT_MSG_LOOT itemID=" .. tostring(itemID) .. " x" .. tostring(count) .. " | fromPP=" .. tostring(fromPP))

    Hourly:WithItemInfo(itemID, function(name, link, quality, icon, sellPrice, bindType)
        local unitPrice, source = Hourly:GetItemPrice(itemID, sellPrice, quality, name, bindType, link or itemLink)
        Hourly:AddLootedItem(itemID, link or itemLink, count, unitPrice, source, name, icon, quality, fromPP)

        -- If this item is an openable container (clam, strongbox, lockbox, junkbox, satchel),
        -- remember its recorded value so we can auto-deduct it if the player opens it.
        if Hourly.IsItemOpenable and Hourly:IsItemOpenable(itemID) then
            local openables = Hourly.session.openables
            if not openables[itemID] then
                openables[itemID] = {}
            end
            for _ = 1, count do
                table.insert(openables[itemID], {
                    unitPrice = unitPrice,
                    source = source,
                    fromPickPocket = fromPP,
                })
            end
            if trackedOpenableBagCounts[itemID] == nil then
                trackedOpenableBagCounts[itemID] = Hourly.GetItemCountCompat(itemID)
            end
        end
    end, itemLink)
end

local function HandleMoneyChat(msg)
    local totalCopper = ParseMoneyFromChat(msg)
    if totalCopper <= 0 then return end

    local now = GetTime()
    lastLootActivityTime = now

    -- If PLAYER_MONEY already credited this exact loot right before CHAT_MSG_MONEY, skip
    if (now - recentPlayerMoneyTime) <= 1.5 and recentPlayerMoneyDelta >= totalCopper then
        recentPlayerMoneyDelta = recentPlayerMoneyDelta - totalCopper
        DebugPP("CHAT_MSG_MONEY reconciled with PLAYER_MONEY: " .. totalCopper .. "c")
        return
    end

    local fromPP = IsPickPocketContext()
    if (now - pendingChatMoneyTime) > 2.0 then
        pendingChatMoneyCredit = 0
    end
    pendingChatMoneyCredit = pendingChatMoneyCredit + totalCopper
    pendingChatMoneyTime = now

    DebugPP("CHAT_MSG_MONEY +" .. totalCopper .. "c | fromPP=" .. tostring(fromPP))
    Hourly:AddRawGold(totalCopper, fromPP)
end

local function SnapshotCursorItem(fallbackItemID)
    local itemID
    if GetCursorInfo then
        local cType, cID = GetCursorInfo()
        if cType == "item" and cID and not Hourly.IsSecret(cID) then
            itemID = cID
        end
    end
    itemID = itemID or fallbackItemID
    if itemID then
        lastCursorItem = {
            itemID = itemID,
            bagCountBefore = Hourly.GetItemCountCompat(itemID),
            time = GetTime(),
        }
    end
end

local function ProcessPendingDeletedItems()
    local now = GetTime()
    local toClear = {}
    for itemID, info in pairs(pendingDeletedItems) do
        local curCount = Hourly.GetItemCountCompat(itemID)
        if curCount < info.bagCountBefore then
            local removed = info.bagCountBefore - curCount
            Hourly:DeductDeletedItem(itemID, removed)
            if trackedOpenableBagCounts[itemID] ~= nil then
                trackedOpenableBagCounts[itemID] = curCount
            end
            table.insert(toClear, itemID)
        elseif (now - info.time) > 3.0 then
            table.insert(toClear, itemID)
        end
    end
    for _, itemID in ipairs(toClear) do
        pendingDeletedItems[itemID] = nil
    end
end

local function OnDeleteCursorItem()
    if not lastCursorItem or not lastCursorItem.itemID then return end
    local itemID = lastCursorItem.itemID
    local prevCount = lastCursorItem.bagCountBefore or Hourly.GetItemCountCompat(itemID)
    lastCursorItem = nil

    -- If bags already updated synchronously, deduct right away; otherwise wait for BAG_UPDATE_DELAYED
    local curCount = Hourly.GetItemCountCompat(itemID)
    if curCount < prevCount then
        local removed = prevCount - curCount
        Hourly:DeductDeletedItem(itemID, removed)
        if trackedOpenableBagCounts[itemID] ~= nil then
            trackedOpenableBagCounts[itemID] = curCount
        end
    else
        pendingDeletedItems[itemID] = {
            bagCountBefore = prevCount,
            time = GetTime(),
        }
    end
end

local function HandleBagUpdate()
    ProcessPendingDeletedItems()

    local openables = Hourly.session and Hourly.session.openables
    if not openables then return end

    local now = GetTime()
    local isTransferUI = IsTransferWindowOpen()
    local recentLoot = (now - lastLootActivityTime) <= 3.5

    local idsToCheck = {}
    for itemID in pairs(openables) do
        table.insert(idsToCheck, itemID)
    end

    for _, itemID in ipairs(idsToCheck) do
        local curCount = Hourly.GetItemCountCompat(itemID)
        local prevCount = trackedOpenableBagCounts[itemID]
        trackedOpenableBagCounts[itemID] = curCount

        if prevCount and curCount < prevCount then
            local removed = prevCount - curCount
            if (not isTransferUI) and recentLoot then
                Hourly:DeductOpenedContainer(itemID, removed)
                if not openables[itemID] then
                    trackedOpenableBagCounts[itemID] = nil
                end
            end
        end
    end
end

local function HandleMoneyChange()
    if not GetMoney then return end
    local current = GetMoney() or 0
    local delta = current - lastMoney
    lastMoney = current

    if delta <= 0 then return end
    if IsTransferWindowOpen() then return end

    local now = GetTime()
    -- Consume credit already counted by CHAT_MSG_MONEY (avoid double counting)
    if (now - pendingChatMoneyTime) <= 2.0 and pendingChatMoneyCredit > 0 then
        local used = math.min(delta, pendingChatMoneyCredit)
        pendingChatMoneyCredit = pendingChatMoneyCredit - used
        delta = delta - used
    end

    if delta > 0 then
        recentPlayerMoneyDelta = ((now - recentPlayerMoneyTime) <= 1.5 and recentPlayerMoneyDelta or 0) + delta
        recentPlayerMoneyTime = now
        local fromPP = IsPickPocketContext()
        DebugPP("PLAYER_MONEY +" .. delta .. "c | fromPP=" .. tostring(fromPP))
        Hourly:AddRawGold(delta, fromPP)
    end
end

local function HandleItemLockChanged(bag, slot)
    if not bag or not slot then return end
    local itemID
    if C_Container and C_Container.GetContainerItemID then
        local ok, id = pcall(C_Container.GetContainerItemID, bag, slot)
        if ok then itemID = id end
    elseif GetContainerItemID then
        itemID = GetContainerItemID(bag, slot)
    end
    if itemID then
        CheckIfPickPocketContainer(itemID)
    end
end

local function HandleXPChange()
    if not UnitXP or not UnitXPMax or not UnitLevel then return end
    local curXP = UnitXP("player") or 0
    local curMax = UnitXPMax("player") or 0
    local curLevel = UnitLevel("player") or lastLevel

    local delta = 0
    if curLevel > lastLevel then
        delta = math.max(0, lastXPMax - lastXP) + curXP
    elseif curXP > lastXP then
        delta = curXP - lastXP
    end

    lastXP = curXP
    lastXPMax = curMax
    lastLevel = curLevel

    if delta > 0 then
        Hourly:AddXP(delta)
    elseif Hourly.UpdateDisplay then
        Hourly:UpdateDisplay()
    end
end

local function ParseHonorFromChat(msg)
    if not msg or Hourly.IsSecret(msg) then return 0 end

    for _, pat in ipairs(honorPatterns) do
        local captures = { msg:match(pat) }
        if #captures > 0 then
            -- Find the numeric capture (honor points gained)
            for i = #captures, 1, -1 do
                local n = tonumber(captures[i])
                if n and n > 0 then
                    return n
                end
            end
        end
    end

    -- Fallback: extract a number next to honor text or standalone integer
    local num = tonumber(msg:match("(%d+)%s*[Hh]onor")) or tonumber(msg:match("(%d+)"))
    return num or 0
end

local function HandleHonorChat(msg)
    local amount = ParseHonorFromChat(msg)
    if amount and amount > 0 then
        lastChatHonorTime = GetTime()
        Hourly:AddHonor(amount)

        -- Refresh currency/session baselines so they don't double-count this kill
        if honorCurrencyID and C_CurrencyInfo and C_CurrencyInfo.GetCurrencyInfo then
            local ok, info = pcall(C_CurrencyInfo.GetCurrencyInfo, honorCurrencyID)
            if ok and info and info.quantity then
                lastHonorCurrency = info.quantity
            end
        end
        if GetPVPSessionStats then
            local ok, _, sessionHonor = pcall(GetPVPSessionStats)
            if ok and type(sessionHonor) == "number" then
                lastSessionHonor = sessionHonor
            end
        end
    end
end

local function HandleCurrencyUpdate(currencyID)
    if not honorCurrencyID or not C_CurrencyInfo or not C_CurrencyInfo.GetCurrencyInfo then return end
    if currencyID and currencyID ~= honorCurrencyID then return end

    local ok, info = pcall(C_CurrencyInfo.GetCurrencyInfo, honorCurrencyID)
    if not ok or not info or not info.quantity then return end

    local delta = info.quantity - lastHonorCurrency
    lastHonorCurrency = info.quantity

    if delta > 0 and (GetTime() - lastChatHonorTime) > 1.5 then
        lastCurrencyHonorTime = GetTime()
        Hourly:AddHonor(delta)
    end
end

local function HandlePVPSessionUpdate()
    if not GetPVPSessionStats then return end
    local ok, _, sessionHonor = pcall(GetPVPSessionStats)
    if not ok or type(sessionHonor) ~= "number" then return end

    local delta = sessionHonor - lastSessionHonor
    lastSessionHonor = sessionHonor

    local now = GetTime()
    if delta > 0 and (now - lastChatHonorTime) > 1.5 and (now - lastCurrencyHonorTime) > 1.5 then
        Hourly:AddHonor(delta)
    end
end

local function HandleReputationChat(msg)
    if not msg or Hourly.IsSecret(msg) then return end

    local faction, amount
    for _, pat in ipairs(repPatterns) do
        local c1, c2 = msg:match(pat)
        if c1 and c2 then
            local n2 = tonumber(c2)
            local n1 = tonumber(c1)
            if n2 and n2 > 0 then
                faction, amount = c1, n2
                break
            elseif n1 and n1 > 0 then
                faction, amount = c2, n1
                break
            end
        end
    end

    if not amount then
        local fac, num = msg:match("with (.-) has increased by (%d+)")
        if num then
            faction = fac
            amount = tonumber(num)
        end
    end

    if amount and amount > 0 then
        Hourly:AddReputation(faction or "Reputation", amount)
    end
end

local function HandlePlayerFlags(unit)
    if unit and unit ~= "player" then return end
    Hourly:CheckAutoPause()
end

-- ============================================================================
-- Initialization
-- ============================================================================

local function SafeRegister(frame, eventName)
    pcall(frame.RegisterEvent, frame, eventName)
end

function Hourly:InitTracking()
    InitPatterns()
    self:SyncTrackingBaselines()

    local f = CreateFrame("Frame")
    SafeRegister(f, "CHAT_MSG_LOOT")
    SafeRegister(f, "CHAT_MSG_MONEY")
    SafeRegister(f, "LOOT_OPENED")
    SafeRegister(f, "LOOT_READY")
    SafeRegister(f, "LOOT_CLOSED")
    SafeRegister(f, "BAG_UPDATE_DELAYED")
    SafeRegister(f, "ITEM_LOCK_CHANGED")
    SafeRegister(f, "CURSOR_CHANGED")
    if f.RegisterUnitEvent then
        pcall(f.RegisterUnitEvent, f, "UNIT_SPELLCAST_SUCCEEDED", "player")
    else
        SafeRegister(f, "UNIT_SPELLCAST_SUCCEEDED")
    end
    SafeRegister(f, "PLAYER_MONEY")
    SafeRegister(f, "PLAYER_XP_UPDATE")
    SafeRegister(f, "PLAYER_LEVEL_UP")
    SafeRegister(f, "CHAT_MSG_COMBAT_HONOR_GAIN")
    SafeRegister(f, "CHAT_MSG_COMBAT_FACTION_CHANGE")
    SafeRegister(f, "CURRENCY_DISPLAY_UPDATE")
    SafeRegister(f, "PLAYER_PVP_KILLS_CHANGED")
    SafeRegister(f, "UPDATE_BATTLEFIELD_SCORE")
    SafeRegister(f, "PLAYER_FLAGS_CHANGED")
    SafeRegister(f, "PLAYER_REGEN_DISABLED")
    SafeRegister(f, "ZONE_CHANGED_NEW_AREA")
    SafeRegister(f, "ZONE_CHANGED")
    SafeRegister(f, "PLAYER_ENTERING_WORLD")

    SafeRegister(f, "MERCHANT_SHOW")
    SafeRegister(f, "MERCHANT_CLOSED")
    SafeRegister(f, "MAIL_SHOW")
    SafeRegister(f, "MAIL_CLOSED")
    SafeRegister(f, "TRADE_SHOW")
    SafeRegister(f, "TRADE_CLOSED")
    SafeRegister(f, "BANKFRAME_OPENED")
    SafeRegister(f, "BANKFRAME_CLOSED")
    SafeRegister(f, "GUILDBANKFRAME_OPENED")
    SafeRegister(f, "GUILDBANKFRAME_CLOSED")

    -- Detect right-clicking a Pick Pocketed Junkbox & deleting items from cursor
    if hooksecurefunc then
        local function OnUseContainerItem(bag, slot)
            HandleItemLockChanged(bag, slot)
        end
        local function OnPickupContainerItem(bag, slot)
            local itemID
            if C_Container and C_Container.GetContainerItemID then
                local ok, id = pcall(C_Container.GetContainerItemID, bag, slot)
                if ok then itemID = id end
            elseif GetContainerItemID then
                itemID = GetContainerItemID(bag, slot)
            end
            SnapshotCursorItem(itemID)
        end

        if C_Container and C_Container.UseContainerItem then
            pcall(hooksecurefunc, C_Container, "UseContainerItem", OnUseContainerItem)
        elseif UseContainerItem then
            pcall(hooksecurefunc, "UseContainerItem", OnUseContainerItem)
        end
        if C_Container and C_Container.PickupContainerItem then
            pcall(hooksecurefunc, C_Container, "PickupContainerItem", OnPickupContainerItem)
        elseif PickupContainerItem then
            pcall(hooksecurefunc, "PickupContainerItem", OnPickupContainerItem)
        end
        if DeleteCursorItem then
            pcall(hooksecurefunc, "DeleteCursorItem", OnDeleteCursorItem)
        end
    end

    f:SetScript("OnEvent", function(_, event, arg1, arg2, arg3)
        if event == "CHAT_MSG_LOOT" then
            HandleLootMessage(arg1)
        elseif event == "CHAT_MSG_MONEY" then
            HandleMoneyChat(arg1)
        elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
            if Hourly.debugPP then
                local sec3 = Hourly.IsSecret(arg3)
                DebugPP("SPELLCAST_SUCCEEDED unit=" .. tostring(arg1) .. " arg2=" .. tostring(arg2) .. " arg3=" .. (sec3 and "<SECRET>" or tostring(arg3)))
            end
            if arg1 == "player" and IsPickPocketSpell(arg3) then
                lastPickPocketCastTime = GetTime()
                Hourly:MarkActivity()
                DebugPP("Pick Pocket MATCHED! spellID=" .. tostring(arg3))
            end
        elseif event == "ITEM_LOCK_CHANGED" then
            HandleItemLockChanged(arg1, arg2)
        elseif event == "CURSOR_CHANGED" then
            SnapshotCursorItem(nil)
        elseif event == "LOOT_OPENED" or event == "LOOT_READY" or event == "LOOT_CLOSED" then
            lastLootActivityTime = GetTime()
            if Hourly.debugPP then
                local numLoot = GetNumLootItems and GetNumLootItems() or 0
                DebugPP(event .. " numLoot=" .. tostring(numLoot) .. " | isPP=" .. tostring(IsPickPocketContext()))
            end
        elseif event == "BAG_UPDATE_DELAYED" then
            HandleBagUpdate()
        elseif event == "PLAYER_MONEY" then
            HandleMoneyChange()
        elseif event == "PLAYER_XP_UPDATE" or event == "PLAYER_LEVEL_UP" then
            HandleXPChange()
        elseif event == "CHAT_MSG_COMBAT_HONOR_GAIN" then
            HandleHonorChat(arg1)
        elseif event == "CHAT_MSG_COMBAT_FACTION_CHANGE" then
            HandleReputationChat(arg1)
        elseif event == "CURRENCY_DISPLAY_UPDATE" then
            HandleCurrencyUpdate(arg1)
        elseif event == "PLAYER_PVP_KILLS_CHANGED" or event == "UPDATE_BATTLEFIELD_SCORE" then
            HandlePVPSessionUpdate()
        elseif event == "PLAYER_FLAGS_CHANGED" then
            HandlePlayerFlags(arg1)
        elseif event == "ZONE_CHANGED_NEW_AREA" or event == "ZONE_CHANGED" then
            if event == "ZONE_CHANGED_NEW_AREA" then
                ClearStaleTransferFlags()
            end
            Hourly:CheckAutoPause()
        elseif event == "PLAYER_ENTERING_WORLD" then
            ClearStaleTransferFlags()
            if lastMoney == 0 and GetMoney then
                lastMoney = GetMoney() or 0
            end
            Hourly:CheckAutoPause()
        elseif event == "PLAYER_REGEN_DISABLED" then
            ClearStaleTransferFlags()
            Hourly:MarkActivity()
        elseif event == "MERCHANT_SHOW" then
            atMerchant = true
        elseif event == "MERCHANT_CLOSED" then
            atMerchant = false
            lastTransferCloseTime = GetTime()
            lastMoney = (GetMoney and GetMoney()) or lastMoney
        elseif event == "MAIL_SHOW" then
            atMail = true
        elseif event == "MAIL_CLOSED" then
            atMail = false
            lastTransferCloseTime = GetTime()
            lastMoney = (GetMoney and GetMoney()) or lastMoney
        elseif event == "TRADE_SHOW" then
            atTrade = true
        elseif event == "TRADE_CLOSED" then
            atTrade = false
            lastTransferCloseTime = GetTime()
            lastMoney = (GetMoney and GetMoney()) or lastMoney
        elseif event == "BANKFRAME_OPENED" then
            atBank = true
        elseif event == "BANKFRAME_CLOSED" then
            atBank = false
            lastTransferCloseTime = GetTime()
            lastMoney = (GetMoney and GetMoney()) or lastMoney
        elseif event == "GUILDBANKFRAME_OPENED" then
            atGuildBank = true
        elseif event == "GUILDBANKFRAME_CLOSED" then
            atGuildBank = false
            lastTransferCloseTime = GetTime()
            lastMoney = (GetMoney and GetMoney()) or lastMoney
        end
    end)
end
