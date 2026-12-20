require("prefabutil")
local Field = require("kei/crops/projection_field")
local Slots = require("kei/crops/projection_slots")
local Plants = require("kei/crops/projection_plants")
local Power = require("kei/power/system")
local Automation = require("kei/power/automation")
local Skin = require("kei/skins/floorlamp")
local STYLE = Skin.PROJECTOR
local BANK = STYLE.DEVICE
local SCALE_FACTOR = 1.28
local TEXTURE = "images/kei_projection_plants.tex"
local SHADER = "shaders/vfx_particle.ksh"
local assets = {
    Asset("ANIM", "anim/kei_plant_projector.zip"),
    Asset("IMAGE", TEXTURE),
    Asset("SHADER", SHADER),
}
local prefabs = {
    "collapse_small", "cutgrass", "twigs", "cutreeds", "berries", "berries_juicy",
    "cave_banana", "rock_avocado_fruit", "spoiled_food",
}

local function OnHammered(inst)
    local projector = inst.components.kei_plantprojector
    projector:Stop()
    Power.DisconnectAll(inst)
    inst.components.container:DropEverything()
    if projector.pending then
        for name, amount in pairs(projector.pending) do
            if Prefabs[name] then
                for i = 1, amount do inst.components.lootdropper:SpawnLootPrefab(name) end
            end
        end
        projector.pending = nil
    end
    inst.components.lootdropper:DropLoot()
    local fx = SpawnPrefab("collapse_small")
    fx.Transform:SetPosition(inst.Transform:GetWorldPosition())
    fx:SetMaterial("wood")
    inst:Remove()
end

local function GetStatus(inst)
    if inst._projection_full:value() then return "FULL" end
    if inst._projection_count:value() > 0 then
        if inst._projection_signal_off:value() then return "SIGNAL_OFF" end
        return inst._kei_powered:value() and "ACTIVE" or "NO_POWER"
    end
    if inst.components.container:GetItemInSlot(1) then return "READY" end
    return "GENERIC"
end

local function SetPowerState(inst, powered)
    local blocked = inst.kei_power_work_signal == false
    local changed = inst._kei_powered:value() ~= powered
    if not changed and inst._projection_signal_off:value() == blocked then return end
    inst._projection_signal_off:set(blocked)
    if changed then
        inst._kei_powered:set(powered)
        inst.AnimState:PlayAnimation(powered and "working_pre" or "working_pst")
        inst.AnimState:PushAnimation(powered and "working_loop" or "idle", true)
    end
    if not TheNet:IsDedicated() then inst:PushEvent("keiprojectiondirty") end
end

local function fn()
    local inst = CreateEntity()
    inst.entity:AddTransform()
    inst.entity:AddAnimState()
    inst.entity:AddSoundEmitter()
    inst.entity:AddNetwork()
    Power.MakeDevicePhysics(inst, BANK)
    inst:SetDeploySmartRadius(1)
    inst.entity:AddDynamicShadow()
    inst.DynamicShadow:SetSize(3.3, 1.55)
    inst.AnimState:SetBank(BANK)
    inst.AnimState:SetBuild(BANK)
    inst.AnimState:SetScale(SCALE_FACTOR, SCALE_FACTOR)
    inst.AnimState:PlayAnimation("idle", true)
    inst.AnimState:SetSymbolLightOverride("glow", .85)
    inst:AddTag("structure")
    inst:AddTag("chest")
    inst:AddTag("kei_power_device")
    inst:AddTag("kei_power_node")
    inst.kei_power_node_type = "device"
    inst.kei_power_device = inst
    inst.kei_power_rating = 400
    inst.kei_power_consumption = 0
    inst._kei_powered = net_bool(inst.GUID, BANK .. "._powered", "keiprojectiondirty")
    inst._projection_signal_off = net_bool(inst.GUID, BANK .. ".signal_off", "keiprojectiondirty")
    inst._projection_count = net_byte(inst.GUID, BANK .. ".count", "keiprojectiondirty")
    inst._projection_input = net_string(inst.GUID, BANK .. ".input", "keiprojectiondirty")
    inst._projection_spacing = net_float(inst.GUID, BANK .. ".spacing", "keiprojectiondirty")
    inst._projection_bank = net_hash(inst.GUID, BANK .. ".bank", "keiprojectiondirty")
    inst._projection_build = net_string(inst.GUID, BANK .. ".build", "keiprojectiondirty")
    inst._projection_skin = net_string(inst.GUID, BANK .. ".skin", "keiprojectiondirty")
    inst._projection_stage = net_tinybyte(inst.GUID, BANK .. ".stage", "keiprojectiondirty")
    inst._projection_full = net_bool(inst.GUID, BANK .. ".full", "keiprojectiondirty")
    Skin.Attach(inst, STYLE)
    inst.entity:SetPristine()
    if not TheNet:IsDedicated() then Field.SetUp(inst, TEXTURE, SHADER) end
    if not TheWorld.ismastersim then
        inst.OnEntityReplicated = function(entity) entity.replica.container:WidgetSetup(BANK) end
        return inst
    end

    inst:AddComponent("inspectable")
    inst.components.inspectable.getstatus = GetStatus
    inst.components.inspectable.descriptionfn = function(entity, viewer)
        local text = GetDescription(viewer, entity, GetStatus(entity))
        return (text and text .. "\n" or "") .. Power.DescribeCircuit(entity) .. "\n" .. Automation.DescribeInput(entity)
    end
    inst:AddComponent("container")
    Slots.SetUp(inst)
    inst:AddComponent("kei_plantprojector")
    inst.SetPowerState = SetPowerState
    inst.GetPowerWorkRemaining = function(entity) return entity.components.kei_plantprojector.remaining end
    inst.OnPowerTick = function(entity, dt) entity.components.kei_plantprojector:Advance(dt) end
    Power.RegisterDevice(inst)
    inst:AddComponent("lootdropper")
    inst:AddComponent("workable")
    inst.components.workable:SetWorkAction(ACTIONS.HAMMER)
    inst.components.workable:SetWorkLeft(4)
    inst.components.workable:SetOnFinishCallback(OnHammered)
    inst:ListenForEvent("onbuilt", function(_, data)
        if data and data.builder and data.builder.components.builder then
            Skin.OnPreBuilt(inst, data.builder)
        end
        local center = Power.GetDeviceTileCenter(inst:GetPosition())
        if center then inst.Physics:Teleport(center:Get()) end
        PreventCharacterCollisionsWithPlacedObjects(inst)
        inst.AnimState:PlayAnimation("place")
        inst.AnimState:PushAnimation("idle", true)
    end)
    inst.OnSave = function(entity, data)
        Skin.Save(entity, data)
        return Power.SaveConnections(entity, data)
    end
    inst.OnLoadPostPass = Power.LoadConnections
    inst.OnLoad = function(entity, data)
        Skin.Load(entity, data)
        local saved = data and data.kei_plantprojector
        if saved and saved.input and not Plants.Get(saved.input) then
            -- Third-party AddSimPostInit registrations run after PopulateWorld.
            entity:DoTaskInTime(0, function() entity.components.kei_plantprojector:Restore(saved) end)
        elseif saved then
            entity.components.kei_plantprojector:Restore(saved)
        end
    end
    return inst
end

local function PlacerPostInit(inst)
    inst.components.placer.snap_to_tile = true
    inst.components.placer.onbuilderset = function(ghost)
        local builder = ghost.components.placer.builder
        local controller = builder and builder.components.playercontroller
        local bank = controller and controller.placer_recipe_skin == STYLE.BUILD and STYLE.BUILD or BANK
        ghost.AnimState:SetBank(bank)
        ghost.AnimState:SetBuild(bank)
        ghost.AnimState:PlayAnimation("idle", true)
    end
end

return Prefab(BANK, fn, assets, prefabs),
    Skin.MakePrefab(BANK, STYLE.BUILD),
    MakePlacer(BANK .. "_placer", BANK, BANK, "idle", nil, nil, nil, SCALE_FACTOR, nil, nil,
        PlacerPostInit)
