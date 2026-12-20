local Widget = require "widgets/widget"
local Image = require "widgets/image"
local Reservoir = require "widgets/kei_vitalreservoir"

local ATLAS = "images/hud/kei_vitals.xml"
local INKS = "images/hud/kei_vital_reservoir.xml"
local POWER_ATLAS = "images/hud/kei_power_crystal.xml"
local sin = math.sin
local function clamp(value)
    return math.max(0, math.min(1, value))
end

local function sprite(parent, name, width, height, x, y, atlas)
    local image = parent:AddChild(Image(atlas or ATLAS, name .. ".tex"))
    image:SetSize(width, height)
    image:SetPosition(x or 0, y or 0)
    image:SetClickable(false)
    return image
end

local Vital = Class(Widget, function(self, badge, name)
    Widget._ctor(self, name)
    self.badge = badge
    self.time = 0
    self.level = 1
    self.target = 1
    self.penalty = 0
    self.bonus = 0
    self:UpdateWhilePaused(false)

    -- Keep a steady mouse target, including the gaps between the moving layers.
    local hit = self:AddChild(Image("images/global.xml", "square.tex"))
    hit:SetSize(62, 62)
    hit:SetTint(1, 1, 1, 0)
    self:StartUpdating()
end)

function Vital:SetReading(value, penalty, bonus)
    value = clamp(value)
    penalty = clamp(penalty or 0)
    bonus = math.max(0, (bonus or value) - value)
    if self.hasreading and value == self.target and penalty == self.penalty and bonus == self.bonus then
        return
    end
    if self.reservoir then self.reservoir:SetLevel(value, penalty) end
    self.penalty, self.bonus = penalty, bonus
    if not self.hasreading then
        self.hasreading = true
        self.level = value
    end
    self.target = value
    self:Paint(self.level, 0)
end

function Vital:Flash(colour, duration)
    self.flashcolour = colour
    self.flashduration = math.max(FRAMES, duration)
    self.flashleft = self.flashduration
end

local WARNING_COLOUR = { 1, .39, .56 }

function Vital:OnUpdate(dt)
    if not self:IsVisible() or TheNet:IsServerPaused() then
        return
    end
    self.time = self.time + dt
    local rate = self.target < self.level and self.lossrate or 3.5
    local step = math.min(dt * rate, math.abs(self.target - self.level))
    self.level = self.level + (self.target >= self.level and step or -step)
    if self.idlemotion or step > 0 then
        self:Paint(self.level, dt)
    end

    local colour, alpha
    if self.flashleft and self.flashleft > 0 then
        self.flashleft = math.max(0, self.flashleft - dt)
        colour = self.flashcolour
        alpha = .68 * self.flashleft / self.flashduration
    elseif self.badge.warningstarted then
        colour = WARNING_COLOUR
        alpha = .22 + .55 * (.5 + .5 * sin(self.time * 5))
    end
    if colour then
        if not self.feedback.shown then self.feedback:Show() end
        self.feedback:SetTint(colour[1], colour[2], colour[3], alpha)
    elseif self.feedback.shown then
        self.feedback:Hide()
    end
end

local POWER_SIZE = 74
-- Half-axes and tilt in the 74-unit atlas coordinate system.
local POWER_ORBITS = {
    { rx = 32, ry = 10.6, tilt = -27, period = 4.8, phase = .28, size = 1, direction = 1 },
    { rx = 31, ry = 10.5, tilt =  27, period = 5.6, phase = .32, size = .8, direction = -1 },
}

-- The waterline mask is a plain hexagon. Its left half shares the same atlas
-- pixels so the empty and filled facets line up at every energy level.
local CRYSTAL_WIDTH = 84
local FRAME_WIDTH, FRAME_HEIGHT = CRYSTAL_WIDTH + 22, POWER_SIZE + 9
-- Match the full blossom's height without stretching the orbits or their stars.
local CRYSTAL_SCALE_X, CRYSTAL_SCALE_Y = 1.08, 1.15
local FRAME_HALF_SPAN = FRAME_WIDTH * CRYSTAL_SCALE_X * 17 / 159 -- 34 visible texels across the mask

-- Within the rings, alternate between the open sides, bevels and crystal face.
local MOTES = {
    { x = -12.4, sway = 1.6, bottom = -12.0, top = 12.0, size = 5.8, period = 3.2, offset = .47 },
    { x = -16.6, sway =  .9, bottom = -14.0, top = 14.0, size = 3.6, period = 3.2, offset = .82 },
    { x =  -4.5, sway = 1.9, bottom = -10.6, top = 11.0, size = 2.8, period = 3.2, offset = .14 },
    { x =  13.1, sway = 1.6, bottom = -12.0, top = 12.0, size = 5.6, period = 3.6, offset = .69 },
    { x =  16.6, sway =  .9, bottom = -14.0, top = 14.0, size = 3.6, period = 3.6, offset = .36 },
    { x =   6.5, sway = 2.1, bottom = -11.0, top = 11.6, size = 2.8, period = 3.6, offset = .03 },
}
-- Local to the blue panes so the bubbles stay within the moving pink frame.
local BUBBLES = {
    { x = -15.0, bottom =  -7, top =  8, size = 4.1, period = 2.8, offset = .34 },
    { x = -11.5, bottom =  -7, top =  8, size = 2.6, period = 2.8, offset = .79 },
    { x =   7.1, bottom = -12, top =  0, size = 2.9, period = 2.4, offset = .61 },
    { x =  13.6, bottom = -13, top =  0, size = 4.4, period = 2.4, offset = .27 },
    { x =  11.5, bottom = -13, top =  0, size = 2.2, period = 2.4, offset = .85 },
    { x =   8.2, bottom = 9.8, top = 15, size = 2.4, period = 1.6, offset = .46 },
}

local function makeMote(parent, size)
    local glow = sprite(parent, "light", size * 2.1, size * 2.1)
    glow:SetTint(.78, .43, 1, .74)
    local side = size / math.sqrt(2)
    local diamond = sprite(glow, "square", side, side, 0, 0, "images/global.xml")
    diamond:SetRotation(45)
    diamond:SetTint(.92, .70, 1, 1)
    sprite(diamond, "square", side * .63, side * .63, 0, 0, "images/global.xml"):SetTint(1, .94, 1, 1)
    return glow
end

local function makeBubble(parent, size)
    local rim = sprite(parent, "ink_wash", size, size)
    rim:SetTint(.80, 1, 1, .95)
    sprite(rim, "ink_wash", size * .68, size * .68, 0, -size * .05):SetTint(.22, .66, .78, .95)
    sprite(rim, "ink_wash", size * .32, size * .28, -size * .19, size * .21)
    return rim
end

local function makeFlow(parent, paths, make, count)
    local flow = { paths = paths, count = count, time = 0 }
    for i, path in ipairs(paths) do
        flow[i] = make(parent, path.size)
    end
    return flow
end

local function rise(flow, dt, level, reservoir, tilt)
    -- Integrate speed so adding or removing a CD never teleports a particle.
    local count = flow.count and flow.count:value() or 0
    flow.time = flow.time + dt * (1 + .30 * count)
    -- The liquid is clipped horizontally even while the halo's glass tilts.
    local surface, c, s
    if reservoir then
        surface = reservoir.bottom + reservoir.travel * level - 1.3
        local angle = math.rad(tilt)
        c, s = math.cos(angle), sin(angle)
    end
    for i, path in ipairs(flow.paths) do
        local p = (flow.time / path.period + path.offset) % 1
        local x = path.x + (path.sway or .8) * sin(2 * math.pi * p + i)
        local top = surface and math.min(path.top, (surface + x * s) / c) or path.top
        local height = top - path.bottom
        local alpha = math.min(1, level * 5, p * 6, (1 - p) * 5, height / (path.size * 2.5))
        local particle = flow[i]
        if alpha > 0 then
            particle:SetPosition(x, path.bottom + height * p)
            particle:SetFadeAlpha(alpha)
            if not particle.shown then particle:Show() end
        elseif particle.shown then
            particle:Hide()
        end
    end
end

local function crystalFacets(parent, filled)
    local right = sprite(parent, "power_edge", CRYSTAL_WIDTH, POWER_SIZE, 0, 0, POWER_ATLAS)
    local left = sprite(parent, "power_left", CRYSTAL_WIDTH / 2, POWER_SIZE, -CRYSTAL_WIDTH / 4, 0, POWER_ATLAS)
    local centre = sprite(parent, "power_edge", CRYSTAL_WIDTH / 2, 52, 0, 0, POWER_ATLAS)
    if filled then
        right:SetTint(.55, .355, .94, 1)
        left:SetTint(.70, .53, 1, 1)
        centre:SetTint(.635, .445, 1, 1)
    else
        right:SetTint(.16, .11, .265, 1)
        left:SetTint(.24, .19, .37, 1)
        centre:SetTint(.19, .14, .33, 1)
    end

    local glint = sprite(parent, "power_edge", 7, 11.4, -4.6, 16.5, POWER_ATLAS)
    glint:SetRotation(50)
    glint:SetTint(.95, .84, 1, filled and .50 or .30)
end

local PowerCrystal = Class(Vital, function(self, badge)
    Vital._ctor(self, badge, "KeiPowerCrystal")
    self.idlemotion = true
    self.feedback = sprite(self, "power_edge", FRAME_WIDTH + 14, FRAME_HEIGHT + 5, 0, 0, POWER_ATLAS)
    self.feedback:SetScale(CRYSTAL_SCALE_X, CRYSTAL_SCALE_Y, 1)
    self.feedback:Hide()

    self.ring_back = sprite(self, "power_ring_back", POWER_SIZE, POWER_SIZE, 0, 0, POWER_ATLAS)
    self.body = self:AddChild(Widget("PowerBody"))
    self.body:SetScale(CRYSTAL_SCALE_X, CRYSTAL_SCALE_Y, 1)
    self.shell = sprite(self.body, "power_edge", FRAME_WIDTH, FRAME_HEIGHT, 0, 0, POWER_ATLAS)
    self.shell:SetTint(.14, .09, .21, 1)
    sprite(self.body, "power_edge", CRYSTAL_WIDTH + 11, POWER_SIZE + 4.5, 0, 0, POWER_ATLAS):SetTint(.82, .69, .96, 1)
    crystalFacets(self.body, false)
    self.reservoir = self.body:AddChild(Reservoir(-22.8, 22.8))
    crystalFacets(self.reservoir.liquid, true)
    sprite(self.reservoir.surface, "power_edge", CRYSTAL_WIDTH, POWER_SIZE, 0, 0, POWER_ATLAS):SetTint(.86, .73, 1, 1)
    self.ring_front = sprite(self, "power_ring_front", POWER_SIZE, POWER_SIZE, 0, 0, POWER_ATLAS)
    self.motes = makeFlow(self.ring_front, MOTES, makeMote, badge.owner and badge.owner._kei_power_drain_count)

    self.sparks = {}
    for i in ipairs(POWER_ORBITS) do
        self.sparks[i] = sprite(self, "power_spark", 10, 10, 0, 0, POWER_ATLAS)
        self.sparks[i]:Hide()
    end
end)

function PowerCrystal:Paint(level, dt)
    if self.target == 1 and self.reservoir.surface.shown then self.reservoir.surface:Hide() end
    rise(self.motes, dt, self.target)
    local t = self.time
    local alpha, g, b = .48 + .52 * level, 1, 1
    if level > 0 and level <= .20 then
        local pulse = .5 + .5 * sin(t * 7.2)
        alpha, g, b = .66 + .32 * pulse, .44 + .46 * pulse, .67 + .25 * pulse
    end
    -- Both textures contain arcs from both rings. A quarter-cycle offset
    -- between lift and roll lets the two sides rise in turn without gaps.
    local phase = t * (2 * math.pi / 3.36)
    local lift, roll = 1.8 * sin(phase), 3.4 * math.cos(phase)
    self.ring_back:SetPosition(0, lift)
    self.ring_front:SetPosition(0, lift)
    self.ring_back:SetRotation(roll)
    self.ring_front:SetRotation(roll)
    self.ring_back:SetTint(1, g, b, alpha)
    self.ring_front:SetTint(1, g, b, alpha)

    -- Keep the crystal fixed. Fade stars on the far side as they pass behind it.
    self.orbit_time = (self.orbit_time or 0) + dt * (self.bonus > 0 and 1.6 or 1)
    local glow = (.85 + .15 * math.cos(t * math.pi / 1.2)) * math.min(1, level * 2)
    for i, orbit in ipairs(POWER_ORBITS) do
        local spark = self.sparks[i]
        local angle = (self.orbit_time / orbit.period + orbit.phase) * 2 * math.pi * orbit.direction
        local u, v = orbit.rx * math.cos(angle), orbit.ry * sin(angle)
        local tilt = math.rad(orbit.tilt + roll)
        local c, s = math.cos(tilt), sin(tilt)
        local x = u * c - v * s
        local light = v < 0 and glow * clamp((math.abs(x) - FRAME_HALF_SPAN) / 5) or glow
        if light > 0 then
            local size = (6 + 6.5 * light) * orbit.size
            spark:SetPosition(x, lift - u * s - v * c)
            spark:SetSize(size, size)
            spark:SetTint(1, 1, 1, light)
            if not spark.shown then spark:Show() end
        elseif spark.shown then
            spark:Hide()
        end
    end
end

local Reflection = Class(Vital, function(self, badge)
    Vital._ctor(self, badge, "KeiReflectedHalo")
    self.idlemotion = true
    self.phase = 0
    self.feedback = sprite(self, "halo", 55, 44, 0, 11)
    self.feedback:Hide()
    self.pool = sprite(self, "pool", 57, 23, 0, -16)
    self.water = sprite(self, "ripple", 53, 7, 0, -8)
    self.bands = {}
    for i = 1, 4 do
        self.bands[i] = sprite(self, "reflection" .. i, 46, 5)
    end
    self.wake = sprite(self, "ripple", 26, 4, -2, -26)

    local halo_root = self:AddChild(Widget("KeiHalo"))
    halo_root:SetPosition(0, 11)
    local dry = sprite(halo_root, "halo_glass", 50, 40, 0, 0, INKS)
    self.reservoir = halo_root:AddChild(Reservoir(-16.5, 16.2))
    self.halo = sprite(halo_root, "halo", 50, 40)
    local ink = sprite(self.reservoir.liquid, "halo_ink", 50, 40, 0, 0, INKS)
    self.bubbles = makeFlow(ink, BUBBLES, makeBubble, badge.owner and badge.owner._kei_stability_drain_count)
    self.panes = {
        dry, self.halo, ink,
        sprite(self.reservoir.surface, "halo_edge", 50, 40, 0, 0, INKS),
        sprite(self.reservoir.limit, "halo_limit", 50, 40, 0, 0, INKS),
    }
    self.scar = sprite(self, "petal", 8, 8, 20, 16)
    self.scar:SetRotation(-38)
end)

local DRIFT = { -5, 8, -12, 10 }

function Reflection:Paint(level, dt)
    local unrest = 1 - level
    self.phase = (self.phase + dt * (1.2 + 2.9 * unrest)) % (2 * math.pi)
    local phase = self.phase
    local tilt = unrest * (5 + sin(phase) * 3)
    rise(self.bubbles, dt, self.target, self.reservoir, tilt)
    -- The glass can tilt while the waterline stays horizontal.
    for _, pane in ipairs(self.panes) do pane:SetRotation(tilt) end
    self.feedback:SetRotation(tilt)
    self.pool:SetSize(56 + 7 * unrest, 23 + 4 * unrest)
    self.pool:SetTint(.90, .98, 1, .80 + .16 * unrest)
    self.halo:SetTint((.76 + .24 * level) * (1 - self.penalty * .38),
        (.69 + .31 * level) * (1 - self.penalty * .44), .90 + .10 * level, 1)
    self.water:SetSize(48 + 9 * unrest, 7 + 3 * unrest)
    self.wake:SetSize(20 + 26 * unrest, 3.7 + 1.3 * unrest)
    self.wake:SetPosition(-1 + 3 * unrest * sin(phase), -26 - 1.4 * unrest)
    self.wake:SetTint(.86, .94, 1, .50 + .35 * unrest)
    for i, band in ipairs(self.bands) do
        local motion = sin(phase + i * 1.45)
        local width = 43 * (1 - unrest * (.12 + .045 * i))
        local height = 4.95 - unrest * (.35 + .36 * i)
        band:SetSize(width, height)
        band:SetPosition(unrest * (DRIFT[i] + motion * (1 + i)), -8.0 - (i - .5) * 4.7 - unrest * .26 * i)
        -- Ripples erase the farthest part of the reflection first.
        local visible = clamp(level * 2 - (i - 1) * .28)
        band:SetTint(.91, .97, 1, (.72 + .20 * level) * visible)
    end
    if self.penalty > 0 then
        self.scar:SetSize(4 + 9 * self.penalty, 5 + 10 * self.penalty)
        self.scar:SetTint(.53, .42, .64, .95)
        if not self.scar.shown then self.scar:Show() end
    elseif self.scar.shown then
        self.scar:Hide()
    end
end

-- Fill from bottom to top so damage sheds the highest remaining petal first.
local PETAL_ANGLES = { 152, -136, 80, -64, 8 }

local function petal(parent, angle, texture, atlas)
    local pivot = parent:AddChild(Widget("PetalPivot"))
    pivot:SetRotation(angle)
    return sprite(pivot, texture or "petal", 26, 32, 0, 14, atlas)
end

local Blossom = Class(Vital, function(self, badge)
    Vital._ctor(self, badge, "KeiBlossom")
    -- Leave 1/8 second between petals when a single hit takes several.
    self.lossrate = 1.6
    -- Sway the artwork together, leaving the mouse target and readout fixed.
    self.flower = self:AddChild(Widget("BlossomSway"))
    local backdrop = self.flower:AddChild(Widget("PetalBackdrop"))
    self.feedback = self.flower:AddChild(Widget("PetalPulse"))
    self.feedback:SetScale(1.05)
    self.feedback:Hide()

    self.petals = {}
    local outlines = {}
    for i, angle in ipairs(PETAL_ANGLES) do
        local blade = petal(self.flower, angle)
        self.petals[i] = {
            base = petal(backdrop, angle),
            blade = blade,
            pivot = blade.parent,
            angle = angle,
            direction = angle > 0 and 1 or -1,
        }
        outlines[i] = petal(self.feedback, angle, "petal_trace", INKS)
    end
    function self.feedback:SetTint(...)
        for _, outline in ipairs(outlines) do outline:SetTint(...) end
    end
end)

function Blossom:OnUpdate(dt)
    local previous = self.time
    Vital.OnUpdate(self, dt)
    if self.time == previous then return end

    -- The flower leans slightly behind its sideways drift.
    local phase = self.time * (2 * math.pi / 4.2)
    self.flower:SetPosition(.6 * sin(phase + .35), 0)
    self.flower:SetRotation(2.5 * sin(phase))
end

local function updatePetal(p, opening, dt)
    if opening > 0 then
        if p.fall or not p.blade.shown then
            p.fall = nil
            p.pivot:SetPosition(0, 0)
            p.pivot:SetRotation(p.angle)
            p.blade:SetTint(1, 1, 1, 1)
            p.blade:Show()
        end
        p.pivot:SetScale(.48 + .52 * opening)
    elseif p.blade.shown then
        -- Loading a wounded character places the petals without playing a hit.
        if not p.fall and dt == 0 then
            p.blade:Hide()
            return
        end
        local t = (p.fall or 0) + dt / .76
        if t >= 1 then
            p.fall = nil
            p.blade:Hide()
        else
            p.fall = t
            p.pivot:SetPosition(p.direction * (7 * t + 4 * sin(t * 4)), -19 * t * t)
            p.pivot:SetRotation(p.angle + p.direction * 85 * t)
            p.pivot:SetScale(.52 - .16 * t)
            p.blade:SetTint(1, .94, .96, 1 - t * t)
        end
    end
end

function Blossom:Paint(level, dt)
    local count = #self.petals
    self.idlemotion = false
    for i, p in ipairs(self.petals) do
        if self.lastpenalty ~= self.penalty then
            -- An empty petal keeps its entire pale silhouette, even at zero health.
            local locked = clamp(self.penalty * count - (count - i))
            p.base:SetTint(.96 - .32 * locked, .89 - .35 * locked, 1 - .20 * locked, .28 + .16 * locked)
        end
        updatePetal(p, clamp(level * count - i + 1), dt)
        if p.fall then self.idlemotion = true end
    end
    self.lastpenalty = self.penalty
end

local scenes = { power = PowerCrystal, stability = Reflection, integrity = Blossom }

return function(badge, kind)
    badge.backing:Hide()
    badge.anim:Hide()
    badge.anim_bonus:Hide()
    badge.circleframe:Hide()
    if badge.circleframe2 then badge.circleframe2:Hide() end
    if badge.topperanim then badge.topperanim:Hide() end
    -- Native pulse timings and warning flags still drive feedback in each scene.
    badge.pulse:GetAnimState():HideSymbol("pulse01")
    badge.warning:GetAnimState():HideSymbol("pulse01")

    local scene = badge.underNumber:AddChild(scenes[kind](badge))
    scene:MoveToBack()
    scene:Paint(1, 0)
    badge.vitalsscene = scene
    local arrow = badge.hungerarrow or badge.sanityarrow
    arrow:SetScale(.72)
    arrow:SetPosition(19, -9)
    return scene
end
