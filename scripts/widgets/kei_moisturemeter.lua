local MoistureMeter = require "widgets/moisturemeter"
local Widget = require "widgets/widget"
local Image = require "widgets/image"
local Reservoir = require "widgets/kei_vitalreservoir"

local ATLAS = "images/hud/kei_status_details.xml"

local function DewLayer(parent, texture, clickable)
    local layer = parent:AddChild(Image(ATLAS, texture .. ".tex"))
    layer:SetSize(56, 64)
    layer:SetClickable(clickable == true)
    return layer
end

return function(owner)
    -- Construct the stock meter so its sounds, rate arrow and any client-mod
    -- hooks still receive the normal moisture events.
    local meter = MoistureMeter(owner)
    meter:SetTooltip(STRINGS.KEI_VITAL_NAMES.moisture)
    meter.backing:Hide()
    meter.circleframe:Hide()
    meter.anim:Hide()

    local dew = meter:AddChild(Widget("KeiDewdrop"))
    DewLayer(dew, "dew_glass", true)
    local fill = dew:AddChild(Reservoir(-25, 15))
    DewLayer(fill.liquid, "dew_water")
    DewLayer(fill.surface, "dew_surface")
    DewLayer(dew, "dew_glaze")

    dew:AddChild(meter.arrow)
    meter.arrow:SetScale(.72)
    meter.arrow:SetPosition(21, -8)
    if meter.bg then dew:AddChild(meter.bg) end
    dew:AddChild(meter.num)
    if meter.maxnum then dew:AddChild(meter.maxnum) end
    dew:Hide()

    local activate = meter.Activate
    function meter:Activate(...)
        activate(self, ...)
        self.anim:Hide()
        dew:Show()
    end
    local deactivate = meter.Deactivate
    function meter:Deactivate(...)
        deactivate(self, ...)
        dew:Hide()
    end
    local set_value = meter.SetValue
    function meter:SetValue(value, maximum, rate)
        set_value(self, value, maximum, rate)
        local level = maximum > 0 and math.max(0, math.min(1, value / maximum)) or 0
        fill:SetLevel(level, 0)
    end
    return meter
end
