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

    -- Keep a steady mouse target, including the gaps between petals and ripples.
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
    self.reservoir:SetLevel(value, penalty)
    self.penalty, self.bonus = penalty, bonus
    if self.hasreading then
        if self.OnLoss and value < self.target then
            self:OnLoss(self.target, value)
        end
    else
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
    local step = math.min(dt * 3.5, math.abs(self.target - self.level))
    self.level = self.level + (self.target >= self.level and step or -step)
    if self.idlemotion or step > 0 or self.dropping then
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
local POWER_SPARKS = {
    { x = -13, phase = 0.00, size = 12 },
    { x = 14,  phase = 0.38, size = 10 },
    { x = -3,  phase = 0.72, size = 9  },
}

local PowerCrystal = Class(Vital, function(self, badge)
    Vital._ctor(self, badge, "KeiPowerCrystal")
    self.idlemotion = true
    self.feedback = sprite(self, "power_shell", POWER_SIZE + 6, POWER_SIZE + 6, 0, 0, POWER_ATLAS)
    self.feedback:Hide()

    self.body = self:AddChild(Widget("PowerBody"))
    self.ring_back = sprite(self.body, "power_ring_back", POWER_SIZE, POWER_SIZE, 0, 0, POWER_ATLAS)
    self.shell = sprite(self.body, "power_shell", POWER_SIZE, POWER_SIZE, 0, 0, POWER_ATLAS)
    self.reservoir = self.body:AddChild(Reservoir(-25.2, 25.2))
    sprite(self.reservoir.liquid, "power_ink", POWER_SIZE, POWER_SIZE, 0, 0, POWER_ATLAS)
    sprite(self.reservoir.surface, "power_edge", POWER_SIZE, POWER_SIZE, 0, 0, POWER_ATLAS)
    self.ring_front = sprite(self.body, "power_ring_front", POWER_SIZE, POWER_SIZE, 0, 0, POWER_ATLAS)

    self.sparks = {}
    for i, spec in ipairs(POWER_SPARKS) do
        self.sparks[i] = sprite(self.body, "power_spark", spec.size, spec.size, spec.x, 0, POWER_ATLAS)
        self.sparks[i]:Hide()
    end
end)

function PowerCrystal:Paint(level)
    local t = self.time
    local bob = 1.6 * sin(t * 2.4)
    self.body:SetPosition(0, bob)
    self.feedback:SetPosition(0, bob)

    local ring_rot = 4.0 * sin(t * 2.4 + .5) * (.35 + .65 * level)
    local ring_alpha = .35 + .65 * level
    local ring_r, ring_g, ring_b = 1, .55 + .45 * level, .72 + .28 * level
    if level > 0 and level <= .20 then
        local pulse = .5 + .5 * sin(t * 7.2)
        ring_r, ring_g, ring_b = 1, .35 + .30 * pulse, .55 + .20 * pulse
        ring_alpha = .65 + .35 * pulse
    end
    self.ring_back:SetRotation(ring_rot)
    self.ring_front:SetRotation(ring_rot)
    self.ring_back:SetTint(ring_r, ring_g, ring_b, ring_alpha)
    self.ring_front:SetTint(ring_r, ring_g, ring_b, ring_alpha)

    local speed = .36 + (self.bonus > 0 and .22 or 0)
    local show_sparks = level > .15
    for i, spec in ipairs(POWER_SPARKS) do
        local spark = self.sparks[i]
        if show_sparks then
            local p = (t * speed + spec.phase) % 1
            local alpha = (p < .2 and p / .2 or (p > .7 and (1 - p) / .3 or 1)) * math.min(1, level * 1.4)
            spark:SetPosition(spec.x + 1.5 * sin(p * 6.28), -16 + 34 * p)
            spark:SetTint(1, 1, 1, alpha)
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
    self.panes = {
        dry, self.halo,
        sprite(self.reservoir.liquid, "halo_ink", 50, 40, 0, 0, INKS),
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

-- The lowest petal holds the last drop. The remaining petals open on alternating sides.
local PETAL_ANGLES = { 172, 28, -116, 100, -44 }
local HUB_Y = 9

local function petalJoint(parent, texture, atlas)
    local joint = parent:AddChild(Widget("PetalJoint"))
    joint:SetPosition(0, HUB_Y)
    return { joint = joint, blade = sprite(joint, texture or "petal", 19, 24, 0, 0, atlas) }
end

local Blossom = Class(Vital, function(self, badge)
    Vital._ctor(self, badge, "KeiBlossom")
    self.feedback = sprite(self, "sprig", 38, 51, -3.1, -11.5)
    self.feedback:Hide()
    self.stem = sprite(self, "sprig", 32, 46, -3.1, -11.5)
    self.petals = {}
    for i = 1, #PETAL_ANGLES do
        self.petals[i] = petalJoint(self, "petal_dry", INKS)
    end
    self.reservoir = self:AddChild(Reservoir(-13, 31))
    for _, petal in ipairs(self.petals) do
        petal.ink = petalJoint(self.reservoir.liquid, "petal_ink", INKS)
        petal.edge = petalJoint(self.reservoir.surface, "petal_edge", INKS)
        petal.limit = petalJoint(self.reservoir.limit, "petal_limit", INKS)
    end
    sprite(self, "pollen", 8, 8, 0, HUB_Y)
    self.falling = {}
    for i = 1, 2 do
        self.falling[i] = petalJoint(self)
        self.falling[i].joint:Hide()
    end
    self.nextdrop = 1
end)

local function openPetal(petal, index, opening)
    local width = 6 + 13 * opening
    local length = 7 + 17 * opening
    petal.blade:SetSize(width, length)
    petal.blade:SetPosition(0, length * .44)
    petal.joint:SetRotation(PETAL_ANGLES[index] + (1 - opening) * 14)
end

local function showPetal(petal, show)
    if petal.joint.shown ~= show then
        if show then petal.joint:Show() else petal.joint:Hide() end
    end
end

function Blossom:OnLoss(previous, value)
    local count = math.ceil(previous * 5)
    if count <= math.ceil(value * 5) then return end
    local fall = self.falling[self.nextdrop]
    self.nextdrop = 3 - self.nextdrop
    self.dropping = true
    fall.age = 0
    fall.angle = PETAL_ANGLES[count]
    fall.joint:Show()
    fall.joint:SetPosition(0, HUB_Y)
    openPetal(fall, count, clamp(previous * 5 - count + 1) * .55 + .45)
end

function Blossom:Paint(level, dt)
    for i, petal in ipairs(self.petals) do
        local opening = clamp(level * #PETAL_ANGLES - i + 1)
        local alive = opening > 0
        local spread = (i == 1 or not alive) and 1 or .42 + .58 * opening
        if petal.spread ~= spread or petal.alive ~= alive then
            if petal.alive ~= alive then
                petal.blade:SetTexture(INKS, alive and "petal_dry.tex" or "petal_trace.tex")
            end
            petal.spread, petal.alive = spread, alive
            -- The dry paper, pigment, surface and veins must move as one petal.
            openPetal(petal, i, spread)
            openPetal(petal.ink, i, spread)
            openPetal(petal.edge, i, spread)
            openPetal(petal.limit, i, spread)
        end
        showPetal(petal.ink, alive)
        showPetal(petal.edge, alive)
        local wilt = clamp(self.penalty * 5 - (5 - i))
        if alive then
            petal.blade:SetTint(1, 1, 1, .84 + .16 * opening)
            petal.ink.blade:SetTint(1, .65 + .35 * level, .82 + .18 * level, 1)
        elseif wilt > 0 then
            petal.blade:SetTint(.77, .67, .79, .46 + .30 * wilt)
        else
            -- A shed petal leaves a faint vein tracing around the empty part.
            petal.blade:SetTint(.91, .88, .96, math.min(.46, level * 3))
        end
    end
    self.stem:SetTint(.66 + .34 * level, .62 + .38 * level, .72 + .28 * level, 1)
    self.dropping = false
    for _, fall in ipairs(self.falling) do
        if fall.age then
            fall.age = fall.age + dt
            local p = fall.age / .88
            if p >= 1 then
                fall.age = nil
                fall.joint:Hide()
            else
                self.dropping = true
                fall.joint:SetPosition(9 * sin(p * 3.7) + 7 * p, HUB_Y - 39 * p * p)
                fall.joint:SetRotation(fall.angle + 93 * p)
                fall.blade:SetTint(1, .94, .96, 1 - p * p)
            end
        end
    end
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
