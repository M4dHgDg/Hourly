local addonName, Hourly = ...

local historyFrame = nil
local activeTab = "runs" -- "runs" | "zones"
local selectedRunIDs = {}
local runRows = {}
local zoneRows = {}

local PANEL_BACKDROP = {
    bgFile = "Interface\\Buttons\\WHITE8x8",
    edgeFile = "Interface\\Buttons\\WHITE8x8",
    tile = false,
    edgeSize = 1,
    insets = { left = 1, right = 1, top = 1, bottom = 1 },
}

local function StyleTabBtn(btn, active)
    if active then
        btn:SetBackdropColor(0.55, 0.42, 0.10, 0.92)
        btn:SetBackdropBorderColor(1.0, 0.82, 0.25, 1.0)
        btn.label:SetTextColor(1, 1, 1)
    else
        btn:SetBackdropColor(0.12, 0.12, 0.15, 0.85)
        btn:SetBackdropBorderColor(0.35, 0.35, 0.40, 0.8)
        btn.label:SetTextColor(0.75, 0.75, 0.78)
    end
end

local function CreateTabBtn(parent, width, onClick)
    local btn = CreateFrame("Button", nil, parent, "BackdropTemplate")
    btn:SetSize(width, 22)
    btn:SetBackdrop(PANEL_BACKDROP)

    local lbl = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    lbl:SetPoint("CENTER", btn, "CENTER", 0, 0)
    btn.label = lbl

    btn:SetScript("OnClick", onClick)
    return btn
end

local function UpdateHistoryLayout(f)
    if not f or not f.content then return end
    local w = f:GetWidth() or 580
    local contentW = math.max(440, math.floor(w - 44))
    f.content:SetWidth(contentW)
    for _, row in ipairs(runRows) do
        row:SetWidth(contentW - 4)
    end
    for _, row in ipairs(zoneRows) do
        row:SetWidth(contentW - 4)
    end
end

local function ShowRunTooltip(owner, run)
    if not GameTooltip or not run then return end
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:ClearLines()

    local title = run.zone or "Unknown"
    if run.subzone and run.subzone ~= "" and run.subzone ~= run.zone then
        title = title .. " (" .. run.subzone .. ")"
    end
    GameTooltip:AddDoubleLine("|cffffd100" .. title .. "|r", "|cff888888" .. (run.dateStr or "") .. "|r")
    GameTooltip:AddLine(" ")
    GameTooltip:AddDoubleLine("|cffcccccc" .. Hourly:L("SESSION_TIME") .. ":|r", Hourly:FormatElapsed(run.elapsed))
    GameTooltip:AddDoubleLine("|cffffd100" .. Hourly:L("LABEL_GPH") .. ":|r", Hourly:FormatMoney(run.gph, false))
    GameTooltip:AddDoubleLine("|cffcccccc" .. Hourly:L("TOTAL_GOLD") .. ":|r", Hourly:FormatMoney(run.totalGold, false))
    GameTooltip:AddDoubleLine("  |cff55ff55" .. Hourly:L("AH_LOOT_VALUE") .. ":|r", Hourly:FormatMoney(run.ahLootGold or 0, false))
    GameTooltip:AddDoubleLine("  |cffaaaaaa" .. Hourly:L("VENDOR_LOOT_VALUE") .. ":|r", Hourly:FormatMoney(run.vendorLootGold or 0, false))
    GameTooltip:AddDoubleLine("  |cffaaaaaa" .. Hourly:L("RAW_GOLD") .. ":|r", Hourly:FormatMoney(run.rawGold or 0, false))
    if (run.pickPocketTotal or 0) > 0 then
        GameTooltip:AddDoubleLine(
            "  |cfffff468" .. Hourly:L("PICKPOCKET_GOLD") .. ":|r",
            Hourly:FormatMoney(run.pickPocketTotal, false)
        )
    end

    if (run.xpGained or 0) > 0 then
        GameTooltip:AddLine(" ")
        GameTooltip:AddDoubleLine("|cffb388ff" .. Hourly:L("LABEL_XPH") .. ":|r", Hourly:FormatCompactNumber(run.xph or 0))
    end
    if (run.honorGained or 0) > 0 then
        GameTooltip:AddDoubleLine("|cffff6666" .. Hourly:L("LABEL_HPH") .. ":|r", Hourly:FormatCompactNumber(run.hph or 0))
    end
    if (run.repGained or 0) > 0 then
        GameTooltip:AddDoubleLine("|cff33ccff" .. Hourly:L("LABEL_RPH") .. ":|r", Hourly:FormatCompactNumber(run.rph or 0))
    end

    if run.topDrops and #run.topDrops > 0 then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("|cffffd100" .. Hourly:L("TOP_DROPS") .. ":|r")
        for _, d in ipairs(run.topDrops) do
            local qty = (d.count and d.count > 1) and (" x" .. d.count) or ""
            GameTooltip:AddDoubleLine("  " .. (d.link or d.name) .. qty, Hourly:FormatMoney(d.totalValue, true))
        end
    end

    GameTooltip:Show()
end

local function ShowZoneTooltip(owner, agg)
    if not GameTooltip or not agg then return end
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:ClearLines()
    GameTooltip:AddDoubleLine("|cffffd100" .. agg.zone .. "|r", "|cff888888" .. agg.runs .. " " .. Hourly:L("COL_RUNS") .. "|r")
    GameTooltip:AddLine(" ")
    GameTooltip:AddDoubleLine("|cffccccccTotal Time:|r", Hourly:FormatElapsed(agg.totalElapsed))
    GameTooltip:AddDoubleLine("|cffffd100" .. Hourly:L("COL_AVG_GPH") .. ":|r", Hourly:FormatMoney(agg.avgGph, false))
    GameTooltip:AddDoubleLine("|cff55ff55" .. Hourly:L("COL_BEST_GPH") .. ":|r", Hourly:FormatMoney(agg.bestGph, false))
    GameTooltip:AddDoubleLine("|cffccccccTotal Gold:|r", Hourly:FormatMoney(agg.totalGold, false))
    if (agg.totalXP or 0) > 0 then
        GameTooltip:AddDoubleLine("|cffb388ff" .. Hourly:L("COL_AVG_XPH") .. ":|r", Hourly:FormatCompactNumber(agg.avgXph))
    end
    if (agg.totalHonor or 0) > 0 then
        GameTooltip:AddDoubleLine("|cffff6666Avg Honor/h:|r", Hourly:FormatCompactNumber(agg.avgHph))
    end
    if (agg.totalRep or 0) > 0 then
        GameTooltip:AddDoubleLine("|cff33ccffAvg Rep/h:|r", Hourly:FormatCompactNumber(agg.avgRph))
    end
    GameTooltip:Show()
end

local function RefreshComparisonPanel(f)
    local history = (Hourly.db and Hourly.db.history) or {}
    local selected = {}
    for _, run in ipairs(history) do
        if selectedRunIDs[run.id] then
            table.insert(selected, run)
        end
    end

    if #selected == 0 then
        f.compareText:SetText("|cff888888" .. Hourly:L("COMPARE_HINT") .. "|r")
        f.clearSelBtn:Hide()
        f.resumeBtn:Hide()
        f.combineBtn:Hide()
        return
    end

    if #selected == 1 then
        local r = selected[1]
        local summary = string.format(
            "|cffffd100%s|r (%s)  |cff666666|| |r%s/h  |cff666666|| |rTotal: %s",
            r.zone or "Unknown", Hourly:FormatElapsed(r.elapsed), Hourly:FormatMoney(r.gph, true), Hourly:FormatMoney(r.totalGold, true)
        )
        f.compareText:SetText(summary .. "\n|cff888888" .. Hourly:L("COMPARE_HINT") .. "|r")
        f.resumeBtn:Show()
        f.combineBtn:Hide()
        f.clearSelBtn:Show()
        return
    end

    -- 2+ runs selected: compute Combined totals + ranked comparison
    local totElapsed, totGold, totXP, totHonor, totRep = 0, 0, 0, 0, 0
    for _, r in ipairs(selected) do
        totElapsed = totElapsed + math.max(1, r.elapsed or 0)
        totGold = totGold + (r.totalGold or 0)
        totXP = totXP + (r.xpGained or 0)
        totHonor = totHonor + (r.honorGained or 0)
        totRep = totRep + (r.repGained or 0)
    end
    local combGph = (totGold / math.max(1, totElapsed)) * 3600
    local combExtras = {}
    if totXP > 0 then
        table.insert(combExtras, "|cffb388ff" .. Hourly:FormatCompactNumber((totXP / math.max(1, totElapsed)) * 3600) .. " XP/h|r")
    end
    if totHonor > 0 then
        table.insert(combExtras, "|cffff6666" .. Hourly:FormatCompactNumber((totHonor / math.max(1, totElapsed)) * 3600) .. " Honor/h|r")
    end
    if totRep > 0 then
        table.insert(combExtras, "|cff33ccff" .. Hourly:FormatCompactNumber((totRep / math.max(1, totElapsed)) * 3600) .. " Rep/h|r")
    end
    local combExtraStr = #combExtras > 0 and ("  |cff666666|| |r" .. table.concat(combExtras, " ")) or ""

    table.sort(selected, function(a, b)
        return (a.gph or 0) > (b.gph or 0)
    end)

    local lines = {}
    table.insert(lines, string.format(
        "|cffffd100[%s %d]|r %s  |cff666666|| |r%s  |cff666666|| |r%s/h%s",
        Hourly:L("COMPARE_COMBINED"), #selected, Hourly:FormatElapsed(totElapsed), Hourly:FormatMoney(totGold, true), Hourly:FormatMoney(combGph, true), combExtraStr
    ))

    local best = selected[1]
    local maxShown = math.min(#selected, 3)
    for i = 1, maxShown do
        local r = selected[i]
        if i == 1 then
            local baseline = selected[2]
            local diffGph = (best.gph or 0) - (baseline.gph or 0)
            local pctStr = ""
            if (baseline.gph or 0) > 0 then
                local pct = (diffGph / baseline.gph) * 100
                pctStr = string.format(" |cff55ff55(+%.0f%%)|r", pct)
            end
            table.insert(lines, string.format(
                "|cff55ff55#1 [%s]|r %s (%s): %s/h%s",
                Hourly:L("COMPARE_BEST"), r.zone, Hourly:FormatElapsed(r.elapsed), Hourly:FormatMoney(r.gph, true), pctStr
            ))
        else
            local diffGph = (r.gph or 0) - (best.gph or 0)
            table.insert(lines, string.format(
                "|cffcccccc#%d|r %s (%s): %s/h |cffff7777(%s/h)|r",
                i, r.zone, Hourly:FormatElapsed(r.elapsed), Hourly:FormatMoney(r.gph, true), Hourly:FormatMoney(diffGph, true)
            ))
        end
    end

    f.compareText:SetText(table.concat(lines, "\n"))
    f.resumeBtn:Hide()
    f.combineBtn:Show()
    f.clearSelBtn:Show()
end

local function CreateHistoryFrame()
    if historyFrame then return historyFrame end

    local s = Hourly.db.settings
    local f = CreateFrame("Frame", "HourlyHistoryFrame", UIParent, "BackdropTemplate")
    f:SetSize(s.historyWidth or 580, s.historyHeight or 450)

    local pt = s.historyPoint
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
        f:SetResizeBounds(480, 340, 900, 760)
    elseif f.SetMinResize then
        f:SetMinResize(480, 340)
        if f.SetMaxResize then f:SetMaxResize(900, 760) end
    end
    f:EnableMouse(true)
    f:SetClampedToScreen(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", function(selfFrame)
        selfFrame:StopMovingOrSizing()
        local point, _, relPoint, x, y = selfFrame:GetPoint()
        Hourly.db.settings.historyPoint = { point, "UIParent", relPoint, math.floor(x + 0.5), math.floor(y + 0.5) }
    end)
    f:SetScript("OnSizeChanged", function(selfFrame)
        UpdateHistoryLayout(selfFrame)
    end)

    f:SetBackdrop(PANEL_BACKDROP)
    f:SetBackdropColor(0.07, 0.07, 0.09, 0.95)
    f:SetBackdropBorderColor(0.75, 0.60, 0.18, 0.95)
    f:Hide()

    if UISpecialFrames then
        table.insert(UISpecialFrames, "HourlyHistoryFrame")
    end

    -- Header
    local icon = f:CreateTexture(nil, "ARTWORK")
    icon:SetSize(18, 18)
    icon:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -10)
    icon:SetTexture(Hourly.ICON_TEXTURE)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    f.titleText = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    f.titleText:SetPoint("LEFT", icon, "RIGHT", 6, 0)

    local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    closeBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -2, -2)

    -- Tabs + Save/Clear buttons
    f.tabRuns = CreateTabBtn(f, 110, function()
        activeTab = "runs"
        Hourly:RefreshHistoryUI()
    end)
    f.tabRuns:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -34)

    f.tabZones = CreateTabBtn(f, 118, function()
        activeTab = "zones"
        Hourly:RefreshHistoryUI()
    end)
    f.tabZones:SetPoint("LEFT", f.tabRuns, "RIGHT", 6, 0)

    f.clearAllBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    f.clearAllBtn:SetSize(74, 21)
    f.clearAllBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -12, -34)
    f.clearAllBtn:SetScript("OnClick", function()
        selectedRunIDs = {}
        Hourly:ClearHistory()
    end)

    f.saveBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    f.saveBtn:SetSize(84, 21)
    f.saveBtn:SetPoint("RIGHT", f.clearAllBtn, "LEFT", -6, 0)
    f.saveBtn:SetScript("OnClick", function()
        Hourly:SaveCurrentRun(nil, false)
    end)

    -- Column header container
    local hdrY = -64
    f.hdrRuns = CreateFrame("Frame", nil, f)
    f.hdrRuns:SetPoint("TOPLEFT", f, "TOPLEFT", 12, hdrY)
    f.hdrRuns:SetPoint("TOPRIGHT", f, "TOPRIGHT", -30, hdrY)
    f.hdrRuns:SetHeight(16)

    local rDate = f.hdrRuns:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    rDate:SetPoint("LEFT", f.hdrRuns, "LEFT", 24, 0)
    rDate:SetText(Hourly:L("COL_DATE"))

    local rZone = f.hdrRuns:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    rZone:SetPoint("LEFT", f.hdrRuns, "LEFT", 120, 0)
    rZone:SetText(Hourly:L("COL_ZONE"))

    local rXph = f.hdrRuns:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    rXph:SetPoint("RIGHT", f.hdrRuns, "RIGHT", -24, 0)
    rXph:SetText("XP/h")

    local rGph = f.hdrRuns:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    rGph:SetPoint("RIGHT", f.hdrRuns, "RIGHT", -90, 0)
    rGph:SetText(Hourly:L("COL_GPH"))

    local rTime = f.hdrRuns:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    rTime:SetPoint("RIGHT", f.hdrRuns, "RIGHT", -180, 0)
    rTime:SetText(Hourly:L("COL_TIME"))

    f.hdrZones = CreateFrame("Frame", nil, f)
    f.hdrZones:SetPoint("TOPLEFT", f, "TOPLEFT", 12, hdrY)
    f.hdrZones:SetPoint("TOPRIGHT", f, "TOPRIGHT", -30, hdrY)
    f.hdrZones:SetHeight(16)
    f.hdrZones:Hide()

    local zZone = f.hdrZones:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    zZone:SetPoint("LEFT", f.hdrZones, "LEFT", 6, 0)
    zZone:SetText(Hourly:L("COL_ZONE"))

    local zXph = f.hdrZones:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    zXph:SetPoint("RIGHT", f.hdrZones, "RIGHT", -6, 0)
    zXph:SetText(Hourly:L("COL_AVG_XPH"))

    local zBest = f.hdrZones:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    zBest:SetPoint("RIGHT", f.hdrZones, "RIGHT", -78, 0)
    zBest:SetText(Hourly:L("COL_BEST_GPH"))

    local zAvg = f.hdrZones:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    zAvg:SetPoint("RIGHT", f.hdrZones, "RIGHT", -168, 0)
    zAvg:SetText(Hourly:L("COL_AVG_GPH"))

    local zRuns = f.hdrZones:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    zRuns:SetPoint("RIGHT", f.hdrZones, "RIGHT", -258, 0)
    zRuns:SetText(Hourly:L("COL_RUNS"))

    local divider = f:CreateTexture(nil, "ARTWORK")
    divider:SetHeight(1)
    divider:SetPoint("TOPLEFT", f, "TOPLEFT", 10, hdrY - 16)
    divider:SetPoint("TOPRIGHT", f, "TOPRIGHT", -10, hdrY - 16)
    divider:SetColorTexture(0.6, 0.5, 0.2, 0.45)

    -- ScrollFrame
    local scrollFrame = CreateFrame("ScrollFrame", "HourlyHistoryScroll", f, "UIPanelScrollFrameTemplate")
    scrollFrame:SetPoint("TOPLEFT", f, "TOPLEFT", 10, hdrY - 20)
    scrollFrame:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -30, 120)

    local content = CreateFrame("Frame", nil, scrollFrame)
    content:SetSize(math.max(440, (s.historyWidth or 580) - 44), 1)
    scrollFrame:SetScrollChild(content)
    f.content = content

    f.emptyText = f:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    f.emptyText:SetPoint("CENTER", scrollFrame, "CENTER", 0, 0)

    -- Bottom Comparison / Combine / Resume Panel
    local cmpPanel = CreateFrame("Frame", nil, f, "BackdropTemplate")
    cmpPanel:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 10, 12)
    cmpPanel:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -22, 12)
    cmpPanel:SetHeight(100)
    cmpPanel:SetBackdrop(PANEL_BACKDROP)
    cmpPanel:SetBackdropColor(0.05, 0.05, 0.07, 0.92)
    cmpPanel:SetBackdropBorderColor(0.55, 0.45, 0.16, 0.7)

    f.compareHeader = cmpPanel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    f.compareHeader:SetPoint("TOPLEFT", cmpPanel, "TOPLEFT", 8, -6)
    f.compareHeader:SetTextColor(1.0, 0.82, 0.20)

    f.clearSelBtn = CreateFrame("Button", nil, cmpPanel, "UIPanelButtonTemplate")
    f.clearSelBtn:SetSize(56, 18)
    f.clearSelBtn:SetPoint("TOPRIGHT", cmpPanel, "TOPRIGHT", -6, -4)
    f.clearSelBtn:SetScript("OnClick", function()
        selectedRunIDs = {}
        Hourly:RefreshHistoryUI()
    end)
    f.clearSelBtn:Hide()

    f.resumeBtn = CreateFrame("Button", nil, cmpPanel, "UIPanelButtonTemplate")
    f.resumeBtn:SetSize(96, 18)
    f.resumeBtn:SetPoint("RIGHT", f.clearSelBtn, "LEFT", -4, 0)
    f.resumeBtn:SetScript("OnClick", function()
        for runID in pairs(selectedRunIDs) do
            Hourly:ResumeHistoryRun(runID)
            break
        end
    end)
    f.resumeBtn:Hide()

    f.combineBtn = CreateFrame("Button", nil, cmpPanel, "UIPanelButtonTemplate")
    f.combineBtn:SetSize(104, 18)
    f.combineBtn:SetPoint("RIGHT", f.clearSelBtn, "LEFT", -4, 0)
    f.combineBtn:SetScript("OnClick", function()
        local history = (Hourly.db and Hourly.db.history) or {}
        local sel = {}
        for _, run in ipairs(history) do
            if selectedRunIDs[run.id] then table.insert(sel, run) end
        end
        if #sel >= 2 then
            Hourly:CombineHistoryRuns(sel)
            selectedRunIDs = {}
            Hourly:RefreshHistoryUI()
        end
    end)
    f.combineBtn:Hide()

    f.compareText = cmpPanel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.compareText:SetPoint("TOPLEFT", f.compareHeader, "BOTTOMLEFT", 0, -4)
    f.compareText:SetPoint("BOTTOMRIGHT", cmpPanel, "BOTTOMRIGHT", -8, 6)
    f.compareText:SetJustifyH("LEFT")
    f.compareText:SetJustifyV("TOP")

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
        Hourly.db.settings.historyWidth = math.floor(f:GetWidth() + 0.5)
        Hourly.db.settings.historyHeight = math.floor(f:GetHeight() + 0.5)
        UpdateHistoryLayout(f)
    end)
    f.resizeBtn = resizeBtn

    historyFrame = f
    Hourly.historyFrame = f
    return f
end

function Hourly:RefreshHistoryUI()
    if not historyFrame or not historyFrame:IsShown() then return end

    historyFrame.titleText:SetText("|cffffd100" .. self:L("HISTORY_TITLE") .. "|r")
    historyFrame.tabRuns.label:SetText(self:L("TAB_SAVED_RUNS"))
    historyFrame.tabZones.label:SetText(self:L("TAB_BY_ZONE"))
    historyFrame.saveBtn:SetText(self:L("BTN_SAVE_RUN"))
    historyFrame.clearAllBtn:SetText(self:L("BTN_CLEAR_HIST"))
    historyFrame.compareHeader:SetText(self:L("COMPARE_HEADER"))
    historyFrame.clearSelBtn:SetText(self:L("BTN_CLEAR_SEL"))
    historyFrame.resumeBtn:SetText(self:L("BTN_RESUME_RUN"))
    historyFrame.combineBtn:SetText(self:L("BTN_SAVE_COMBINED"))
    historyFrame.emptyText:SetText(self:L("NO_HISTORY_YET"))

    StyleTabBtn(historyFrame.tabRuns, activeTab == "runs")
    StyleTabBtn(historyFrame.tabZones, activeTab == "zones")

    local content = historyFrame.content
    local rowWidth = math.max(436, (content:GetWidth() or 536) - 4)
    local rowHeight = 22

    if activeTab == "runs" then
        historyFrame.hdrRuns:Show()
        historyFrame.hdrZones:Hide()
        for _, r in ipairs(zoneRows) do r:Hide() end

        local history = (self.db and self.db.history) or {}
        if #history == 0 then
            historyFrame.emptyText:Show()
        else
            historyFrame.emptyText:Hide()
        end

        for i, run in ipairs(history) do
            local row = runRows[i]
            if not row then
                row = CreateFrame("Frame", nil, content)
                row:SetSize(rowWidth, rowHeight)
                row:EnableMouse(true)

                row.bg = row:CreateTexture(nil, "BACKGROUND")
                row.bg:SetAllPoints()

                row.cb = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
                row.cb:SetSize(20, 20)
                row.cb:SetPoint("LEFT", row, "LEFT", 0, 0)
                row.cb:SetScript("OnClick", function(selfCB)
                    if row.runData then
                        selectedRunIDs[row.runData.id] = selfCB:GetChecked() and true or nil
                        RefreshComparisonPanel(historyFrame)
                    end
                end)

                row.date = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
                row.date:SetPoint("LEFT", row, "LEFT", 24, 0)
                row.date:SetWidth(94)
                row.date:SetJustifyH("LEFT")

                row.delBtn = CreateFrame("Button", nil, row)
                row.delBtn:SetSize(16, 16)
                row.delBtn:SetPoint("RIGHT", row, "RIGHT", -2, 0)
                row.delBtn.lbl = row.delBtn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
                row.delBtn.lbl:SetPoint("CENTER", row.delBtn, "CENTER", 0, 0)
                row.delBtn.lbl:SetText("|cffff5555x|r")
                row.delBtn:SetScript("OnClick", function()
                    if row.runData then
                        selectedRunIDs[row.runData.id] = nil
                        Hourly:DeleteHistoryRun(row.runData.id)
                    end
                end)

                row.xph = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                row.xph:SetPoint("RIGHT", row, "RIGHT", -24, 0)
                row.xph:SetWidth(60)
                row.xph:SetJustifyH("RIGHT")

                row.gph = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                row.gph:SetPoint("RIGHT", row, "RIGHT", -90, 0)
                row.gph:SetWidth(84)
                row.gph:SetJustifyH("RIGHT")

                row.elapsed = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                row.elapsed:SetPoint("RIGHT", row, "RIGHT", -180, 0)
                row.elapsed:SetWidth(52)
                row.elapsed:SetJustifyH("RIGHT")

                row.zone = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                row.zone:SetPoint("LEFT", row, "LEFT", 120, 0)
                row.zone:SetPoint("RIGHT", row.elapsed, "LEFT", -6, 0)
                row.zone:SetJustifyH("LEFT")
                row.zone:SetWordWrap(false)

                row:SetScript("OnEnter", function(selfRow)
                    ShowRunTooltip(selfRow, selfRow.runData)
                end)
                row:SetScript("OnLeave", function()
                    if GameTooltip then GameTooltip:Hide() end
                end)

                runRows[i] = row
            end

            row.runData = run
            row:SetWidth(rowWidth)
            row:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -((i - 1) * rowHeight))
            if i % 2 == 0 then
                row.bg:SetColorTexture(1, 1, 1, 0.04)
            else
                row.bg:SetColorTexture(0, 0, 0, 0)
            end

            row.cb:SetChecked(selectedRunIDs[run.id] and true or false)
            row.date:SetText(run.dateStr or "")
            row.zone:SetText(run.zone or "Unknown")
            row.elapsed:SetText(self:FormatElapsed(run.elapsed))
            row.gph:SetText(self:FormatMoney(run.gph, true))
            row.xph:SetText((run.xph or 0) > 0 and ("|cffb388ff" .. self:FormatCompactNumber(run.xph) .. "|r") or "|cff666666--|r")
            row:Show()
        end

        for i = #history + 1, #runRows do
            runRows[i]:Hide()
        end
        content:SetHeight(math.max(1, #history * rowHeight))
    else
        historyFrame.hdrRuns:Hide()
        historyFrame.hdrZones:Show()
        for _, r in ipairs(runRows) do r:Hide() end

        local zones = self:GetZoneAggregates()
        if #zones == 0 then
            historyFrame.emptyText:Show()
        else
            historyFrame.emptyText:Hide()
        end

        for i, agg in ipairs(zones) do
            local row = zoneRows[i]
            if not row then
                row = CreateFrame("Frame", nil, content)
                row:SetSize(rowWidth, rowHeight)
                row:EnableMouse(true)

                row.bg = row:CreateTexture(nil, "BACKGROUND")
                row.bg:SetAllPoints()

                row.xph = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                row.xph:SetPoint("RIGHT", row, "RIGHT", -6, 0)
                row.xph:SetWidth(66)
                row.xph:SetJustifyH("RIGHT")

                row.bestGph = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                row.bestGph:SetPoint("RIGHT", row, "RIGHT", -78, 0)
                row.bestGph:SetWidth(84)
                row.bestGph:SetJustifyH("RIGHT")

                row.avgGph = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                row.avgGph:SetPoint("RIGHT", row, "RIGHT", -168, 0)
                row.avgGph:SetWidth(84)
                row.avgGph:SetJustifyH("RIGHT")

                row.runs = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                row.runs:SetPoint("RIGHT", row, "RIGHT", -258, 0)
                row.runs:SetWidth(36)
                row.runs:SetJustifyH("RIGHT")

                row.zone = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                row.zone:SetPoint("LEFT", row, "LEFT", 6, 0)
                row.zone:SetPoint("RIGHT", row.runs, "LEFT", -6, 0)
                row.zone:SetJustifyH("LEFT")
                row.zone:SetWordWrap(false)

                row:SetScript("OnEnter", function(selfRow)
                    ShowZoneTooltip(selfRow, selfRow.aggData)
                end)
                row:SetScript("OnLeave", function()
                    if GameTooltip then GameTooltip:Hide() end
                end)

                zoneRows[i] = row
            end

            row.aggData = agg
            row:SetWidth(rowWidth)
            row:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -((i - 1) * rowHeight))
            if i % 2 == 0 then
                row.bg:SetColorTexture(1, 1, 1, 0.04)
            else
                row.bg:SetColorTexture(0, 0, 0, 0)
            end

            local rankPrefix = (i == 1) and "|cff55ff55#1 |r" or ("|cff888888#" .. i .. " |r")
            row.zone:SetText(rankPrefix .. agg.zone)
            row.runs:SetText(tostring(agg.runs))
            row.avgGph:SetText(self:FormatMoney(agg.avgGph, true))
            row.bestGph:SetText(self:FormatMoney(agg.bestGph, true))
            row.xph:SetText((agg.avgXph or 0) > 0 and ("|cffb388ff" .. self:FormatCompactNumber(agg.avgXph) .. "|r") or "|cff666666--|r")
            row:Show()
        end

        for i = #zones + 1, #zoneRows do
            zoneRows[i]:Hide()
        end
        content:SetHeight(math.max(1, #zones * rowHeight))
    end

    RefreshComparisonPanel(historyFrame)
end

function Hourly:ToggleHistoryFrame()
    local f = CreateHistoryFrame()
    if f:IsShown() then
        f:Hide()
    else
        f:Show()
        self:RefreshHistoryUI()
    end
end
