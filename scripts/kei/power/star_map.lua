-- Only the MapScreen opened by a star gate or orb gets this picker.
local Widget = require("widgets/widget")
local UIAnim = require("widgets/uianim")
local Image = require("widgets/image")
local Text = require("widgets/text")
local Picker = {}

local function addPin(root)
    local pin = root:AddChild(Widget("KeiStarDestination"))
    pin:SetClickable(false)
    pin.fx = pin:AddChild(UIAnim())
    pin.fx:SetClickable(false)
    local anim = pin.fx:GetAnimState()
    anim:SetBank("vaultorbdestination")
    anim:SetBuild("vaultorbdestination")
    -- Keep the game's hover trail. Mask only this widget's gold corner layer.
    anim:Hide("frame")
    anim:PlayAnimation("idle", true)
    pin.corners = pin.fx:AddChild(UIAnim())
    pin.corners:SetClickable(false)
    local corners = pin.corners:GetAnimState()
    corners:SetBank("kei_star_map_corners")
    corners:SetBuild("kei_star_map_corners")
    corners:PlayAnimation("idle", true)
    -- A remote gate may be outside the player's simulation and minimap cache.
    pin.image = pin:AddChild(Image("images/inventoryimages/kei_star_gate.xml", "kei_star_gate.tex"))
    pin.image:SetClickable(false)
    return pin
end

local function setFocusAnimation(widget, active)
    local anim = widget:GetAnimState()
    anim:PlayAnimation(active and "proximity_pre" or "proximity_pst")
    anim:PushAnimation(active and "proximity_loop" or "idle", true)
end

local function focus(pin, active)
    setFocusAnimation(pin.fx, active)
    setFocusAnimation(pin.corners, active)
    if active then pin:MoveToFront() end
end

-- Pads are stationary. Cache the space around each one until a destination
-- appears or disappears. The four corners span about 116 pixels at rest.
local function measureSpacing(pins, zoom)
    for _, pin in pairs(pins) do
        local nearest = math.huge
        local x, y = pin:GetPositionXYZ()
        for _, other in pairs(pins) do
            if other ~= pin then
                local u, v = other:GetPositionXYZ()
                nearest = math.min(nearest, (x - u)^2 + (y - v)^2)
            end
        end
        pin.maxScale = math.sqrt(nearest) * zoom / 116
    end
end

local function resize(pin, size)
    if pin.pinScale == size then return end
    pin.pinScale = size
    -- When several pads share a tiny patch of map, keep their centres
    -- distinct and expand the full ornament only on the selected one.
    local width = math.max(16, 68 * size)
    pin.image:SetSize(width, width)
    if size < .2 then
        pin.fx:Hide()
    else
        pin.fx:SetScale(size, size, 1)
        pin.fx:Show()
    end
end

function Picker.Open(player, source, finish)
    player.HUD.controls:ShowMap()
    local screen = TheFrontEnd:GetActiveScreen()
    if not screen or screen.name ~= "MapScreen" or not screen.minimap then
        finish()
        return
    end
    local gate = source.prefab == "kei_star_gate"
    local map = screen.minimap
    local initialZoom = map:GetZoom()
    local root = map:AddChild(Widget("KeiStarDestinations"))
    root:SetHAnchor(ANCHOR_MIDDLE)
    root:SetVAnchor(ANCHOR_MIDDLE)
    root:SetClickable(false)
    local notice = screen:AddChild(Text(UIFONT, 28))
    notice:SetScaleMode(SCALEMODE_PROPORTIONAL)
    notice:SetHAnchor(ANCHOR_MIDDLE)
    notice:SetVAnchor(ANCHOR_BOTTOM)
    notice:SetPosition(0, 98)
    notice:SetClickable(false)
    notice:Hide()
    local pins, selected, lastNotice = {}, nil, nil

    local function Redraw(fit)
        local reason
        if not source:IsValid() then
            reason = "传送连接已失效"
        elseif gate and not source._kei_powered:value() then
            reason = "出发阵已断电"
        end
        local sx, sy, sz = player.Transform:GetWorldPosition()
        local ox, oz = sx, sz
        if gate and not reason then
            local x, _, z = source.Transform:GetWorldPosition()
            ox, oz = x, z
        end
        local markers = GlobalMapIconsDB.prefabs.globalmapicon or {}
        local w, h = TheSim:GetScreenSize()
        local mx, my = screen:GetCursorPosition()
        local nearest, best = nil, math.huge
        local extent, changed = 0, false
        for icon in pairs(markers) do
            if icon:IsValid() and icon:HasTag("kei_star_marker") then
                local x, y, z = icon.Transform:GetWorldPosition()
                local u, v = map:WorldPosToMapPos(x, z, 0)
                -- Include inactive neighbours when picking the nearest point.
                -- Clicking a dark pad must not select the powered one beside it.
                local d = ((mx - u) * w * .5)^2 + ((my - v) * h * .5)^2
                if d < best or (d == best and nearest and icon.GUID < nearest.GUID) then
                    nearest, best = icon, d
                end
                local pin = pins[icon]
                if not reason and icon:HasTag("kei_star_online") and (x - ox)^2 + (z - oz)^2 >= .25
                    and IsTeleportingPermittedFromPointToPoint(sx, sy, sz, x, y, z) then
                    if not pin then
                        pin = addPin(root)
                        pins[icon] = pin
                        changed = true
                    end
                    pin:SetPosition(u * w * .5, v * h * .5)
                    if fit then extent = math.max(extent, math.abs(u) / .86, math.abs(v) / .72) end
                    pin.keep = true
                end
            end
        end
        for icon, pin in pairs(pins) do
            if pin.keep then
                pin.keep = nil
            else
                pin:Kill()
                pins[icon] = nil
                changed = true
            end
        end
        if changed then measureSpacing(pins, map:GetZoom()) end
        if fit and extent > 0 then
            screen:SetZoom(math.clamp(initialZoom * extent, 1, 20))
            return Redraw()
        end
        -- Same zoom curve as the telebase, scaled down for small, adjacent pads.
        local zoom = map:GetZoom()
        local scale = math.clamp(.75 / zoom, .18, .55) * 1.28
        for icon, pin in pairs(pins) do
            local size = math.min(scale, math.max(.15, pin.maxScale / zoom))
            if icon == nearest then
                if best > math.max(14, 52 * size)^2 then
                    nearest = nil
                else
                    size = math.min(scale, math.max(.33, size * 1.35))
                end
            end
            resize(pin, size)
        end
        if not pins[nearest] then nearest = nil end
        if nearest ~= selected then
            if pins[selected] then focus(pins[selected], false) end
            if nearest then focus(pins[nearest], true) end
            selected = nearest
        end
        if not next(pins) then reason = reason or "暂无可用的星环传送阵" end
        if reason ~= lastNotice then
            lastNotice = reason
            if reason then
                notice:SetString(reason)
                notice:Show()
            else
                notice:Hide()
            end
        end
        return selected
    end

    local update, control, mouse, destroy = screen.OnUpdate, screen.OnControl, screen.OnMouseButton, screen.OnDestroy
    local done = false
    -- In particular, suppress the life-protocol free-map action while selecting a gate.
    screen.UpdateMapActions = function() end
    screen.OnMouseButton = function(self, button, ...)
        if button == MOUSEBUTTON_RIGHT then return false end
        if mouse then return mouse(self, button, ...) end
        return false
    end
    screen.OnUpdate = function(self, dt)
        update(self, dt)
        if self.shown and not done then Redraw() end
    end
    screen.OnControl = function(self, key, down)
        if key == CONTROL_ACCEPT or key == CONTROL_PRIMARY or key == CONTROL_SECONDARY
            or key == CONTROL_CONTROLLER_ACTION or key == CONTROL_CONTROLLER_ATTACK then
            if self._hack_ignore_held_controls or done then return true end
            if key == CONTROL_ACCEPT or key == CONTROL_PRIMARY then
                if down then self:SetHandleLmbUp(true) return true end
                if not self.handle_LMB_up then return true end
                self:SetHandleLmbUp(false)
            elseif not down then
                return true
            end
            local chosen = Redraw()
            if chosen then
                done = true
                TheFrontEnd:PopScreen(self)
                player.components.playercontroller._hack_ignore_held_controls = .1
                player.components.playercontroller._hack_ignore_ups_for = {}
                finish(chosen)
            end
            return true
        end
        return control(self, key, down)
    end
    screen.OnDestroy = function(self)
        if not done then done = true finish() end
        self:SetZoom(initialZoom)
        return destroy(self)
    end
    Redraw(true)
end

return Picker
