local addonName, Hourly = ...

local minimapBtn = nil
local isDragging = false

local function UpdateMinimapPosition(btn, angleDeg)
    if not btn or not Minimap then return end
    local rad = math.rad(angleDeg or 220)
    local radius = ((Minimap:GetWidth() or 140) / 2) + 8
    local x = math.cos(rad) * radius
    local y = math.sin(rad) * radius
    btn:ClearAllPoints()
    btn:SetPoint("CENTER", Minimap, "CENTER", x, y)
end

function Hourly:ApplyMinimapSettings()
    if not minimapBtn then return end
    if self.db.settings.showMinimap then
        minimapBtn:Show()
    else
        minimapBtn:Hide()
    end
    UpdateMinimapPosition(minimapBtn, self.db.settings.minimapAngle)
end

function Hourly:InitMinimap()
    if minimapBtn or not Minimap then return end

    local btn = CreateFrame("Button", "HourlyMinimapButton", Minimap)
    btn:SetSize(31, 31)
    btn:SetFrameStrata("MEDIUM")
    btn:SetFrameLevel(8)
    btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    btn:RegisterForDrag("LeftButton")
    btn:SetHighlightTexture(136477) -- Interface\Minimap\UI-Minimap-ZoomButton-Highlight

    -- Standard Minimap Ring Overlay (LibDBIcon-1.0 exact FileDataIDs & offsets)
    local border = btn:CreateTexture(nil, "OVERLAY")
    border:SetSize(53, 53)
    border:SetTexture(136430) -- Interface\Minimap\MiniMap-TrackingBorder
    border:SetPoint("TOPLEFT", btn, "TOPLEFT", 0, 0)
    btn.border = border

    -- Dark circular backing
    local bg = btn:CreateTexture(nil, "BACKGROUND")
    bg:SetSize(20, 20)
    bg:SetTexture(136467) -- Interface\Minimap\UI-Minimap-Background
    bg:SetPoint("TOPLEFT", btn, "TOPLEFT", 7, -5)
    btn.background = bg

    -- Little Gold Coin Logo Icon (FileDataID 133785 = INV_Misc_Coin_02)
    local icon = btn:CreateTexture(nil, "ARTWORK")
    icon:SetSize(17, 17)
    icon:SetTexture(133785)
    icon:SetTexCoord(0.05, 0.95, 0.05, 0.95)
    icon:SetPoint("TOPLEFT", btn, "TOPLEFT", 7, -6)
    btn.icon = icon

    btn:SetScript("OnDragStart", function(selfBtn)
        isDragging = true
        selfBtn:SetScript("OnUpdate", function()
            if not isDragging then return end
            local mx, my = Minimap:GetCenter()
            local cx, cy = GetCursorPosition()
            local scale = Minimap:GetEffectiveScale()
            if not mx or not my or not cx or not cy or not scale or scale == 0 then return end
            cx, cy = cx / scale, cy / scale
            local angle = math.deg(math.atan2(cy - my, cx - mx))
            Hourly.db.settings.minimapAngle = angle
            UpdateMinimapPosition(selfBtn, angle)
        end)
    end)

    btn:SetScript("OnDragStop", function(selfBtn)
        isDragging = false
        selfBtn:SetScript("OnUpdate", nil)
    end)

    btn:SetScript("OnClick", function(_, button)
        if button == "RightButton" then
            if Hourly.ToggleSettingsFrame then
                Hourly:ToggleSettingsFrame()
            end
        elseif button == "LeftButton" then
            if IsShiftKeyDown and IsShiftKeyDown() then
                Hourly:ResetSession(false)
            else
                Hourly.db.settings.showBar = not Hourly.db.settings.showBar
                if Hourly.ApplyBarSettings then
                    Hourly:ApplyBarSettings()
                end
                if Hourly.RefreshSettingsUI then
                    Hourly:RefreshSettingsUI()
                end
            end
        end
    end)

    btn:SetScript("OnEnter", function(selfBtn)
        if GameTooltip then
            GameTooltip:SetOwner(selfBtn, "ANCHOR_LEFT")
            Hourly:PopulateSessionTooltip(GameTooltip, true)
            GameTooltip:Show()
        end
    end)

    btn:SetScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)

    minimapBtn = btn
    self.minimapButton = btn
    self:ApplyMinimapSettings()
end
