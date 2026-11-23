local Badge = require "widgets/badge"
local HealthBadge = require "widgets/healthbadge"
local StatusBadgeHelpers = require "widgets/kei_statusbadge_helpers"
local AttachVitalScene = require "widgets/kei_vitalsscene"

local PULSE_GAIN_COLOUR = { 120 / 255, 255 / 255, 170 / 255, 0.6 }
local PULSE_LOSS_COLOUR = { 255 / 255, 92 / 255, 155 / 255, 0.6 }

local function KeiIntegrityBadge(owner)
    local badge = HealthBadge(owner, nil, "status_abigail")
    badge.pulse:GetAnimState():SetMultColour(unpack(PULSE_LOSS_COLOUR))
    badge.warning:GetAnimState():SetMultColour(unpack(PULSE_LOSS_COLOUR))
    AttachVitalScene(badge, "integrity")
    badge.SetPercent = function(self, value, max, penalty)
        HealthBadge.SetPercent(self, value, max, penalty)
        self.vitalsscene:SetReading(self.percent, penalty)
    end

    badge.PulseGreen = function(self)
        StatusBadgeHelpers.PlayPulse(self, PULSE_GAIN_COLOUR, PULSE_LOSS_COLOUR, 3)
    end

    badge.PulseRed = function(self)
        StatusBadgeHelpers.PlayPulse(self, PULSE_LOSS_COLOUR, PULSE_LOSS_COLOUR, 1)
    end

    badge.StartWarning = function(self, r, g, b, a)
        StatusBadgeHelpers.StartWarning(self, Badge, PULSE_LOSS_COLOUR)
    end

    return badge
end

return KeiIntegrityBadge
