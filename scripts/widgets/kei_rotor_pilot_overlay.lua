local Widget = require("widgets/widget")
local Image = require("widgets/image")

local ATLAS = "images/hud/kei_rotor_pilot_overlay.xml"
local FADE_IN, FADE_OUT = .36, .24
local SCAN_PERIOD = 4.8

local function AddImage(parent, texture)
    local image = parent:AddChild(Image(ATLAS, texture))
    image:SetClickable(false)
    return image
end

-- 把光学刻线钉在实际屏幕边缘，宽屏只拉开两边的距离。
local function AddAnchor(parent, horizontal, vertical)
    local anchor = parent:AddChild(Widget("pilot view edge"))
    anchor:SetClickable(false)
    anchor:SetHAnchor(horizontal)
    anchor:SetVAnchor(vertical)
    anchor:SetScaleMode(SCALEMODE_PROPORTIONAL)
    return anchor
end

local function AddCorner(parent, horizontal, vertical, sx, sy)
    local anchor = AddAnchor(parent, horizontal, vertical)
    local corner = AddImage(anchor, "corner.tex")
    corner:SetSize(260, 122)
    corner:SetPosition(130 * sx, -61 * sy)
    corner:SetScale(sx, sy, 1)
end

local function AddScanRail(parent, horizontal, sx)
    local anchor = AddAnchor(parent, horizontal, ANCHOR_MIDDLE)
    local rail = anchor:AddChild(Widget("pilot scan scale"))
    rail:SetClickable(false)
    rail:SetPosition(108 * sx, 0)
    rail:SetScale(sx, 1, 1)
    local ticks = AddImage(rail, "scale.tex")
    ticks:SetSize(40, 150)
    ticks:SetHRegPoint(ANCHOR_LEFT)

    local cursor = AddImage(rail, "cursor.tex")
    cursor:SetSize(32, 10)
    cursor:SetHRegPoint(ANCHOR_LEFT)
    return cursor
end

local PilotOverlay = Class(Widget, function(self, owner)
    Widget._ctor(self, "KeiRotorPilotOverlay")
    self:SetClickable(false)
    self.alpha = 0
    self.active = false
    self.phase = 0

    local glass = AddImage(self, "glass.tex")
    glass:SetHAnchor(ANCHOR_MIDDLE)
    glass:SetVAnchor(ANCHOR_MIDDLE)
    glass:SetScaleMode(SCALEMODE_FILLSCREEN)

    AddCorner(self, ANCHOR_LEFT, ANCHOR_TOP, 1, 1)
    AddCorner(self, ANCHOR_RIGHT, ANCHOR_TOP, -1, 1)
    AddCorner(self, ANCHOR_LEFT, ANCHOR_BOTTOM, 1, -1)
    AddCorner(self, ANCHOR_RIGHT, ANCHOR_BOTTOM, -1, -1)
    self.left_cursor = AddScanRail(self, ANCHOR_LEFT, 1)
    self.right_cursor = AddScanRail(self, ANCHOR_RIGHT, -1)

    self:SetFadeAlpha(0)
    self:Hide()

    local function Refresh()
        local drone = owner._kei_rotor_camera_drone
        self:SetActive(drone ~= nil and drone:IsValid())
    end
    self.inst:ListenForEvent("kei_rotor_pilot_view_changed", Refresh, owner)
    Refresh()
end)

function PilotOverlay:SetActive(active)
    if self.active == active then return end
    self.active = active
    if active then
        self:Show()
        self:StartUpdating()
    end
end

function PilotOverlay:OnUpdate(dt)
    local alpha = self.active and math.min(1, self.alpha + dt / FADE_IN)
        or math.max(0, self.alpha - dt / FADE_OUT)
    if self.alpha ~= alpha then
        self.alpha = alpha
        self:SetFadeAlpha(alpha * alpha * (3 - 2 * alpha))
    end
    if not self.active and alpha == 0 then
        self:StopUpdating()
        self:Hide()
        self.phase = 0
        return
    end

    self.phase = (self.phase + dt / SCAN_PERIOD) % 1
    local y = 49 * math.sin(self.phase * 2 * math.pi)
    self.left_cursor:SetPosition(0, y)
    self.right_cursor:SetPosition(0, y)
end

return PilotOverlay
