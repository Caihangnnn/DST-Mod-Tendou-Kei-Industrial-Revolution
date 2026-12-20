require("prefabutil")
local Power = require("kei/power/system")
local Automation = require("kei/power/automation")
local Lures = require("kei/power/holo_lures")
local Pulse = require("kei/power/pulse_tower")

local BANK = "kei_holo_lures"
local assets = { Asset("ANIM", "anim/" .. BANK .. ".zip") }
local prefabs = { "collapse_small" }

local function GetStatus(inst)
    if inst.kei_power_work_signal == false then return "SIGNAL_OFF" end
    return inst._kei_powered:value() and "ACTIVE" or "GENERIC"
end

local function Describe(inst, viewer)
    local text = GetDescription(viewer, inst, GetStatus(inst))
    return (text and text .. "\n" or "") .. Power.DescribeCircuit(inst) .. "\n" .. Automation.DescribeInput(inst)
end

local function SetPowerState(inst, powered)
    if inst._kei_powered:value() == powered then return end
    inst._kei_powered:set(powered)
    Lures.SetActive(inst, powered)
    inst.AnimState:PlayAnimation(inst._lure_prefix .. (powered and "working_pre" or "working_pst"))
    inst.AnimState:PushAnimation(inst._lure_prefix .. (powered and "working_loop" or "idle"), true)
end

local function OnBuilt(inst)
    local center = Power.GetDeviceTileCenter(inst:GetPosition())
    if center then inst.Physics:Teleport(center:Get()) end
    PreventCharacterCollisionsWithPlacedObjects(inst)
    inst.SoundEmitter:PlaySound("dontstarve/common/salt_lick_craft")
    inst.AnimState:PlayAnimation(inst._lure_prefix .. "place")
    inst.AnimState:PushAnimation(inst._lure_prefix .. (inst._kei_powered:value() and "working_loop" or "idle"), true)
end

local function OnHammered(inst)
    Power.DisconnectAll(inst)
    inst.components.lootdropper:DropLoot()
    local fx = SpawnPrefab("collapse_small")
    fx.Transform:SetPosition(inst.Transform:GetWorldPosition())
    fx:SetMaterial("stone")
    inst:Remove()
end

local function OnRemove(inst)
    if inst._kei_powered:value() then Lures.SetActive(inst, false) end
end

local function MakeLure(name, prefix)
    local function fn()
        local inst = CreateEntity()
        inst.entity:AddTransform()
        inst.entity:AddAnimState()
        inst.entity:AddSoundEmitter()
        inst.entity:AddMiniMapEntity()
        inst.entity:AddDynamicShadow()
        inst.entity:AddNetwork()
        Power.MakeDevicePhysics(inst, name)
        inst:SetDeploySmartRadius(1)
        inst.DynamicShadow:SetSize(1.8, .86)
        inst.MiniMapEntity:SetIcon(name .. ".png")
        inst.AnimState:SetBank(BANK)
        inst.AnimState:SetBuild(BANK)
        inst.AnimState:SetSymbolLightOverride("glow", .95)
        inst.AnimState:PlayAnimation(prefix .. "idle", true)
        inst:AddTag("structure")
        inst:AddTag("kei_power_device")
        inst:AddTag("kei_power_node")
        inst.kei_power_node_type = "device"
        inst.kei_power_device = inst
        inst.kei_power_rating = Lures.WATTS
        inst.kei_power_consumption = Lures.WATTS
        inst._kei_powered = net_bool(inst.GUID, name .. "._powered", "keipowerstatedirty")
        inst.entity:SetPristine()
        if not TheWorld.ismastersim then return inst end

        inst._lure_prefix = prefix
        inst:AddComponent("inspectable")
        inst.components.inspectable.getstatus = GetStatus
        inst.components.inspectable.descriptionfn = Describe
        inst:AddComponent("lootdropper")
        inst:AddComponent("workable")
        inst.components.workable:SetWorkAction(ACTIONS.HAMMER)
        inst.components.workable:SetWorkLeft(4)
        inst.components.workable:SetOnFinishCallback(OnHammered)
        inst:ListenForEvent("onbuilt", OnBuilt)
        inst:ListenForEvent("onremove", OnRemove)
        inst.SetPowerState = SetPowerState
        inst.OnSave = Power.SaveConnections
        inst.OnLoadPostPass = Power.LoadConnections
        Power.RegisterDevice(inst)
        return inst
    end
    return Prefab(name, fn, assets, prefabs)
end

local function Place(inst)
    inst.components.placer.snap_to_tile = true
    Pulse.ShowRange(inst, Lures.RADIUS)
end

return MakeLure("kei_salt_lure", "salt_"),
    MakeLure("kei_meat_lure", "meat_"),
    MakePlacer("kei_salt_lure_placer", BANK, BANK, "salt_ui", nil, nil, nil, nil, nil, nil, Place),
    MakePlacer("kei_meat_lure_placer", BANK, BANK, "meat_ui", nil, nil, nil, nil, nil, nil, Place)
