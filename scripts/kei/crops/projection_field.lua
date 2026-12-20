local Plants = require("kei/crops/projection_plants")
local Slots = require("kei/crops/projection_slots")
local Field = {}

-- Map:CanDeployPlantAtPoint uses the centre-to-centre distance. For the
-- machine itself, reserve its smart radius plus half the plant spacing.
local function Capacity(radius, spacing)
    return PI / math.asin(spacing / (2 * radius))
end

function Field.Layout(count, spacing, machine_radius, place)
    local minimum = machine_radius + spacing / 2
    local placed, ring = 0, 0
    while placed < count do
        local n = count - placed
        -- Grow the last ring by at most one row to avoid a lone outer plant.
        if n > Capacity(minimum + spacing, spacing) + .00001 then
            n = math.ceil(Capacity(minimum, spacing) - .00001)
        end
        -- Adjacent plants are separated by a chord, not an arc.
        local radius = n == 1 and minimum or math.max(minimum, spacing / (2 * math.sin(PI / n)))
        for i = 1, n do
            local angle = n == 1 and -PI / 4 or PI / 4 + (i - .5 + ring * .5) * TWOPI / n
            place(placed + i, math.cos(angle) * radius, math.sin(angle) * radius)
        end
        placed, ring = placed + n, ring + 1
        minimum = radius + spacing
    end
    return minimum - spacing
end

-- The emitter draws only the small pools of light under the foliage.
local COLOUR = "kei_projector_ring_colour"
local LEAF_COLOUR = "kei_heartwood_ring_colour"
local SCALE = "kei_projector_ring_scale"
local LIFETIME = 86400
local CENTER_HEIGHT = 1.05
local function InitEnvelopes()
    EnvelopeManager:AddColourEnvelope(COLOUR, {
        { 0, { .4, .65, .8, .45 } }, { 1, { .4, .65, .8, .45 } },
    })
    EnvelopeManager:AddColourEnvelope(LEAF_COLOUR, {
        { 0, { .48, .92, .46, .48 } }, { 1, { .48, .92, .46, .48 } },
    })
    for i, size in ipairs({ .8, 1.05, 1.55 }) do
        EnvelopeManager:AddVector2Envelope(SCALE .. i, {
            { 0, { size, size } }, { 1, { size, size } },
        })
    end
    InitEnvelopes = nil
end

local function Clear(inst)
    local field = inst._kei_plant_fx
    if field then
        inst._kei_plant_fx = nil
        inst.VFXEffect:ClearAllParticles(0)
        if field.center and field.center:IsValid() then field.center:Remove() end
        for _, fx in ipairs(field) do
            if fx:IsValid() then fx:Remove() end
        end
    end
end

-- Local draw nodes only, like a placement preview. Never call the plant
-- prefab, its deploy function, or attach networking, physics or components.
local function MakeSprite(inst, field, x, z, center)
    local fx = CreateEntity("kei_projection_fx")
    fx.persists = false
    fx.entity:AddTransform()
    fx.entity:AddAnimState()
    fx:AddTag("FX")
    fx:AddTag("NOCLICK")
    fx:AddTag("DECOR")
    fx:AddTag("NOBLOCK")
    inst:AddChild(fx)
    fx.Transform:SetPosition(x, center and CENTER_HEIGHT or 0, z)
    if field.visual.twofaced then fx.Transform:SetTwoFaced() end
    -- Preserve the planted prefab's scale at every stage, including rain bamboo.
    local scale = field.visual.scale
    if scale then fx.Transform:SetScale(scale, scale, scale) end
    local anim = fx.AnimState
    anim:SetBank(field.bank)
    if field.skin ~= "" and field.skin ~= field.build then
        anim:SetSkin(field.skin, field.build)
    else
        anim:SetBuild(field.build)
    end
    anim:Hide("snow")
    if center then
        anim:SetFinalOffset(2)
        anim:SetLightOverride(1)
    else
        -- Use normal world depth at each plant's feet as the camera rotates.
        anim:SetLightOverride(.38)
    end
    return fx
end

-- Recolour existing sprites in place. A sweeper must not restart the plant
-- animation, replace the source art, change the ring layout or reset growth.
local function SetPalette(inst, field, wood)
    inst.VFXEffect:SetColourEnvelope(0, wood and LEAF_COLOUR or COLOUR)
    for _, fx in ipairs(field) do
        if wood then
            fx.AnimState:SetAddColour(.045, .14, .065, 0)
        else
            fx.AnimState:SetAddColour(.025, .12, .16, 0)
        end
    end
    field.wood = wood
end

-- The soil centre in the stump's case symbol, in the same units as the
-- light pool in the animation. Follow the art as the camera turns or tilts.
local SOIL_X, SOIL_Y = 1024 * .194, 864 * .194
local PLANT_TO_CASE = 150 / 1.28 -- animation units per world unit / projector scale
local ROOT_INSET = 7 -- let the root tips overlap the middle of the lit soil

local function ShowPreview(inst, field, name)
    local fx = field.center
    local anim = fx.AnimState
    if field.reveal then
        field.reveal:Cancel()
        field.reveal = nil
    end
    if not field.wood then
        if fx.Follower then fx.Follower:StopFollowing() end
        fx.Transform:SetPosition(0, CENTER_HEIGHT, 0)
        anim:SetMultColour(.06, .54, 1, .75)
        anim:SetAddColour(.015, .33, .72, 0)
        return
    end

    if not fx.Follower then fx.entity:AddFollower() end
    -- Each clip has a different amount of root below its pivot. Measure
    -- once so swaying branches cannot move the base or change its scale.
    if field.root_clip ~= name then
        local _, _, _, bottom = anim:GetVisualBB()
        field.root_y = SOIL_Y + ROOT_INSET - bottom * (field.visual.scale or 1) * PLANT_TO_CASE
        field.root_clip = name
    end
    fx.Follower:FollowSymbol(inst.GUID, "case", SOIL_X, field.root_y, 0, false, false)
    anim:SetAddColour(.02, .34, .42, 0)
    -- The first rings appear before the seedling emerges on frames 5..22.
    local function Reveal()
        local host = inst.AnimState
        local t = host:IsCurrentAnimation("working_pre")
            and math.clamp((host:GetCurrentAnimationTime() / FRAMES - 5) / 17, 0, 1) or 1
        t = t * t * (3 - 2 * t)
        fx.Follower:SetOffset(SOIL_X, field.root_y + 14 * (1 - t), 0)
        anim:SetMultColour(.13, .95, .85, .85 * t)
        if t == 1 and field.reveal then
            field.reveal:Cancel()
            field.reveal = nil
        end
        return t
    end
    if Reveal() < 1 then field.reveal = fx:DoPeriodicTask(FRAMES, Reveal) end
end

local BERRIES = { "berries", "berriesmore", "berriesmost" }
local OPACITY = { .54, .63, .72 }
local function SetStage(inst, field, stage)
    local v = field.visual
    local name = type(v.anim) == "table" and v.anim[stage] or v.anim or "idle"
    -- The centre is a display of the input. It never counts towards the yield.
    for i = 0, #field do
        local fx = i == 0 and field.center or field[i]
        local anim = fx.AnimState
        if i ~= 0 then
            anim:SetMultColour(field.wood and .88 or .82, .99, field.wood and .85 or 1, OPACITY[stage])
        end
        if v.berries then
            for j, layer in ipairs(BERRIES) do
                if stage > 1 and j == stage then anim:Show(layer) else anim:Hide(layer) end
            end
        end
        if v.fruit then
            if stage == 3 then anim:Show(v.fruit) else anim:Hide(v.fruit) end
        end
        if not anim:IsCurrentAnimation(name) then
            anim:PlayAnimation(name, true)
            local frames = anim:GetCurrentAnimationNumFrames()
            if frames and frames > 1 then anim:SetFrame((i * 17) % frames) end
        end
    end
    ShowPreview(inst, field, name)
    field.stage = stage
end

local function Refresh(inst)
    local count, stage = inst._projection_count:value(), inst._projection_stage:value()
    local style = inst._kei_device_style
    local wood = inst[style.FLAG]:value()
    -- The new bank shows a seed at stage one. The existing replicated stage
    -- supplies its two later shapes, including after a power cut or late join.
    local mark = wood and stage > 1 and stage or nil
    if inst._kei_growth_mark ~= mark then
        inst._kei_growth_mark = mark
        if mark then
            inst.AnimState:OverrideSymbol("growth", style.BUILD, "mark" .. mark)
        else
            inst.AnimState:ClearOverrideSymbol("growth")
        end
    end
    local spacing = inst._projection_spacing:value()
    local input = inst._projection_input:value()
    if not inst._kei_powered:value() or count == 0 or stage == 0 or spacing <= 0 or input == "" or inst:IsAsleep() then
        return Clear(inst)
    end

    local visual = Plants.Visual(input)
    local bank, build = inst._projection_bank:value(), inst._projection_build:value()
    local skin = inst._projection_skin:value()
    -- Dug plants share their build with the live plant. A cutting, seed or
    -- other item may need an explicitly registered planted bank and build.
    if visual.bank and hash(visual.bank) ~= bank then
        bank, build, skin = visual.bank, visual.build or visual.bank, ""
    elseif visual.build then
        build = visual.build
    end
    if bank == 0 or build == "" then return Clear(inst) end

    local field = inst._kei_plant_fx
    if not field or #field ~= count or field.spacing ~= spacing or field.visual ~= visual
        or field.bank ~= bank or field.build ~= build or field.skin ~= skin then
        Clear(inst)
        field = { spacing = spacing, visual = visual, bank = bank, build = build, skin = skin }
        inst._kei_plant_fx = field
        field.center = MakeSprite(inst, field, 0, 0, true)
        local effect = inst.VFXEffect
        effect:SetScaleEnvelope(0, SCALE .. (spacing < 1 and 1 or spacing < 1.5 and 2 or 3))
        local radius = Field.Layout(count, spacing, inst.deploy_smart_radius, function(i, x, z)
            field[i] = MakeSprite(inst, field, x, z)
            effect:AddParticleUV(0, LIFETIME, x, .035, z, 0, 0, 0, 0, 0)
        end)
        effect:SetRadius(0, radius + 2)
    end
    local changed = field.wood ~= wood
    if changed then SetPalette(inst, field, wood) end
    if changed or field.stage ~= stage then SetStage(inst, field, stage) end
end

-- Both banks have the same frames. Restore the current time and the queued
-- landing, startup or shutdown destination without calling SetPowerState.
function Field.Swap(inst, bank)
    local anim = inst.AnimState
    local clip = anim:IsCurrentAnimation("place") and "place"
        or anim:IsCurrentAnimation("working_pre") and "working_pre"
        or anim:IsCurrentAnimation("working_loop") and "working_loop"
        or anim:IsCurrentAnimation("working_pst") and "working_pst"
        or "idle"
    local nextclip = clip == "working_pre" and "working_loop"
        or (clip == "place" or clip == "working_pst") and "idle"
    local time = anim:GetCurrentAnimationTime()
    anim:SetBankAndPlayAnimation(bank, clip, not nextclip)
    anim:SetBuild(bank)
    if time and time > 0 then anim:SetTime(time) end
    if nextclip then anim:PushAnimation(nextclip, true) end
    anim:SetSymbolLightOverride("glow", .85)
    if bank == inst._kei_device_style.BUILD then
        anim:SetSymbolLightOverride("growth", .95)
    end
    if not TheNet:IsDedicated() then Refresh(inst) end
end

function Field.SetUp(inst, texture, shader)
    if InitEnvelopes then InitEnvelopes() end
    local effect = inst.entity:AddVFXEffect()
    effect:InitEmitters(1)
    effect:SetRenderResources(0, resolvefilepath(texture), shader)
    effect:SetUVFrameSize(0, 1, 1)
    effect:SetMaxNumParticles(0, Slots.MAX_PLANTS)
    effect:SetMaxLifetime(0, LIFETIME)
    effect:SetColourEnvelope(0, COLOUR)
    effect:SetScaleEnvelope(0, SCALE .. 2)
    effect:SetBlendMode(0, BLENDMODE.Premultiplied)
    effect:SetFollowEmitter(0, true)
    effect:SetKillOnEntityDeath(0, true)
    effect:SetLayer(0, LAYER_WORLD_BACKGROUND)
    effect:SetSortOrder(0, 0)
    effect:SetSortOffset(0, 0)
    inst:ListenForEvent("keiprojectiondirty", Refresh)
    inst:ListenForEvent(inst._kei_device_style.DIRTY, Refresh)
    inst.OnEntitySleep = Clear
    inst.OnEntityWake = Refresh
    inst:DoTaskInTime(0, Refresh)
end

return Field
