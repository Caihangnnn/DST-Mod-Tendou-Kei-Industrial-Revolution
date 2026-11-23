local Widget = require "widgets/widget"

-- The contents of each layer are the material of the icon itself. Clip in its
-- local coordinates so separated panes or overlapping petals share one level.
local Reservoir = Class(Widget, function(self, bottom, top)
    Widget._ctor(self, "KeiVitalReservoir")
    self.bottom = bottom
    self.travel = top - bottom
    self.liquid = self:AddChild(Widget("Pigment"))
    self.surface = self:AddChild(Widget("Surface"))
    self.limit = self:AddChild(Widget("LostMaximum"))
    self:SetLevel(1, 0)
end)

local function clip(layer, bottom, height)
    if height > 0 then
        layer:SetScissor(-40, bottom, 80, height)
        if not layer.shown then layer:Show() end
    elseif layer.shown then
        layer:Hide()
    end
end

function Reservoir:SetLevel(value, penalty)
    local height = self.travel * value
    local lip = math.min(1.45, height)
    local locked = self.travel * math.min(penalty, 1 - value)
    clip(self.liquid, self.bottom, height)
    clip(self.surface, self.bottom + height - lip, lip)
    clip(self.limit, self.bottom + self.travel - locked, locked)
end

return Reservoir
