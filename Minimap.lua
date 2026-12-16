local addonName, Hourly = ...

local minimapBtn = nil
local ldbIcon = nil
local isDragging = false

local function UpdateCustomMinimapPosition(btn, angleDeg)
    if not btn or not Minimap then return end
    local rad = math.rad(angleDeg or 220)
    local radius = ((Minimap:GetWidth() or 140) / 2) + 8
    local x = math.cos(rad) * radius
    local y = math.sin(rad) * radius
    btn:ClearAllPoints()
    btn:SetPoint("CENTER", Minimap, "CENTER", x, y)
end

local function HandleMinimapClick(button)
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
end

function Hourly:ApplyMinimapSettings()
    local show = self.db and self.db.settings and self.db.settings.showMinimap

    if ldbIcon then
        self.db.settings.minimap = self.db.settings.minimap or {}
        self.db.settings.minimap.hide = not show
        if show then
            ldbIcon:Show("Hourly")
        else
            ldbIcon:Hide("Hourly")
        end
        if ldbIcon.GetMinimapButton then
            self.minimapButton = ldbIcon:GetMinimapButton("Hourly")
        end
        return
    end

    if not minimapBtn then return end
    if show then
        minimapBtn:Show()
    else
        minimapBtn:Hide()
    end
    UpdateCustomMinimapPosition(minimapBtn, self.db.settings.minimapAngle)
end

function Hourly:InitMinimap()
    if ldbIcon or minimapBtn then return end

    -- Primary: Standard LibDataBroker-1.1 + LibDBIcon-1.0 (full Leatrix Plus, SexyMap, ElvUI, TitanPanel support!)
    local LDB = LibStub and LibStub("LibDataBroker-1.1", true)
    local LDBIcon = LibStub and LibStub("LibDBIcon-1.0", true)
    if LDB and LDBIcon then
        local dataObj = LDB:NewDataObject("Hourly", {
            type = "launcher",
            text = "Hourly",
            icon = 133785, -- Interface\Icons\INV_Misc_Coin_02
            OnClick = function(_, button)
                HandleMinimapClick(button)
            end,
            OnTooltipShow = function(tooltip)
                if tooltip then
                    Hourly:PopulateSessionTooltip(tooltip, true)
                end
            end,
        })

        self.db.settings.minimap = self.db.settings.minimap or {
            hide = not self.db.settings.showMinimap,
            minimapPos = self.db.settings.minimapAngle or 220,
        }
        self.db.settings.minimap.hide = not self.db.settings.showMinimap

        LDBIcon:Register("Hourly", dataObj, self.db.settings.minimap)
        ldbIcon = LDBIcon
        self.ldbDataObj = dataObj
        if LDBIcon.GetMinimapButton then
            self.minimapButton = LDBIcon:GetMinimapButton("Hourly")
        end
        self:ApplyMinimapSettings()
        return
    end

    -- Fallback: Standalone minimap button when no addon provides LibDBIcon-1.0
    if not Minimap then return end

    local btn = CreateFrame("Button", "HourlyMinimapButton", Minimap)
    btn:SetSize(31, 31)
    btn:SetFrameStrata("MEDIUM")
    btn:SetFrameLevel(8)
    btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    btn:RegisterForDrag("LeftButton")
    btn:SetHighlightTexture(136477) -- UI-Minimap-ZoomButton-Highlight

    local icon = btn:CreateTexture("HourlyMinimapButtonIcon", "ARTWORK", nil, 1)
    icon:SetSize(20, 20)
    icon:SetPoint("CENTER", btn, "CENTER", 0, 1)
    icon:SetTexture(133785) -- INV_Misc_Coin_02
    if not icon:GetTexture() then
        icon:SetTexture("Interface\\Icons\\INV_Misc_Coin_02")
    end
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    icon:SetVertexColor(1, 1, 1, 1)
    btn.icon = icon

    local border = btn:CreateTexture("HourlyMinimapButtonBorder", "OVERLAY", nil, 1)
    border:SetSize(53, 53)
    border:SetTexture(136430) -- MiniMap-TrackingBorder
    border:SetPoint("TOPLEFT", btn, "TOPLEFT", 0, 0)
    btn.border = border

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
            UpdateCustomMinimapPosition(selfBtn, angle)
        end)
    end)

    btn:SetScript("OnDragStop", function(selfBtn)
        isDragging = false
        selfBtn:SetScript("OnUpdate", nil)
    end)

    btn:SetScript("OnClick", function(_, button)
        HandleMinimapClick(button)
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
