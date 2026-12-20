local MAX_MOTES = 26
local BEAM_LENGTH = 4.35
local BEAM_RADIUS = 2.15
local MOTE_ANIMATION_TIME = 1.7
-- 收集图案每 42 帧有一波抵达中心。捕捞用相同节拍向上聚拢。
local INTAKE_PERIOD = 42 * FRAMES
local INTAKE_SURGE = 33 * FRAMES

local function CreateLocalFX(parent)
    local inst = CreateEntity()
    inst.entity:AddTransform()
    inst.entity:SetCanSleep(TheWorld.ismastersim)
    inst:AddTag("FX")
    inst:AddTag("NOCLICK")
    inst.persists = false
    parent:AddChild(inst)
    return inst
end

local function CreateMote(field)
    local mote = CreateLocalFX(field)
    mote.entity:AddAnimState()
    mote.AnimState:SetBank("kei_projector_beams")
    mote.AnimState:SetBuild("kei_projector_beams")
    mote.AnimState:SetLightOverride(1)
    -- 粒子位于地面图案与机身之间，转动视角时也由旋翼和机腹遮住。
    mote.AnimState:SetLayer(LAYER_WORLD_BACKGROUND)
    mote.AnimState:SetSortOrder(2)
    local colour = field.projection.colour
    if field.projection.accent ~= nil and #field.active % 3 == 2 then
        colour = field.projection.accent
    end
    mote.colour = colour
    return mote
end

-- depth 为距出光口的相对深度。上行、下行沿同一束微光反向运动。
local function PositionMote(mote, depth, aperture_height, cutoff)
    local spread = .035 + .965 * depth
    local y = aperture_height - mote.height * depth * (.82 + .18 * depth)
    local alpha = math.clamp(1 + (y - cutoff) / .22, 0, 1)
    if alpha ~= mote.alpha then
        mote.alpha = alpha
        local c = mote.colour
        mote.AnimState:SetMultColour(c[1], c[2], c[3], alpha * (c[4] or 1))
    end
    local turn = depth * mote.turn
    mote.Transform:SetPosition(
        (mote.start_x - turn * mote.start_z) * spread, y,
        (mote.start_z + turn * mote.start_x) * spread)
end

local function EmitMote(field, aperture_height)
    local mote = table.remove(field.idle)
    if mote == nil then
        if #field.active >= MAX_MOTES then
            return
        end
        mote = CreateMote(field)
    end

    local angle = math.random() * 2 * PI
    local radius = BEAM_RADIUS * math.sqrt(math.random())
    mote.start_x = radius * math.cos(angle)
    mote.start_z = radius * math.sin(angle)
    mote.turn = GetRandomMinMax(-.22, .22)
    mote.height = BEAM_LENGTH * GetRandomMinMax(.96, 1.03)
    mote.life = GetRandomMinMax(1.20, 1.55)
    mote.age = 0
    local size = GetRandomMinMax(.72, 1.22)
    mote.AnimState:SetScale(size, field.rising and size or -size)
    mote.AnimState:SetDeltaTimeMultiplier(MOTE_ANIMATION_TIME / mote.life)
    mote.AnimState:PlayAnimation("beam_mote")
    PositionMote(mote, field.rising and 1 or 0, aperture_height, field.cutoff)
    mote:Show()
    table.insert(field.active, mote)
end

local function UpdateMotes(field, dt)
    local _, height = field.drone.Transform:GetWorldPosition()
    local aperture_height = height + .24
    for i = #field.active, 1, -1 do
        local mote = field.active[i]
        mote.age = mote.age + dt
        local t = mote.age / mote.life
        if t >= 1 then
            mote:Hide()
            table.remove(field.active, i)
            table.insert(field.idle, mote)
        else
            PositionMote(mote, field.rising and 1 - t or t, aperture_height, field.cutoff)
        end
    end

    local rate = 15
    if field.projection.motes == "intake" then
        field.intake_phase = (field.intake_phase + dt) % INTAKE_PERIOD
        rate = field.intake_phase >= INTAKE_SURGE and 21 or 9
    end
    field.pending = field.pending + dt * rate
    while field.pending >= 1 do
        EmitMote(field, aperture_height)
        field.pending = field.pending - 1
    end
end

return function(decal, drone, projection)
    if projection.motes == nil then return end
    local field = CreateLocalFX(decal)
    field.cutoff = math.huge
    field.drone = drone
    field.projection = projection
    field.rising = projection.motes ~= "down"
    field.intake_phase = 0
    field.active = {}
    field.idle = {}
    field.pending = 0
    field:AddComponent("updatelooper")
    field.components.updatelooper:AddOnUpdateFn(UpdateMotes)
    return field
end
