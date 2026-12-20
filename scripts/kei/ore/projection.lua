local Ore = require("kei/ore/catalog")
local Site = require("kei/ore/site")
local BANK = "kei_ore_reconstructor"
local Projection = {}
-- The floor uses the map's projection, like the Star Ring. The four blue
-- sockets lie on a 170 px radius within the 200 px footprint.
local SCALE = Site.RADIUS * 150 / 200
local OFFSET = 170 * SCALE / (150 * math.sqrt(2))
local SOCKETS = {
    { -OFFSET,  OFFSET,   45 },
    { -OFFSET, -OFFSET,  -45 },
    {  OFFSET, -OFFSET, -135 },
    {  OFFSET,  OFFSET,  135 },
}

local function AttachDeck(inst, placer)
    inst.AnimState:SetScale(SCALE, SCALE)
    inst.AnimState:SetOrientation(ANIM_ORIENTATION.OnGround)
    inst.AnimState:SetLayer(LAYER_BACKGROUND)
    inst.AnimState:SetSortOrder(3)
    if TheNet:IsDedicated() then return end

    local towers = {}
    for i, seat in ipairs(SOCKETS) do
        local tower = CreateEntity()
        tower.entity:SetCanSleep(TheWorld.ismastersim)
        tower.entity:AddTransform()
        tower.entity:AddAnimState()
        inst:AddChild(tower)
        tower.persists = false
        tower:AddTag("FX")
        tower.Transform:SetPosition(seat[1], 0, seat[2])
        tower.Transform:SetEightFaced()
        tower.Transform:SetRotation(seat[3])
        tower.AnimState:SetBank(BANK)
        tower.AnimState:SetBuild(BANK)
        tower.AnimState:SetScale(SCALE, SCALE)
        -- Sort each upright at its foot alongside the sample and players.
        -- The deck stays on the ground as the camera moves around the pad.
        tower.AnimState:SetLayer(LAYER_WORLD)
        tower.AnimState:SetSymbolLightOverride("glow", .9)
        tower.AnimState:SetSymbolLightOverride("emitter", 1)
        tower.AnimState:PlayAnimation("arm_idle", true)
        if placer then
            tower:AddTag("NOCLICK")
            inst.components.placer:LinkEntity(tower)
        else
            tower.client_forward_target = inst
        end
        towers[i] = tower
    end
    if not placer then
        inst.highlightchildren = towers
        inst._ore_towers = towers
    end
end

local function PlayTowers(inst, pose, loop)
    for _, tower in ipairs(inst._ore_towers) do
        tower.AnimState:PlayAnimation("arm_" .. pose)
        tower.AnimState:PushAnimation("arm_" .. loop, true)
    end
end

function Projection.Place(inst)
    AttachDeck(inst, true)
    local placer = inst.components.placer
    -- This site has its own four-tile grid, independent of the small-item grid.
    placer.onbuilderset = function()
        placer.axisalignedplacementallowedbyitem = false
        placer.axisalignedplacement = false
    end
    placer.onupdatetransform = function(ghost)
        ghost.Transform:SetPosition(Site.Center(ghost:GetPosition()):Get())
    end
    -- Vanilla terrain outlines rotate with the map. Link all four to the
    -- same placement tint so a blocked quadrant invalidates the whole pad.
    for dx = -HALF_TILE_SCALE, HALF_TILE_SCALE, TILE_SCALE do
        for dz = -HALF_TILE_SCALE, HALF_TILE_SCALE, TILE_SCALE do
            local outline = SpawnPrefab("tile_outline")
            inst:AddChild(outline)
            outline.Transform:SetPosition(dx, 0, dz)
            outline.AnimState:SetSortOrder(5)
            placer:LinkEntity(outline)
        end
    end
end

-- These are local draw nodes. Only the final deposit has physics, gameplay
-- components, a map icon, or any native mine/respawn behaviour.
local function Sprite(inst, bank, build, clip, leadin)
    local fx = CreateEntity("kei_ore_projection_fx")
    fx.persists = false
    fx.entity:AddTransform()
    fx.entity:AddAnimState()
    fx:AddTag("FX")
    fx:AddTag("NOCLICK")
    fx:AddTag("NOBLOCK")
    fx:AddTag("DECOR")
    inst:AddChild(fx)
    fx.Transform:SetPosition(0, 0, 0)
    fx.AnimState:SetBank(bank)
    fx.AnimState:SetBuild(build)
    if leadin then
        fx.AnimState:PlayAnimation(clip .. "_pre")
        fx.AnimState:PushAnimation(clip, true)
    else
        fx.AnimState:PlayAnimation(clip, true)
    end
    fx.AnimState:SetLightOverride(.9)
    return fx
end

-- Each beam lies in a horizontal plane through the focus. Intersect the
-- camera-to-lens line with that plane so both ends project exactly onto
-- their sprites without stepping through whole-degree animation frames.
local running = {}
local function HideRay(ray)
    if ray._view then
        ray:Hide()
        ray._view = nil
    end
end

local function AimRay(ray, tower, eye, view, x, y, z)
    local tx, ty, tz, lit = tower.AnimState:GetSymbolPosition("emitter")
    if not lit or eye.y - ty < .001 then return HideRay(ray) end

    local t = (y - ty) / (eye.y - ty)
    local dx = tx - x + (eye.x - tx) * t
    local dz = tz - z + (eye.z - tz) * t
    -- An eight-way sprite can switch facing just after the camera stops.
    -- Cache the projected endpoint, not just the camera pose.
    if ray._view == view and ray._dx == dx and ray._dz == dz then return end
    local length = math.sqrt(dx * dx + dz * dz)
    if length < .001 then return HideRay(ray) end

    -- Frame zero spans 171 pixels along +X. Compensate for foreshortening
    -- across the beam so the fan keeps its width as the camera turns.
    local scale = length * 150 / 171
    local along = (dx * view.x + dz * view.z) / length
    ray.Transform:SetRotation(math.atan2(-dz, dx) * RADIANS)
    ray.AnimState:SetScale(scale, scale * (1 - along * along) / math.max(.1, -view.y))
    if not ray._view then ray:Show() end
    ray._view, ray._dx, ray._dz = view, dx, dz
end

local function Aim(inst, field, eye, view)
    local x, y, z, found = field[4].AnimState:GetSymbolPosition("focal")
    if not found then return end
    local bx, by, bz = inst.Transform:GetWorldPosition()
    local ox, oy, oz = x - bx, y - by, z - bz
    local moved = field.x ~= ox or field.y ~= oy or field.z ~= oz
    for i, tower in ipairs(inst._ore_towers) do
        local ray = field.links[i]
        if moved then ray.Transform:SetPosition(ox, oy, oz) end
        AimRay(ray, tower, eye, view, x, y, z)
    end
    field.x, field.y, field.z = ox, oy, oz
end

local function UpdateLinks()
    local eye, view = TheCamera.camera_pos, TheCamera.camera_dir
    if not eye or not view then return end
    for inst, field in pairs(running) do
        Aim(inst, field, eye, view)
    end
end

local function Forget(inst)
    if running[inst] then
        running[inst] = nil
        if not next(running) then TheCamera:RemoveListener(Projection, UpdateLinks) end
    end
end

local function Clear(inst)
    local field = inst._ore_fx
    if field then
        inst._ore_fx = nil
        Forget(inst)
        PlayTowers(inst, "working_pst", "idle")
        for _, ray in ipairs(field.links) do ray:Remove() end
        for _, sprite in ipairs(field) do
            if sprite:IsValid() then sprite:Remove() end
        end
    end
end

local function Refresh(inst)
    local def = Ore.Get(inst._ore_sample:value())
    if inst:IsAsleep() or not def or inst._ore_state:value() ~= "RUNNING" then
        Clear(inst)
        return
    end
    local field = inst._ore_fx
    if not field or field.def ~= def then
        Clear(inst)
        local base = Sprite(inst, BANK, BANK, "field")
        base.AnimState:SetOrientation(ANIM_ORIENTATION.OnGround)
        base.AnimState:SetLayer(LAYER_BACKGROUND)
        base.AnimState:SetSortOrder(4)
        base.AnimState:SetScale(SCALE, SCALE)
        local ore = Sprite(inst, def.bank, def.build, def.anim)
        ore.AnimState:Hide("snow")
        if def.gem then
            ore.AnimState:OverrideSymbol("swap_gem", def.build .. "_gem", def.gem)
        elseif def.shape and def.shape > 1 then
            ore.AnimState:OverrideSymbol("marbleshrub_top1", "marbleshrub_build", "marbleshrub_top" .. def.shape)
        end
        local beam = Sprite(inst, BANK, BANK, "sweep")
        beam.AnimState:SetFinalOffset(1)
        -- Keep the ore at native size. Fit only the scan line to its silhouette.
        local x1, y1, x2 = ore.AnimState:GetVisualBB()
        local width = math.clamp(x2 - x1, 1.8, 5)
        local height = math.clamp(-y1, .42, 7)
        beam.AnimState:SetScale(width / 3.2, height / 3.2)
        -- Keep the four starts at their tips and adapt the common focus
        -- to the sample, including any externally registered ore.
        local focus = height < .9 and "low" or height < 1.8 and "short"
            or height < 3.55 and "ore" or "tall"
        local rays = Sprite(inst, BANK, BANK, "focus_" .. focus, true)
        rays.AnimState:SetLayer(LAYER_WORLD_BACKGROUND)
        rays.AnimState:SetScale(SCALE * 2 / 3, SCALE * 2 / 3)
        field = { base, ore, beam, rays, def = def, links = {} }
        for i = 1, #inst._ore_towers do
            local ray = Sprite(inst, BANK, BANK, "link")
            ray.AnimState:SetLayer(LAYER_WORLD_BACKGROUND)
            ray.AnimState:SetSortOrder(-1)
            ray.AnimState:SetOrientation(ANIM_ORIENTATION.OnGround)
            ray.AnimState:Pause()
            ray.AnimState:SetFrame(0)
            ray:Hide()
            field.links[i] = ray
        end
        inst._ore_fx = field
        PlayTowers(inst, "working_pre", "working_loop")
        if not next(running) then TheCamera:AddListener(Projection, UpdateLinks) end
        running[inst] = field
    end
    -- The sample becomes more solid as the reconstruction approaches 100%.
    local t = inst._ore_percent:value() / 100
    local anim = field[2].AnimState
    anim:SetMultColour(.05 + .57 * t, .52 + .32 * t, 1, .52 + .36 * t)
    anim:SetAddColour(.015, .28 - .15 * t, .74 - .40 * t, 0)
end

function Projection.SetUp(inst)
    AttachDeck(inst, false)
    if TheNet:IsDedicated() then return end
    inst:ListenForEvent("keioredirty", Refresh)
    inst:ListenForEvent("onremove", Forget)
    inst:ListenForEvent("onbuilt", function()
        if not inst._ore_fx then PlayTowers(inst, "place", "idle") end
    end)
    inst.OnEntitySleep = Clear
    inst.OnEntityWake = Refresh
    inst:DoTaskInTime(0, Refresh)
end

return Projection
