-- The real rabbit stays in its inventory slot. Only its visual follows the tread.
local Power = require("kei/power/system")
local DeviceSkin = require("kei/skins/floorlamp")
local NAME = "kei_rabbit_wheel"
local KIT = NAME .. "_item"
local FRAMES_PER_TURN = 72
local WATTS = 200
local assets = {
    Asset("ANIM", "anim/" .. NAME .. ".zip"),
    Asset("ANIM", "anim/ds_rabbit_basic.zip"),
    Asset("ANIM", "anim/rabbit_build.zip"),
    Asset("ANIM", "anim/rabbit_winter_build.zip"),
    Asset("ANIM", "anim/beard_monster.zip"),
}

local COATS = { "rabbit_build", "rabbit_winter_build", "beard_monster" }
local function GetCoat(inst)
    local rabbit = inst.components.container:GetItemInSlot(1)
    if not rabbit or not rabbit:IsValid() or rabbit.prefab ~= "rabbit"
        or not rabbit.components.health or rabbit.components.health:IsDead() then
        return 0
    end
    local build = rabbit.AnimState:GetBuild()
    return build == COATS[3] and 3 or build == COATS[2] and 2 or 1
end

-- Never move, clone or replace the animal. The only physical rabbit stays
-- in its ordinary container. This unsaved, client-only visual has no AI.
local function MakeRunner(inst)
    local display = CreateEntity()
    display.entity:AddTransform()
    display.entity:AddAnimState()
    display.entity:AddFollower()
    display:AddTag("FX")
    display:AddTag("NOCLICK")
    display.persists = false
    display.entity:SetParent(inst.entity)
    local anim = display.AnimState
    anim:SetBank("rabbit")
    anim:SetClientsideBuildOverride("insane", COATS[1], COATS[3])
    anim:SetClientsideBuildOverride("insane", COATS[2], COATS[3])
    -- The follower inherits both the anchor's scale and its in-between depth.
    -- Single-facing transform keeps the lateral run for every camera heading.
    display.Follower:FollowSymbol(inst.GUID, "runner", 0, 0, 0, true, true)
    return display
end

local function UpdateRunner(inst)
    local coat = inst._coat:value()
    local display = inst._runner
    if coat == 0 then
        if display then
            display:Remove()
            inst._runner = nil
        end
        return
    end
    if not display then
        display = MakeRunner(inst)
        inst._runner = display
    end
    if display._coat ~= coat then
        display._coat = coat
        display.AnimState:SetBuild(COATS[coat])
    end
    local active = inst._kei_powered:value()
    if display._running ~= active then
        display._running = active
        local anim = display.AnimState
        if active then
            anim:PlayAnimation("run_pre")
            anim:PushAnimation("run", true)
            anim:SetLightOverride(.29)
        else
            anim:PlayAnimation("idle", true)
            anim:SetLightOverride(0)
        end
    end
end

local function UpdateLight(inst)
    local r, _, b = TheSim:GetAmbientColour()
    if inst._red == r and inst._blue == b then return end
    inst._red, inst._blue = r, b
    local warm = math.max(0, r - b) / 255
    inst.AnimState:SetSymbolLightOverride("lab", r / 255)
    inst.AnimState:SetSymbolMultColour("lab", 1 - .39 * warm, 1 - .20 * warm, 1, 1)
    inst.AnimState:SetSymbolLightOverride("lab_glow", math.max(r / 255, .74))
    inst.AnimState:SetSymbolMultColour("lab_glow", 1 - .48 * warm, 1 - .11 * warm, 1, 1)
end

local function Wake(inst)
    UpdateLight(inst)
    UpdateRunner(inst)
    if not inst._lighttask then inst._lighttask = inst:DoPeriodicTask(.2, UpdateLight) end
end

local function Sleep(inst)
    if inst._lighttask then inst._lighttask:Cancel() inst._lighttask = nil end
end

local function StopWheel(inst)
    inst._brake = nil
    inst.AnimState:Pause()
    inst.AnimState:SetDeltaTimeMultiplier(1)
end

local function SlowWheel(inst)
    inst.AnimState:SetDeltaTimeMultiplier(.24)
    inst._brake = inst:DoTaskInTime(5 * FRAMES, StopWheel)
end

local function SetPowerState(inst, powered)
    local coat = GetCoat(inst)
    powered = powered and coat ~= 0
    local target = coat == 0 and "off" or powered and "working_loop" or "on"
    local previous = inst._motion
    if inst._coat:value() == coat and previous == target then return end
    inst._coat:set(coat)
    inst._kei_powered:set(powered)
    if not TheNet:IsDedicated() then UpdateRunner(inst) end
    if previous == target then return end
    inst._motion = target
    if inst._brake then inst._brake:Cancel() inst._brake = nil end
    local anim = inst.AnimState
    local phase = anim:IsCurrentAnimation(previous)
        and math.floor(anim:GetCurrentAnimationTime() / FRAMES + .5) % FRAMES_PER_TURN or 0
    anim:Resume()
    anim:PlayAnimation(target, true)
    anim:SetFrame(phase)
    if powered then
        anim:SetDeltaTimeMultiplier(1)
    elseif previous == "working_loop" then
        -- Cut output immediately, but let only the tread coast for 0.3 s.
        anim:SetDeltaTimeMultiplier(.65)
        inst._brake = inst:DoTaskInTime(4 * FRAMES, SlowWheel)
    else
        StopWheel(inst)
    end
end

-- Both banks share a 72-frame turn and the same runner anchor. Preserve
-- the current turn, assembly queue and pending brake across a reskin.
function DeviceSkin.WHEEL.SWAP(inst, bank)
    local anim = inst.AnimState
    local placing = anim:IsCurrentAnimation("place")
    local clip = placing and "place" or anim:IsCurrentAnimation("idle") and "idle" or inst._motion
    local frame = anim:GetCurrentAnimationFrame()
    anim:SetBankAndPlayAnimation(bank, clip, not placing)
    anim:SetBuild(bank)
    anim:SetFrame(frame)
    if placing then
        anim:PushAnimation("idle", true)
    elseif (clip == "on" or clip == "off") and not inst._brake then
        anim:Pause()
    end
end

local function Available(inst)
    return GetCoat(inst) ~= 0 and 1 or 0
end

local function OnContentsChanged(inst)
    if not inst._dismantling then Power.RefreshAll(0) end
end

local function OnBuilt(inst)
    if inst._motion == "off" then
        inst.AnimState:Resume()
        inst.AnimState:PlayAnimation("place")
        inst.AnimState:PushAnimation("idle", true)
    end
end

local function Inspect(inst)
    local rabbit = inst.components.container:GetItemInSlot(1)
    local description = STRINGS.RECIPE_DESC.KEI_RABBIT_WHEEL_ITEM
    if rabbit and rabbit.components.perishable then
        local remaining = math.ceil(100 * rabbit.components.perishable:GetPercent())
        local status = inst._kei_powered:value() and string.format("正在发电 %d W", WATTS) or "兔子正在休息"
        description = string.format("%s。兔子剩余存活时间 %d%%，可取出喂食。", status, remaining)
    end
    return description .. "\n" .. Power.DescribeCircuit(inst)
end

local function Dismantle(inst)
    inst._dismantling = true
    Power.DisconnectAll(inst)
    inst.components.container:DropEverything()
    local kit = inst.components.lootdropper:SpawnLootPrefab(KIT)
    if kit and DeviceSkin.IsEnabled(inst) then DeviceSkin.Set(kit, true) end
    inst:Remove()
end

local function MakeGenerator()
    local inst = CreateEntity()
    inst.entity:AddTransform()
    inst.entity:AddAnimState()
    inst.entity:AddSoundEmitter()
    inst.entity:AddDynamicShadow()
    inst.entity:AddNetwork()
    Power.MakeDevicePhysics(inst, NAME)
    inst:SetDeploySmartRadius(.5)
    inst.DynamicShadow:SetSize(3.25, 1.12)
    inst.AnimState:SetBank(NAME)
    inst.AnimState:SetBuild(NAME)
    inst.AnimState:PlayAnimation("idle", true)
    inst:AddTag("structure")
    inst:AddTag("kei_power_device")
    inst:AddTag("kei_power_node")
    inst:AddTag("kei_power_source")
    inst.kei_power_node_type = "device"
    inst.kei_power_device = inst
    inst.kei_power_generation = WATTS
    inst.kei_power_consumption = 0
    inst.kei_power_battery_capacity = 0
    inst.kei_power_battery_level = 0
    inst.kei_power_work_signal = true
    inst._motion = "off"
    inst._coat = net_tinybyte(inst.GUID, NAME .. "._coat", "wheelrunnerdirty")
    inst._kei_powered = net_bool(inst.GUID, NAME .. "._powered", "wheelrunnerdirty")
    inst._coat:set(0)
    inst._kei_powered:set(false)
    DeviceSkin.Attach(inst, DeviceSkin.WHEEL)
    inst.entity:SetPristine()

    if not TheNet:IsDedicated() then
        inst.OnEntityWake = Wake
        inst.OnEntitySleep = Sleep
        if not inst:IsAsleep() then Wake(inst) end
    end
    if not TheWorld.ismastersim then
        inst:ListenForEvent("wheelrunnerdirty", UpdateRunner)
        inst:DoTaskInTime(0, UpdateRunner)
        return inst
    end

    inst:AddComponent("inspectable")
    inst.components.inspectable.getspecialdescription = Inspect
    inst:AddComponent("container")
    inst.components.container:WidgetSetup(NAME)
    inst:AddComponent("lootdropper")
    inst:AddComponent("workable")
    inst.components.workable:SetWorkAction(ACTIONS.HAMMER)
    inst.components.workable:SetWorkLeft(3)
    inst.components.workable:SetOnFinishCallback(Dismantle)
    inst.GetGenerationAvailability = Available
    inst.SetPowerState = SetPowerState
    inst.OnSave = function(entity, data)
        DeviceSkin.Save(entity, data)
        return Power.SaveConnections(entity, data)
    end
    inst.OnLoad = DeviceSkin.Load
    inst.OnLoadPostPass = Power.LoadConnections
    inst:ListenForEvent("onbuilt", OnBuilt)
    inst:ListenForEvent("itemget", OnContentsChanged)
    inst:ListenForEvent("itemlose", OnContentsChanged)
    Power.RegisterDevice(inst)
    return inst
end

return Prefab(NAME, MakeGenerator, assets, { "rabbit" }),
    DeviceSkin.MakePrefab(NAME, DeviceSkin.WHEEL.BUILD)
