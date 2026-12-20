local Widget = require("widgets/widget")
local Image = require("widgets/image")

local BG_ATLAS = "images/inventoryimages/kei_protocol_backgrounds.xml"
local FX_ATLAS = "images/inventoryimages/kei_protocol_bg_fx.xml"
local SHEEN_FRAME_COUNT = 10
local SHEEN_TEXTURES = {}
for i = 1, SHEEN_FRAME_COUNT do
    SHEEN_TEXTURES[i] = string.format("sheen_%02d.tex", i)
end

local function HsvToRgb(h, s, v)
    h = (h % 1) * 6
    local c = v * s
    local x = c * (1 - math.abs((h % 2) - 1))
    local m = v - c
    local r, g, b
    if h < 1 then
        r, g, b = c, x, 0
    elseif h < 2 then
        r, g, b = x, c, 0
    elseif h < 3 then
        r, g, b = 0, c, x
    elseif h < 4 then
        r, g, b = 0, x, c
    elseif h < 5 then
        r, g, b = x, 0, c
    else
        r, g, b = c, 0, x
    end
    return r + m, g + m, b + m
end

local function Lerp(a, b, t)
    return a + (b - a) * t
end

local TIER_SPECS = {
    white = {
        base_tex = "protocol_bg_white.tex",
        sheen_period = 4.6,
        sheen_duration = 0.72,
        sheen_alpha = 0.24,
        sheen_color = { 0.90, 0.95, 1.00 },
        rim_min = 0.00,
        rim_max = 0.14,
        rim_speed = 1.4,
        rim_color = { 0.85, 0.90, 0.98 },
        star_min = 0.04,
        star_max = 0.45,
        star_speed = 1.8,
        star_a_color = { 0.95, 0.97, 1.00 },
        star_b_color = { 0.88, 0.93, 1.00 },
    },
    blue = {
        base_tex = "protocol_bg_blue.tex",
        sheen_period = 3.6,
        sheen_duration = 0.72,
        sheen_alpha = 0.36,
        sheen_color = { 0.56, 0.90, 1.00 },
        rim_min = 0.04,
        rim_max = 0.28,
        rim_speed = 1.9,
        rim_color = { 0.45, 0.85, 1.00 },
        star_min = 0.08,
        star_max = 0.68,
        star_speed = 2.3,
        star_a_color = { 0.68, 0.95, 1.00 },
        star_b_color = { 0.52, 0.88, 1.00 },
    },
    gold = {
        base_tex = "protocol_bg_gold.tex",
        sheen_period = 2.8,
        sheen_duration = 0.70,
        sheen_alpha = 0.48,
        sheen_color = { 1.00, 0.91, 0.54 },
        rim_min = 0.08,
        rim_max = 0.44,
        rim_speed = 2.4,
        rim_color = { 1.00, 0.82, 0.36 },
        star_min = 0.12,
        star_max = 0.84,
        star_speed = 2.9,
        star_a_color = { 1.00, 0.94, 0.64 },
        star_b_color = { 1.00, 0.86, 0.46 },
    },
    purple = {
        base_tex = "protocol_bg_purple.tex",
        sheen_period = 2.2,
        sheen_duration = 0.68,
        sheen_alpha = 0.60,
        sheen_color = { 0.96, 0.72, 1.00 },
        sheen_color_alt = { 0.76, 0.48, 1.00 },
        rim_min = 0.16,
        rim_max = 0.62,
        rim_speed = 3.0,
        rim_color = { 0.86, 0.46, 1.00 },
        rim_color_alt = { 1.00, 0.58, 0.96 },
        star_min = 0.18,
        star_max = 1.00,
        star_speed = 3.4,
        star_a_color = { 1.00, 0.78, 1.00 },
        star_b_color = { 0.88, 0.62, 1.00 },
        extra_stars = true,
    },
    life = {
        base_tex = "protocol_bg_life.tex",
        sheen_period = 2.5,
        sheen_duration = 0.72,
        sheen_alpha = 0.50,
        rim_min = 0.14,
        rim_max = 0.50,
        rim_speed = 2.4,
        star_min = 0.14,
        star_max = 0.92,
        star_speed = 2.8,
        rainbow = true,
        hue_speed = 0.22,
        extra_stars = true,
    },
}

local KeiProtocolBackground = Class(Widget, function(self, tier, size)
    Widget._ctor(self, "KeiProtocolBackground")
    self.tier = TIER_SPECS[tier] ~= nil and tier or "white"
    self.spec = TIER_SPECS[self.tier]
    self.size = size or 64
    self.phase = math.random() * 6.2831853
    self.elapsed = self.phase
    self._last_sheen_frame = 0

    local function MakeLayer(atlas, tex)
        local img = self:AddChild(Image(atlas, tex))
        img:SetSize(self.size, self.size)
        img:SetClickable(false)
        return img
    end

    self.base = MakeLayer(BG_ATLAS, self.spec.base_tex)
    self.sheen = MakeLayer(FX_ATLAS, SHEEN_TEXTURES[1])
    self.sheen:Hide()
    self.rim_glow = MakeLayer(FX_ATLAS, "rim_glow.tex")
    self.sparkle_a = MakeLayer(FX_ATLAS, "sparkle_a.tex")
    self.sparkle_b = MakeLayer(FX_ATLAS, "sparkle_b.tex")
    if self.spec.extra_stars then
        self.sparkle_c = MakeLayer(FX_ATLAS, "sparkle_c.tex")
    end

    self:SetClickable(false)
    self:UpdateVisuals(0)
    self:StartUpdating()
end)

function KeiProtocolBackground:UpdateVisuals(t)
    local spec = self.spec

    -- 1. Diagonal holographic sheen sweep
    local cycle = t % spec.sheen_period
    if cycle < spec.sheen_duration then
        local progress = cycle / spec.sheen_duration
        local frame = math.min(SHEEN_FRAME_COUNT, math.max(1, math.floor(progress * SHEEN_FRAME_COUNT) + 1))
        if frame ~= self._last_sheen_frame then
            self._last_sheen_frame = frame
            self.sheen:SetTexture(FX_ATLAS, SHEEN_TEXTURES[frame])
            self.sheen:SetSize(self.size, self.size)
        end
        -- Smooth fade in/out at sweep ends
        local envelope = math.sin(progress * math.pi)
        local sr, sg, sb
        if spec.rainbow then
            sr, sg, sb = HsvToRgb((t * spec.hue_speed + progress * 0.35) % 1, 0.42, 1.0)
        elseif spec.sheen_color_alt ~= nil then
            local mix = 0.5 + 0.5 * math.sin(t * 2.2)
            sr = Lerp(spec.sheen_color[1], spec.sheen_color_alt[1], mix)
            sg = Lerp(spec.sheen_color[2], spec.sheen_color_alt[2], mix)
            sb = Lerp(spec.sheen_color[3], spec.sheen_color_alt[3], mix)
        else
            sr, sg, sb = spec.sheen_color[1], spec.sheen_color[2], spec.sheen_color[3]
        end
        self.sheen:SetTint(sr, sg, sb, spec.sheen_alpha * envelope)
        self.sheen:Show()
    else
        if self.sheen.shown then
            self.sheen:Hide()
        end
    end

    -- 2. Breathing neon rim aura
    local rim_wave = 0.5 + 0.5 * math.sin(t * spec.rim_speed)
    local rim_alpha = Lerp(spec.rim_min, spec.rim_max, rim_wave)
    local rr, rg, rb
    if spec.rainbow then
        rr, rg, rb = HsvToRgb((t * spec.hue_speed) % 1, 0.55, 1.0)
    elseif spec.rim_color_alt ~= nil then
        local mix = 0.5 + 0.5 * math.sin(t * 1.7 + 1.0)
        rr = Lerp(spec.rim_color[1], spec.rim_color_alt[1], mix)
        rg = Lerp(spec.rim_color[2], spec.rim_color_alt[2], mix)
        rb = Lerp(spec.rim_color[3], spec.rim_color_alt[3], mix)
    else
        rr, rg, rb = spec.rim_color[1], spec.rim_color[2], spec.rim_color[3]
    end
    self.rim_glow:SetTint(rr, rg, rb, rim_alpha)

    -- 3. Twinkling corner pixel stars (out of phase for organic shimmer)
    local wave_a = (0.5 + 0.5 * math.sin(t * spec.star_speed)) ^ 1.6
    local wave_b = (0.5 + 0.5 * math.sin(t * spec.star_speed + 2.4)) ^ 1.6
    local alpha_a = Lerp(spec.star_min, spec.star_max, wave_a)
    local alpha_b = Lerp(spec.star_min, spec.star_max, wave_b)

    if spec.rainbow then
        local ar, ag, ab = HsvToRgb((t * spec.hue_speed + 0.88) % 1, 0.45, 1.0)
        local br, bg, bb = HsvToRgb((t * spec.hue_speed + 0.52) % 1, 0.45, 1.0)
        self.sparkle_a:SetTint(ar, ag, ab, alpha_a)
        self.sparkle_b:SetTint(br, bg, bb, alpha_b)
    else
        self.sparkle_a:SetTint(spec.star_a_color[1], spec.star_a_color[2], spec.star_a_color[3], alpha_a)
        self.sparkle_b:SetTint(spec.star_b_color[1], spec.star_b_color[2], spec.star_b_color[3], alpha_b)
    end

    if self.sparkle_c ~= nil then
        local wave_c = (0.5 + 0.5 * math.sin(t * (spec.star_speed * 1.15) + 4.3)) ^ 2.0
        local alpha_c = Lerp(spec.star_min * 0.5, spec.star_max * 0.88, wave_c)
        if spec.rainbow then
            local cr, cg, cb = HsvToRgb((t * spec.hue_speed + 0.28) % 1, 0.42, 1.0)
            self.sparkle_c:SetTint(cr, cg, cb, alpha_c)
        else
            self.sparkle_c:SetTint(spec.star_a_color[1], spec.star_a_color[2], spec.star_a_color[3], alpha_c)
        end
    end
end

function KeiProtocolBackground:OnUpdate(dt)
    if not self.shown then
        return
    end
    self.elapsed = self.elapsed + (dt or 0)
    self:UpdateVisuals(self.elapsed)
end

return KeiProtocolBackground
