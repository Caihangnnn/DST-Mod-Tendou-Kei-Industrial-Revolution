local Badge = require "widgets/badge"
local UIAnim = require "widgets/uianim"
local StatusBadgeHelpers = require "widgets/kei_statusbadge_helpers"
local AttachVitalScene = require "widgets/kei_vitalsscene"

local PULSE_GAIN_COLOUR = { 120 / 255, 255 / 255, 170 / 255, 0.6 }
local PULSE_LOSS_COLOUR = { 255 / 255, 92 / 255, 155 / 255, 0.6 }

local INCREASE_RATE_SCALE_ANIM =
{
    [RATE_SCALE.INCREASE_HIGH] = "arrow_loop_increase_most",
    [RATE_SCALE.INCREASE_MED]  = "arrow_loop_increase_more",
    [RATE_SCALE.INCREASE_LOW]  = "arrow_loop_increase",
}

local DECREASE_RATE_SCALE_ANIM =
{
    [RATE_SCALE.DECREASE_HIGH] = "arrow_loop_decrease_most",
    [RATE_SCALE.DECREASE_MED]  = "arrow_loop_decrease_more",
    [RATE_SCALE.DECREASE_LOW]  = "arrow_loop_decrease",
}

local KeiStabilityBadge = Class(Badge, function(self, owner)
    Badge._ctor(self, nil, owner, nil, nil, nil, nil, true)
    self.pulse:GetAnimState():SetMultColour(unpack(PULSE_LOSS_COLOUR))
    self.warning:GetAnimState():SetMultColour(unpack(PULSE_LOSS_COLOUR))

    self.sanityarrow = self.underNumber:AddChild(UIAnim())
    self.sanityarrow:GetAnimState():SetBank("sanity_arrow")
    self.sanityarrow:GetAnimState():SetBuild("sanity_arrow")
    self.sanityarrow:GetAnimState():PlayAnimation("neutral")
    self.sanityarrow:GetAnimState():AnimateWhilePaused(false)
    self.sanityarrow:SetClickable(false)

    self.val = 100
    self.max = 100
    self.penaltypercent = 0

    AttachVitalScene(self, "stability")
    self:StartUpdating()
end)

function KeiStabilityBadge:SetPercent(val, max, penaltypercent)
    self.val = val
    self.max = max
    Badge.SetPercent(self, self.val, self.max)

    self.penaltypercent = penaltypercent or 0
    self.vitalsscene:SetReading(self.percent, self.penaltypercent)
end

function KeiStabilityBadge:OnUpdate(dt)
    if TheNet:IsServerPaused() then
        return
    end

    local sanity = self.owner.replica.sanity
    local anim = "neutral"

    if sanity ~= nil then
        if self.owner:HasTag("sleeping") then
            if sanity:GetPercentWithPenalty() < 1 then
                local rate = TUNING.SLEEP_SANITY_PER_TICK / TUNING.SLEEP_TICK_PERIOD
                local ratescale =
                    (rate > .2 and RATE_SCALE.INCREASE_HIGH) or
                    (rate > .1 and RATE_SCALE.INCREASE_MED) or
                    (rate > .01 and RATE_SCALE.INCREASE_LOW) or
                    RATE_SCALE.NEUTRAL

                anim = INCREASE_RATE_SCALE_ANIM[ratescale]
            end
        else
            local ratescale = sanity:GetRateScale()

            if INCREASE_RATE_SCALE_ANIM[ratescale] then
                if sanity:GetPercentWithPenalty() < 1 then
                    anim = INCREASE_RATE_SCALE_ANIM[ratescale]
                end
            elseif DECREASE_RATE_SCALE_ANIM[ratescale] then
                if sanity:GetPercentWithPenalty() > 0 then
                    anim = DECREASE_RATE_SCALE_ANIM[ratescale]
                end
            end
        end
    end

    if self.arrowdir ~= anim then
        self.arrowdir = anim
        self.sanityarrow:GetAnimState():PlayAnimation(anim, true)
    end
end

function KeiStabilityBadge:PulseGreen()
    StatusBadgeHelpers.PlayPulse(self, PULSE_GAIN_COLOUR, PULSE_LOSS_COLOUR, 3)
end

function KeiStabilityBadge:PulseRed()
    StatusBadgeHelpers.PlayPulse(self, PULSE_LOSS_COLOUR, PULSE_LOSS_COLOUR, 1)
end

function KeiStabilityBadge:StartWarning(r, g, b, a)
    StatusBadgeHelpers.StartWarning(self, Badge, PULSE_LOSS_COLOUR)
end

return KeiStabilityBadge
