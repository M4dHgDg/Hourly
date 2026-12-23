local addonName, Hourly = ...

local mapCard = nil
local mapToggleBtn = nil
local lastHoveredZone = nil

local CARD_BACKDROP = {
    bgFile = "Interface\\Buttons\\WHITE8x8",
    edgeFile = "Interface\\Buttons\\WHITE8x8",
    tile = false,
    edgeSize = 1,
    insets = { left = 1, right = 1, top = 1, bottom = 1 },
}

local function FindZoneStats(zoneName)
    if not zoneName or zoneName == "" then return nil end
    local targetLow = string.lower(zoneName)
    local zones = Hourly:GetZoneAggregates()
    for _, agg in ipairs(zones) do
        if agg.zone and string.lower(agg.zone) == targetLow then
            return agg
        end
    end
    return nil
end

local function FindPinnedItemZoneRate(zoneName)
    local pinID = Hourly.db and Hourly.db.settings and Hourly.db.settings.pinnedItemID
    if not pinID or pinID <= 0 or not zoneName or zoneName == "" then return nil end
    local targetLow = string.lower(zoneName)
    local list = Hourly:GetItemZoneAggregates(pinID)
    for _, agg in ipairs(list) do
        if agg.zone and string.lower(agg.zone) == targetLow then
            return agg
        end
    end
    return nil
end

local function GetHoveredWorldMapZoneName()
    if not WorldMapFrame or not WorldMapFrame:IsShown() then return nil end
    local mapID = WorldMapFrame.GetMapID and WorldMapFrame:GetMapID()
    if not mapID or Hourly.IsSecret(mapID) then return nil end

    -- Try continent/world subzone under cursor first
    local sc = WorldMapFrame.ScrollContainer
    if sc and sc.IsMouseOver and sc:IsMouseOver() and sc.GetNormalizedCursorPosition and C_Map and C_Map.GetMapInfoAtPosition then
        local okPos, nx, ny = pcall(sc.GetNormalizedCursorPosition, sc)
        if okPos and nx and ny and nx >= 0 and nx <= 1 and ny >= 0 and ny <= 1 then
            local okInfo, info = pcall(C_Map.GetMapInfoAtPosition, mapID, nx, ny)
            if okInfo and info and info.name and not Hourly.IsSecret(info.name) and info.name ~= "" then
                return info.name
            end
        end
    end

    -- Fallback: currently displayed zone map itself
    if C_Map and C_Map.GetMapInfo then
        local okInfo, info = pcall(C_Map.GetMapInfo, mapID)
        if okInfo and info and info.name and not Hourly.IsSecret(info.name) and info.name ~= "" then
            return info.name
        end
    end
    return nil
end

function Hourly:UpdateMapStatsCard(zoneOverride)
    if not mapCard then return end
    if not self.db or not self.db.settings.showMapStats then
        mapCard:Hide()
        return
    end

    local zoneName = zoneOverride or GetHoveredWorldMapZoneName()
    if not zoneName then
        mapCard:Hide()
        lastHoveredZone = nil
        return
    end

    local agg = FindZoneStats(zoneName)
    if not agg then
        mapCard:Hide()
        lastHoveredZone = zoneName
        return
    end

    lastHoveredZone = zoneName
    local lines = {
        "|T" .. tostring(self.ICON_TEXTURE) .. ":13:13:0:0|t |cffffd100Hourly — " .. agg.zone .. "|r",
        string.format("|cffcccccc%d run(s)  |  %s|r", agg.runs or 0, self:FormatElapsed(agg.totalElapsed or 0)),
        string.format("|cffffd100Avg:|r %s/h   |cff55ff55Best:|r %s/h", self:FormatMoney(agg.avgGph or 0, true), self:FormatMoney(agg.bestGph or 0, true)),
    }
    if (agg.avgXph or 0) > 0 then
        table.insert(lines, "|cffb388ffAvg XP/h:|r " .. self:FormatCompactNumber(agg.avgXph))
    end
    local pinAgg = FindPinnedItemZoneRate(agg.zone)
    if pinAgg and (pinAgg.avgPerHour or 0) > 0 then
        local s = self.db.settings
        local pinIcon = (s.pinnedItemIcon and s.pinnedItemIcon ~= 0) and s.pinnedItemIcon or self.ICON_TEXTURE
        local pinName = (s.pinnedItemName ~= "" and s.pinnedItemName) or ("Item #" .. tostring(s.pinnedItemID))
        table.insert(lines, string.format(
            "|T%s:12:12:0:0|t |cff55ff99%s:|r %.1f/h (%d total)",
            tostring(pinIcon), pinName, pinAgg.avgPerHour, pinAgg.totalCount or 0
        ))
    end

    mapCard.text:SetText(table.concat(lines, "\n"))
    local h = 16 + (#lines * 14)
    mapCard:SetHeight(math.max(58, h))
    mapCard:Show()
end

function Hourly:InitMapStats()
    if mapCard or not WorldMapFrame then return end

    local parent = WorldMapFrame.ScrollContainer or WorldMapFrame
    local card = CreateFrame("Frame", "HourlyMapStatsCard", parent, "BackdropTemplate")
    card:SetSize(252, 68)
    card:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT", 10, 10)
    card:SetFrameStrata("HIGH")
    card:SetBackdrop(CARD_BACKDROP)
    card:SetBackdropColor(0.06, 0.06, 0.09, 0.92)
    card:SetBackdropBorderColor(0.75, 0.60, 0.18, 0.90)
    card:Hide()

    local txt = card:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    txt:SetPoint("TOPLEFT", card, "TOPLEFT", 10, -8)
    txt:SetPoint("BOTTOMRIGHT", card, "BOTTOMRIGHT", -10, 8)
    txt:SetJustifyH("LEFT")
    txt:SetJustifyV("TOP")
    card.text = txt

    -- Small toggle button on World Map so users can toggle overlay cleanly
    local btn = CreateFrame("Button", "HourlyMapStatsToggle", parent, "BackdropTemplate")
    btn:SetSize(64, 18)
    btn:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -10, 10)
    btn:SetFrameStrata("HIGH")
    btn:SetBackdrop(CARD_BACKDROP)
    btn.lbl = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    btn.lbl:SetPoint("CENTER", btn, "CENTER", 0, 0)

    local function RefreshToggleStyle()
        local on = Hourly.db and Hourly.db.settings.showMapStats
        if on then
            btn:SetBackdropColor(0.45, 0.34, 0.08, 0.90)
            btn:SetBackdropBorderColor(1.0, 0.82, 0.25, 0.95)
            btn.lbl:SetText("|cffffd100Hourly|r")
        else
            btn:SetBackdropColor(0.10, 0.10, 0.13, 0.80)
            btn:SetBackdropBorderColor(0.35, 0.35, 0.40, 0.75)
            btn.lbl:SetText("|cff888888Hourly|r")
        end
    end

    btn:SetScript("OnClick", function()
        if not Hourly.db then return end
        Hourly.db.settings.showMapStats = not Hourly.db.settings.showMapStats
        RefreshToggleStyle()
        Hourly:UpdateMapStatsCard()
        if Hourly.RefreshSettingsUI then Hourly:RefreshSettingsUI() end
    end)

    local accum = 0
    if WorldMapFrame.HookScript then
        WorldMapFrame:HookScript("OnShow", function()
            RefreshToggleStyle()
            Hourly:UpdateMapStatsCard()
        end)
        WorldMapFrame:HookScript("OnHide", function()
            card:Hide()
            lastHoveredZone = nil
        end)
    end

    local watcher = CreateFrame("Frame", nil, WorldMapFrame)
    watcher:SetScript("OnUpdate", function(_, elapsed)
        if not WorldMapFrame:IsShown() then return end
        accum = accum + elapsed
        if accum >= 0.15 then
            accum = 0
            Hourly:UpdateMapStatsCard()
        end
    end)

    mapCard = card
    mapToggleBtn = btn
    Hourly.mapStatsCard = card
    RefreshToggleStyle()
end
