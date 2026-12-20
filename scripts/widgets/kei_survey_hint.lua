local Widget = require("widgets/widget")

-- Pulse the survey skill on the local player's wheel while a target is nearby.
return Class(Widget, function(self, apply)
    Widget._ctor(self, "KeiSurveyHint")
    self:SetClickable(false)
    local function refresh()
        local flag = ThePlayer and ThePlayer._kei_near_unscanned
        if flag and flag:value() then
            self:StartUpdating()
            self:OnUpdate()
        else
            self:StopUpdating()
            apply(nil)
        end
    end
    function self:OnUpdate()
        apply(.5 + .5 * math.cos(GetStaticTime() * 6))
    end
    if ThePlayer then
        self.inst:ListenForEvent("kei_near_unscanned_dirty", refresh, ThePlayer)
    end
    refresh()
end)
