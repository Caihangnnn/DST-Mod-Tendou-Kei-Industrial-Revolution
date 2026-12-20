-- The surface meteor has a one-second warning. Resolve each fall once on
-- the server, while its strike is still pending, even in sleeping camps.
local Cannon = {
    BANK = "kei_meteor_cannon",
    FX = "kei_meteor_burst_fx",
    RADIUS = 8 * TILE_SCALE,
    HEIGHT = 8,
    WATTS = 400,
}
local RANGE_SQ = Cannon.RADIUS ^ 2
local CANNONS = { Cannon.BANK }
-- Aim at the fixed burst, reaching full length on the first impact frame
-- of the native meteor/crash (frame 9, zero-based).
local RAY_START = 7
local SKIP = { "INLIMBO", "playerghost", "meteor_protection" }
local EXPOSED = { "_combat", "_inventoryitem", "NPC_workable", "CHOP_workable",
    "DIG_workable", "HAMMER_workable", "MINE_workable" }
local PICKUPS = { rocks = true, flint = true, moonrocknugget = true }

-- An impact just beyond the ring can still reach a building on the rim.
-- Only extend coverage if something in the protected area is in its blast.
local function Covers(cannon, dist, x, z, blast)
    if dist <= RANGE_SQ then return true end
    for _, target in ipairs(TheSim:FindEntities(x, 0, z, blast, nil, SKIP, EXPOSED)) do
        if cannon:GetDistanceSqToInst(target) <= RANGE_SQ then return true end
    end
    return false
end

local function Nearest(meteor, x, z)
    local blast = meteor.size * TUNING.METEOR_RADIUS
    local best, distance = nil, math.huge
    for _, inst in ipairs(TheSim:FindEntities(x, 0, z, Cannon.RADIUS + blast, CANNONS)) do
        if not inst:IsInLimbo() and inst._kei_powered:value() and inst.kei_power_work_signal ~= false then
            local d = inst:GetDistanceSqToInst(meteor)
            if (not best or d < distance or (d == distance and inst.GUID < best.GUID))
                and Covers(inst, d, x, z, blast) then
                best, distance = inst, d
            end
        end
    end
    return best
end

-- The special lunar shell is a world progression event. Let the world
-- decide whether a lunar boulder carries it and enforce its own one-off rule.
local function ShellPosition(pt)
    local function Clear(pos)
        return not TheWorld.Map:IsPointNearHole(pos)
            and TheWorld.Map:IsDeployPointClear2(pos, nil, 1.1, nil, nil, true)
    end
    if not Clear(pt) then
        for radius = 2, 10, 2 do
            local offset = FindWalkableOffset(pt, 0, radius, 16, false, true, Clear)
            if offset then return pt + offset end
        end
    end
    return pt
end

local function Scatter(fx, loot)
    local x, y, z = fx.Transform:GetWorldPosition()
    fx.SoundEmitter:PlaySound("dontstarve/common/meteor_impact", nil, .45)
    if not loot then return end
    local shower = TheWorld.components.worldmeteorshower
    for _, entry in ipairs(loot) do
        local prefab = entry.prefab
        if (PICKUPS[prefab] or prefab == "rock_moon" or prefab == "rock_moon_shell")
            and math.random() <= entry.chance then
            if shower and (prefab == "rock_moon" or prefab == "rock_moon_shell") then
                prefab = shower:GetMeteorLootPrefab(prefab)
            end
            if prefab == "rock_moon_shell" then
                local point = ShellPosition(Vector3(x, 0, z))
                SpawnPrefab(prefab).Transform:SetPosition(point:Get())
            elseif PICKUPS[prefab] then
                local item = SpawnPrefab(prefab)
                -- OnDropped raises ordinary items by one unit before launch.
                item.Transform:SetPosition(x, y - 1, z)
                item.components.inventoryitem:OnDropped(true, .32)
            end
        end
    end
end

local function Intercept(meteor)
    if not meteor.striketask or not meteor.size or meteor:IsInLimbo() then return end
    local x, _, z = meteor.Transform:GetWorldPosition()
    local inst = Nearest(meteor, x, z)
    if not inst then return end

    -- A distinct short-lived effect per fall also handles simultaneous
    -- meteors. No client-selected targets or shared last-hit coordinates.
    local fx = SpawnPrefab(Cannon.FX)
    if not fx then return end
    fx.Transform:SetPosition(x, Cannon.HEIGHT, z)
    fx.Transform:SetRotation(meteor.Transform:GetRotation())
    fx.Transform:SetScale(meteor.size, meteor.size, meteor.size)
    fx._source:set(inst)
    -- Use the original impact cue, but only send the loose items to the ground.
    fx:DoTaskInTime(10 * FRAMES, Scatter, meteor:IsOnValidGround() and meteor.loot or nil)
    meteor.striketask:Cancel()
    meteor.striketask = nil
    if meteor.warnshadow and meteor.warnshadow:IsValid() then
        meteor.warnshadow:Remove()
        meteor.warnshadow = nil
    end
    meteor:Remove()

    inst._intercepts = inst._intercepts + 1
    inst:ForceFacePoint(x, 0, z)
    inst.AnimState:PlayAnimation("fire")
    inst.AnimState:PushAnimation("idle", true)
    inst.SoundEmitter:PlaySound("dontstarve/common/together/electricity/electrocute_sml", nil, .32)
end

function Cannon.WatchMeteor(meteor)
    if TheWorld.ismastersim then
        -- Post-init runs before SpawnMeteor assigns the position and loot.
        -- Start the approach on frame 16 and break apart on frame 25,
        -- before the native meteor would start its final descent (frame 30).
        meteor:DoTaskInTime(16 * FRAMES, Intercept)
    end
end

-- Project the lens onto a fixed plane above the landing point. The flying
-- rock crosses this line on its own. Its diagonal motion never steers it.
local function Align(beam, fx)
    if not fx:IsValid() then return beam:Remove() end
    local inst = fx._source:value()
    -- The replicated burst may already be a few frames into its animation
    -- when a remote client receives it. Keep both effects on that timeline.
    local frame = fx.AnimState:GetCurrentAnimationFrame() - RAY_START
    if frame >= beam.AnimState:GetCurrentAnimationNumFrames() then return beam:Remove() end
    if frame < 0 or not inst or not inst:IsValid() then return beam:Hide() end
    if beam.AnimState:GetCurrentAnimationFrame() ~= frame then beam.AnimState:SetFrame(frame) end
    local x, y, z = fx.Transform:GetWorldPosition()
    y = y + .8 * fx.Transform:GetScale() -- centre of the impact above its anchor
    local sx, sy, sz, visible = inst.AnimState:GetSymbolPosition("lens")
    local eye, view = TheCamera.camera_pos, TheCamera.camera_dir
    if not visible or not eye or not view or eye.y <= sy + .5 then return beam:Hide() end
    -- At very close zoom the burst can be higher than the camera. End
    -- the visible ray above the screen instead of hiding the entire shot.
    if y > eye.y - .5 then
        local f = (eye.y - .5 - sy) / (y - sy)
        x, y, z = sx + (x - sx) * f, eye.y - .5, sz + (z - sz) * f
    end
    beam.Transform:SetPosition(x, y, z)
    local t = (y - sy) / (eye.y - sy)
    local dx, dz = sx + (eye.x - sx) * t - x, sz + (eye.z - sz) * t - z
    local length = math.sqrt(dx * dx + dz * dz)
    if length < .01 then return beam:Hide() end
    local along = (dx * view.x + dz * view.z) / length
    local width = math.sqrt(math.max(0, 1 - along * along)) / math.max(.1, -view.y)
    beam.Transform:SetRotation(math.atan2(-dz, dx) * RADIANS)
    -- Compensate for perspective as the projected lens nears the eye.
    beam.AnimState:SetScale(length * .5, width * (1 - t) ^ .65)
    beam:Show()
end

local function DrawBeam(fx)
    local beam = CreateEntity()
    beam.entity:AddTransform()
    beam.entity:AddAnimState()
    beam.entity:SetCanSleep(false)
    beam:AddTag("FX")
    beam:AddTag("NOCLICK")
    beam.persists = false
    beam.AnimState:SetBank(Cannon.BANK)
    beam.AnimState:SetBuild(Cannon.BANK)
    beam.AnimState:SetOrientation(ANIM_ORIENTATION.OnGround)
    beam.AnimState:SetLightOverride(1)
    beam.AnimState:SetFinalOffset(4)
    beam.AnimState:PlayAnimation("ray")
    beam:ListenForEvent("animover", beam.Remove)
    -- Resolve the lens after the cannon animation has updated.
    beam:AddComponent("updatelooper")
    beam.components.updatelooper:AddPostUpdateFn(function() Align(beam, fx) end)
    beam:Hide()
end

function Cannon.Burst()
    local fx = CreateEntity()
    fx.entity:AddTransform()
    fx.entity:AddAnimState()
    fx.entity:AddSoundEmitter()
    fx.entity:AddNetwork()
    fx:AddTag("FX")
    fx:AddTag("NOCLICK")
    fx.persists = false
    -- Play the game's own complete fall and impact, including its lighting,
    -- facing and debris. The original ground strike is never invoked.
    fx.Transform:SetTwoFaced()
    fx.AnimState:SetBank("meteor")
    fx.AnimState:SetBuild("meteor")
    fx.AnimState:SetFinalOffset(5)
    fx.AnimState:PlayAnimation("crash")
    fx._source = net_entity(fx.GUID, "kei_meteor_burst.source")
    fx.entity:SetPristine()
    if not TheNet:IsDedicated() then DrawBeam(fx) end
    if TheWorld.ismastersim then fx:DoTaskInTime(22 * FRAMES, fx.Remove) end
    return fx
end

return Cannon
