require("prefabutil")
local Power = require("kei/power/system")
local Automation = require("kei/power/automation")
local Pulse = require("kei/power/pulse_tower")
local Cannon = require("kei/power/meteor_cannon")

local BANK = Cannon.BANK
local assets = { Asset("ANIM", "anim/" .. BANK .. ".zip"), Asset("ANIM", "anim/meteor.zip") }
local prefabs = { "collapse_small", Cannon.FX }
local drops = { "rocks", "flint", "moonrocknugget", "rock_moon_shell" }

local function Status(inst)
    if inst.kei_power_work_signal == false then return "SIGNAL_OFF" end
    return inst._kei_powered:value() and "ACTIVE" or "GENERIC"
end

local function Describe(inst, viewer)
    local text = GetDescription(viewer, inst, Status(inst)) or ""
    return string.format("%s\n半径 %d 块地皮，功率 %d W，已击碎 %d 颗陨石。\n%s\n%s",
        text, Cannon.RADIUS / TILE_SCALE, Cannon.WATTS, inst._intercepts,
        Power.DescribeCircuit(inst), Automation.DescribeInput(inst))
end

local function SetPowered(inst, on)
    if inst._kei_powered:value() == on then return end
    inst._kei_powered:set(on)
    local anim = inst.AnimState
    local loop = on and "idle" or "off"
    if POPULATING then
        anim:PlayAnimation(loop, true)
        return
    end
    -- Reverse the current pose if a signal changes during startup.
    local start = anim:IsCurrentAnimation(on and "close" or "open")
        and anim:GetCurrentAnimationNumFrames() - 1 - anim:GetCurrentAnimationFrame() or 0
    anim:PlayAnimation(on and "open" or "close")
    if start > 0 then anim:SetFrame(start) end
    anim:PushAnimation(loop, true)
end

local function OnBuilt(inst)
    local center = Power.GetDeviceTileCenter(inst:GetPosition())
    if center then inst.Physics:Teleport(center:Get()) end
    PreventCharacterCollisionsWithPlacedObjects(inst)
    inst.SoundEmitter:PlaySound("dontstarve/common/place_structure_stone")
    inst.AnimState:PlayAnimation("deploy")
    inst.AnimState:PushAnimation("off", true)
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
    data.intercepts = inst._intercepts
    data.facing = inst.Transform:GetRotation()
    return Power.SaveConnections(inst, data)
end

local function OnLoad(inst, data)
    if not data then return end
    inst._intercepts = data.intercepts or 0
    if data.facing then inst.Transform:SetRotation(data.facing) end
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
    inst.DynamicShadow:SetSize(2.92, 1.34)
    inst.MiniMapEntity:SetIcon(BANK .. ".png")
    inst.Transform:SetEightFaced()
    inst.AnimState:SetBank(BANK)
    inst.AnimState:SetBuild(BANK)
    inst.AnimState:SetSymbolLightOverride("glow", 1)
    inst.AnimState:SetSymbolLightOverride("lens", 1)
    inst.AnimState:PlayAnimation("off", true)
    inst:AddTag("structure")
    inst:AddTag(BANK)
    inst:AddTag("kei_power_device")
    inst:AddTag("kei_power_node")
    inst.kei_power_node_type = "device"
    inst.kei_power_device = inst
    inst.kei_power_rating = Cannon.WATTS
    inst.kei_power_consumption = Cannon.WATTS
    inst._kei_powered = net_bool(inst.GUID, BANK .. "._powered", "keipowerstatedirty")
    inst.entity:SetPristine()
    if not TheWorld.ismastersim then return inst end

    inst._intercepts = 0
    inst:AddComponent("inspectable")
    inst.components.inspectable.getstatus = Status
    inst.components.inspectable.descriptionfn = Describe
    inst:AddComponent("lootdropper")
    inst:AddComponent("workable")
    inst.components.workable:SetWorkAction(ACTIONS.HAMMER)
    inst.components.workable:SetWorkLeft(4)
    inst.components.workable:SetOnFinishCallback(OnHammered)
    inst:ListenForEvent("onbuilt", OnBuilt)
    inst.SetPowerState = SetPowered
    inst.OnSave = OnSave
    inst.OnLoad = OnLoad
    inst.OnLoadPostPass = Power.LoadConnections
    Power.RegisterDevice(inst)
    return inst
end

local function Place(inst)
    inst.components.placer.snap_to_tile = true
    Pulse.ShowRange(inst, Cannon.RADIUS)
end

return Prefab(BANK, fn, assets, prefabs),
    Prefab(Cannon.FX, Cannon.Burst, assets, drops),
    MakePlacer(BANK .. "_placer", BANK, BANK, "ui", nil, nil, nil, nil, nil, nil, Place)
