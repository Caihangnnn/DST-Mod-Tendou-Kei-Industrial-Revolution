require("prefabutil")
local Power = require("kei/power/system")
local Automation = require("kei/power/automation")
local Pulse = require("kei/power/pulse_tower")
local Turret = require("kei/power/em_turret")

local BANK = Turret.BANK
local assets = { Asset("ANIM", "anim/" .. BANK .. ".zip") }
local prefabs = { "collapse_small" }

local function Describe(inst, viewer)
    local text = GetDescription(viewer, inst, Turret.GetStatus(inst))
    return (text and text .. "\n" or "") .. Turret.Describe(inst) .. "\n"
        .. Power.DescribeCircuit(inst) .. "\n" .. Automation.DescribeInput(inst)
end

local function OnBuilt(inst)
    local center = Power.GetDeviceTileCenter(inst:GetPosition())
    if center then inst.Physics:Teleport(center:Get()) end
    PreventCharacterCollisionsWithPlacedObjects(inst)
    inst.SoundEmitter:PlaySound("dontstarve/common/place_structure_stone")
    inst.AnimState:PlayAnimation("deploy")
end

local function OnAnimOver(inst)
    if inst.AnimState:IsCurrentAnimation("fire") or inst.AnimState:IsCurrentAnimation("deploy") then
        Turret.Display(inst)
    end
end

local function OnHammered(inst)
    Power.DisconnectAll(inst)
    inst.components.lootdropper:DropLoot()
    local fx = SpawnPrefab("collapse_small")
    fx.Transform:SetPosition(inst.Transform:GetWorldPosition())
    fx:SetMaterial("stone")
    inst:Remove()
end

local function OnSave(inst, data)
    if inst._em_charge > 0 then data.charge = inst._em_charge end
    data.facing = inst.Transform:GetRotation()
    return Power.SaveConnections(inst, data)
end

local function OnLoad(inst, data)
    if data then
        Turret.SetCharge(inst, data.charge or 0)
        if data.facing then inst.Transform:SetRotation(data.facing) end
    end
end

local function fn()
    local inst = CreateEntity()
    inst.entity:AddTransform()
    inst.entity:AddAnimState()
    inst.entity:AddSoundEmitter()
    inst.entity:AddMiniMapEntity()
    inst.entity:AddDynamicShadow()
    inst.entity:AddNetwork()

    Power.MakeDevicePhysics(inst, BANK)
    inst:SetDeploySmartRadius(1.5)
    inst.DynamicShadow:SetSize(2.62, 1.24)
    inst.MiniMapEntity:SetIcon(BANK .. ".png")
    inst.Transform:SetEightFaced()
    inst.AnimState:SetBank(BANK)
    inst.AnimState:SetBuild(BANK)
    inst.AnimState:SetSymbolLightOverride("glow", .95)
    inst.AnimState:SetSymbolLightOverride("emitter", 1)
    inst.AnimState:PlayAnimation("off", true)
    inst:AddTag("structure")
    inst:AddTag("kei_power_device")
    inst:AddTag("kei_power_node")
    inst.kei_power_node_type = "device"
    inst.kei_power_device = inst
    inst.kei_power_rating = Turret.WATTS
    inst.kei_power_consumption = Turret.WATTS
    inst._kei_powered = net_bool(inst.GUID, BANK .. "._powered", "keipowerstatedirty")
    Turret.InitNetwork(inst)

    inst.entity:SetPristine()
    if not TheWorld.ismastersim then return inst end

    inst._em_charge = 0
    inst:AddComponent("inspectable")
    inst.components.inspectable.getstatus = Turret.GetStatus
    inst.components.inspectable.descriptionfn = Describe
    inst:AddComponent("lootdropper")
    inst:AddComponent("workable")
    inst.components.workable:SetWorkAction(ACTIONS.HAMMER)
    inst.components.workable:SetWorkLeft(4)
    inst.components.workable:SetOnFinishCallback(OnHammered)
    inst:ListenForEvent("onbuilt", OnBuilt)
    inst:ListenForEvent("animover", OnAnimOver)
    inst.SetPowerState = Turret.SetPowered
    inst.GetPowerWorkRemaining = Turret.GetPowerWorkRemaining
    inst.OnPowerTick = Turret.PowerTick
    inst.OnSave = OnSave
    inst.OnLoad = OnLoad
    inst.OnLoadPostPass = Power.LoadConnections
    Power.RegisterDevice(inst)
    return inst
end

local function Place(inst)
    inst.components.placer.snap_to_tile = true
    Pulse.ShowRange(inst, Turret.RADIUS)
end

return Prefab(BANK, fn, assets, prefabs),
    MakePlacer(BANK .. "_placer", BANK, BANK, "ui", nil, nil, nil, nil, nil, nil, Place)
