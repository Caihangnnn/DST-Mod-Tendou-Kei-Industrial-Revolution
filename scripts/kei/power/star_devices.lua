-- Shared power-device hooks for the Star Ring pair. Only the server changes
-- the animation queue, so sleeping devices and late joiners follow the same state.
local OutputSlot = require("kei/power/output_slot")
local Power = require("kei/power/system")
local Star = { GATE_WATTS = 200, FORGE_WATTS = 800, PERIOD = 480 }

local function Meter(inst)
    -- Light all six cells for the ejection, then show the new cycle.
    local n = inst._star_motion == "release" and 6
        or math.clamp(math.floor(6 * inst._star_seconds / Star.PERIOD + 1e-8), 0, 6)
    if inst._star_bars == n then return end
    inst._star_bars = n
    for i = 1, 6 do
        local layer = "charge_" .. i
        if i <= n then inst.AnimState:Show(layer) else inst.AnimState:Hide(layer) end
    end
end

-- The deck is projected by the terrain. The four socket centres are on the
-- same radius as the blue inserts in the deck art (150 px per world unit).
local SOCKET = 170 * 1.46 / (150 * math.sqrt(2))
local SOCKETS = {
    { -SOCKET,  SOCKET,   45 },
    { -SOCKET, -SOCKET,  -45 },
    {  SOCKET, -SOCKET, -135 },
    {  SOCKET,  SOCKET,  135 },
}

local function GatePart(inst, layer, order)
    local part = CreateEntity()
    part.entity:SetCanSleep(TheWorld.ismastersim)
    part.entity:AddTransform()
    part.entity:AddAnimState()
    part.entity:SetParent(inst.entity)
    part.persists = false
    part:AddTag("FX")
    part.AnimState:SetBank("kei_star_gate")
    part.AnimState:SetBuild("kei_star_gate")
    part.AnimState:SetLayer(layer)
    part.AnimState:SetSortOrder(order)
    return part
end

local function MakeDeck(inst, placer)
    inst.AnimState:SetOrientation(ANIM_ORIENTATION.OnGround)
    inst.AnimState:SetLayer(LAYER_BACKGROUND)
    inst.AnimState:SetSortOrder(3)
    if TheNet:IsDedicated() then return end

    local arms = {}
    for i, socket in ipairs(SOCKETS) do
        -- Separate layer keeps the far pair above the deck at every angle,
        -- while still leaving the player in front of all four sockets.
        local arm = GatePart(inst, LAYER_WORLD_BACKGROUND, 0)
        arm.Transform:SetPosition(socket[1], 0, socket[2])
        arm.Transform:SetEightFaced()
        arm.Transform:SetRotation(socket[3])
        arm.AnimState:PlayAnimation(placer and "arm_place" or "arm_off", true)
        if placer then
            arm:AddTag("NOCLICK")
            inst.components.placer:LinkEntity(arm)
        else
            arm.client_forward_target = inst
        end
        arms[i] = arm
    end
    if not placer then
        inst.highlightchildren = arms
        inst._star_arms = arms
    end
end

function Star.AttachGatePlacer(inst)
    inst.components.placer.snaptogrid = false
    inst.components.placer.snap_to_tile = true
    MakeDeck(inst, true)
end

-- The column has no resting pose. A cancelled trip or loss of power removes
-- it immediately. It is local to the client, just like the four emitters.
local function AlignBeam(inst, pose, frame)
    local beam = inst._star_beam
    if pose ~= "send" and pose ~= "receive" then
        if beam then beam:Remove() end
        return
    end
    if not beam then
        beam = GatePart(inst, LAYER_BACKGROUND, 4)
        beam:AddTag("NOCLICK")
        beam.AnimState:SetLightOverride(1)
        beam:ListenForEvent("animover", beam.Remove)
        beam:ListenForEvent("onremove", function() inst._star_beam = nil end)
        inst._star_beam = beam
    end
    beam.AnimState:PlayAnimation("beam_" .. pose)
    beam.AnimState:SetFrame(frame)
end

local poses = { "working_loop", "off", "deploy", "working_pre", "working_pst", "send", "receive" }
local function AlignGate(inst)
    inst._star_align = nil
    local pad = inst.AnimState
    for _, pose in ipairs(poses) do
        if pad:IsCurrentAnimation(pose) then
            inst._star_arm_pose = pose
            local frame = pad:GetCurrentAnimationFrame()
            for _, arm in ipairs(inst._star_arms) do
                local anim = arm.AnimState
                anim:PlayAnimation("arm_" .. pose, pose == "working_loop" or pose == "off")
                anim:SetFrame(frame)
                if pose == "working_pre" then
                    anim:PushAnimation("arm_working_loop", true)
                elseif pose == "working_pst" then
                    anim:PushAnimation("arm_off", true)
                end
            end
            AlignBeam(inst, pose, frame)
            return
        end
    end
end

-- A joining client's interpolated frame can settle several ticks after the
-- pose event. All four arms share one clock. Use the existing light update to
-- check the first arm and resync the whole rig only if it has drifted.
function Star.CheckAlignment(inst)
    if inst._star_align then return end
    local pad, arm = inst.AnimState, inst._star_arms[1].AnimState
    if not inst._star_arm_pose or not pad:IsCurrentAnimation(inst._star_arm_pose)
        or math.abs(pad:GetCurrentAnimationFrame() - arm:GetCurrentAnimationFrame()) > 1 then
        AlignGate(inst)
    end
end

-- Network dirty events can precede the animation update in the same tick.
function Star.QueueAlignment(inst)
    if inst._star_arms and not inst._star_align then
        inst._star_align = inst:DoTaskInTime(0, AlignGate)
    end
end

local function AnimationChanged(inst)
    if inst._star_pose then
        inst._star_pose:push()
        if inst._star_arms then AlignGate(inst) end
    end
end

local function Rest(inst, transition)
    if inst._star_seconds ~= nil then Meter(inst) end
    local anim = inst.AnimState
    local powered = inst._kei_powered:value()
    local loop = inst._star_full and "full" or powered and "working_loop" or "off"
    if transition and not inst._star_full then
        anim:PlayAnimation(powered and "working_pre" or "working_pst")
        anim:PushAnimation(loop, true)
    else
        anim:PlayAnimation(loop, true)
    end
    AnimationChanged(inst)
end

local function CancelMotion(inst)
    if inst._star_motion_task then
        inst._star_motion_task:Cancel()
        inst._star_motion_task = nil
    end
    inst._star_motion = nil
end

function Star.Play(inst, clip)
    if inst._star_motion == "deploy" then return end
    CancelMotion(inst)
    inst._star_motion = clip
    inst.AnimState:PlayAnimation(clip)
    AnimationChanged(inst)
    local duration = inst.AnimState:GetCurrentAnimationLength()
    inst._star_motion_task = inst:DoTaskInTime(duration, function(entity)
        entity._star_motion_task, entity._star_motion = nil, nil
        Rest(entity, clip == "deploy" and entity._kei_powered:value())
    end)
end

local function UpdateMarker(inst)
    local marker = inst._star_icon
    if marker and marker:IsValid() then
        if inst._kei_powered:value() then marker:AddTag("kei_star_online")
        else marker:RemoveTag("kei_star_online") end
    end
end

function Star.SetPowered(inst, powered)
    if not TheWorld.ismastersim or inst.kei_power_animation_powered == powered then return end
    inst.kei_power_animation_powered = powered
    UpdateMarker(inst)
    if inst._star_motion == "deploy" or (inst._star_motion == "release" and inst._star_full) then return end
    CancelMotion(inst)
    Rest(inst, true)
end

local function CheckOutput(inst)
    local item = inst.components.container:GetItemInSlot(1)
    local full = item ~= nil and (item.prefab ~= "kei_star_orb"
        or not item.components.stackable or item.components.stackable:IsFull())
    if inst._star_full == full then return end
    inst._star_full = full
    inst.kei_power_consumption = full and 0 or Star.FORGE_WATTS
    if not inst._star_motion then Rest(inst) end
    if inst.SetPowerState then Power.RefreshAll(0) end
end

local function WatchOutput(inst)
    local prev, item = inst._star_output, inst.components.container:GetItemInSlot(1)
    if prev ~= item then
        if prev and prev:IsValid() then inst:RemoveEventCallback("stacksizechange", inst._star_stack_changed, prev) end
        if item then inst:ListenForEvent("stacksizechange", inst._star_stack_changed, item) end
        inst._star_output = item
    end
    CheckOutput(inst)
end

local function Remaining(inst)
    return Star.PERIOD - inst._star_seconds
end

local function Generate(inst, dt)
    if inst._star_full then return end
    -- The circuit splits a paid interval at GetPowerWorkRemaining, before
    -- deciding the next load. Never spend the remainder while the tray is full.
    inst._star_seconds = inst._star_seconds + dt
    if inst._star_seconds >= Star.PERIOD - 1e-8 then
        if OutputSlot.Store(inst, "kei_star_orb", 1) then
            inst._star_seconds = math.max(0, inst._star_seconds - Star.PERIOD)
            WatchOutput(inst)
            Star.Play(inst, "release")
        else
            inst._star_seconds = Star.PERIOD
        end
    end
    Meter(inst)
end

function Star.Load(inst, data)
    inst._star_seconds = math.clamp(tonumber(data and data.star_seconds) or 0, 0, Star.PERIOD)
    Meter(inst)
    WatchOutput(inst)
end

function Star.Attach(inst, kind, prefab)
    inst._star_kind = kind
    if kind == "gate" then
        MakeDeck(inst, false)
        inst._star_pose = net_event(inst.GUID, "kei_star_gate.pose")
        if not TheWorld.ismastersim then
            inst:ListenForEvent("kei_star_gate.pose", Star.QueueAlignment)
        end
    end
    inst.entity:AddMiniMapEntity()
    inst.MiniMapEntity:SetIcon(prefab .. ".tex")
end

local function RegisterGate(inst)
    -- Global proxies stay available at map distances. The dedicated restriction
    -- keeps their default icon hidden. Our picker draws the powered variant.
    local icon = SpawnPrefab("globalmapicon")
    icon:AddTag("kei_star_marker")
    icon:TrackEntity(inst, "kei_star_map_only", "kei_star_gate.tex", true)
    inst._star_icon = icon
    UpdateMarker(inst)
end

function Star.SetUp(inst)
    inst:ListenForEvent("onbuilt", function(entity) Star.Play(entity, "deploy") end)
    if inst._star_kind == "gate" then
        inst:DoTaskInTime(0, RegisterGate)
    else
        OutputSlot.SetUp(inst, "kei_star_forge", true)
        inst._star_seconds, inst._star_full = 0, false
        inst.OnPowerTick, inst.GetPowerWorkRemaining = Generate, Remaining
        inst._star_stack_changed = function() CheckOutput(inst) end
        inst:ListenForEvent("itemget", WatchOutput)
        inst:ListenForEvent("itemlose", WatchOutput)
        Meter(inst)
    end
end

function Star.Describe(inst)
    if inst._star_kind == "gate" then
        return inst._kei_powered:value() and "星环在线 · 200 W\n右键可选择其他通电阵，无需宝珠。"
            or "星环离线 · 需要 200 W"
    end
    if inst._star_full then return "宝珠已满 · 暂停耗电\n取出宝珠后继续凝制。" end
    return string.format("凝制进度 %.1f%% · 剩余 %d 秒\n%s", inst._star_seconds / Star.PERIOD * 100,
        math.ceil(math.max(0, Remaining(inst)) - 1e-8),
        inst._kei_powered:value() and "凝制中 · 800 W" or "暂停凝制 · 需要 800 W")
end

function Star.OrbPrefab()
    local function fn()
        local inst = CreateEntity()
        inst.entity:AddTransform()
        inst.entity:AddAnimState()
        inst.entity:AddNetwork()
        MakeInventoryPhysics(inst)
        inst.AnimState:SetBank("kei_star_orb")
        inst.AnimState:SetBuild("kei_star_orb")
        inst.AnimState:PlayAnimation("idle", true)
        inst.AnimState:SetSymbolLightOverride("lab_glow", .72)
        MakeInventoryFloatable(inst, "small", .04, .76)
        inst.entity:SetPristine()
        if not TheWorld.ismastersim then return inst end
        inst:AddComponent("inspectable")
        inst:AddComponent("inventoryitem")
        inst.components.inventoryitem.atlasname = "images/inventoryimages/kei_star_orb.xml"
        inst:AddComponent("stackable")
        inst.components.stackable.maxsize = TUNING.STACK_SIZE_MEDITEM
        MakeHauntableLaunch(inst)
        return inst
    end
    return Prefab("kei_star_orb", fn, { Asset("ANIM", "anim/kei_star_orb.zip") },
        { "kei_star_cast_fx", "kei_star_scan_fx", "kei_recorder_grid_fx" })
end

function Star.FxPrefab(name, clip, time)
    local function fn()
        local inst = CreateEntity()
        inst.entity:AddTransform()
        inst.entity:AddAnimState()
        inst.entity:AddNetwork()
        inst:AddTag("FX")
        inst:AddTag("NOCLICK")
        inst.AnimState:SetBank("kei_star_gate")
        inst.AnimState:SetBuild("kei_star_gate")
        inst.AnimState:PlayAnimation(clip)
        inst.AnimState:SetLightOverride(1)
        inst.AnimState:SetFinalOffset(3)
        inst.entity:SetPristine()
        if not TheWorld.ismastersim then return inst end
        inst.persists = false
        inst:DoTaskInTime(time, inst.Remove)
        return inst
    end
    return Prefab(name, fn, { Asset("ANIM", "anim/kei_star_gate.zip") })
end

return Star
