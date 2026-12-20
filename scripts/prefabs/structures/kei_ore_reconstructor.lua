require("prefabutil")
local Ore = require("kei/ore/catalog")
local Power = require("kei/power/system")
local Automation = require("kei/power/automation")
local Projection = require("kei/ore/projection")
local Site = require("kei/ore/site")
local BANK = "kei_ore_reconstructor"
local assets = { Asset("ANIM", "anim/" .. BANK .. ".zip") }

local function OnHammered(inst)
    Power.DisconnectAll(inst)
    inst.components.lootdropper:DropLoot()
    local fx = SpawnPrefab("collapse_small")
    fx.Transform:SetPosition(inst.Transform:GetWorldPosition())
    fx:SetMaterial("rock")
    inst:Remove()
end

local function DisplayName(inst)
    local def = Ore.Get(inst._ore_sample:value())
    if not def then return end
    local state = inst._ore_state:value()
    local label = STRINGS.KEI_ORE_STATUS[state] or ""
    if state ~= "READY" then label = label .. " " .. inst._ore_percent:value() .. "%" end
    return STRINGS.NAMES.KEI_ORE_RECONSTRUCTOR .. " · " .. def.name .. "\n" .. label
end

local function Describe(inst, viewer)
    local unit = inst.components.kei_orereconstructor
    local text = GetDescription(viewer, inst, unit:Status()) or ""
    local def = Ore.Get(unit.sample)
    if def and not unit.output then
        text = text .. string.format("\n%s · 剩余 %d 秒", def.name, math.ceil(unit.remaining))
    end
    return text .. "\n" .. Power.DescribeCircuit(inst) .. "\n" .. Automation.DescribeInput(inst)
end

local function SetPowerState(inst, powered)
    local blocked = inst.kei_power_work_signal == false
    local changed = inst._kei_powered:value() ~= powered
    if not changed and inst._ore_signal_off == blocked then return end
    inst._ore_signal_off = blocked
    if changed then
        inst._kei_powered:set(powered)
        inst.AnimState:PlayAnimation(powered and "working_pre" or "working_pst")
        inst.AnimState:PushAnimation(powered and "working_loop" or "idle", true)
    end
    inst.components.kei_orereconstructor:Publish()
end

local function fn()
    local inst = CreateEntity()
    inst.entity:AddTransform()
    inst.entity:AddAnimState()
    inst.entity:AddNetwork()
    -- The pad is walkable. A solid obstacle here would strand players
    -- outside mining range of small statues, marble trees and loose drops.
    inst:SetDeploySmartRadius(Site.RADIUS)
    inst.kei_power_tile_radius = Site.RADIUS
    -- Carry the cable under the ring to the centre plate. Keep the window clear.
    inst.kei_wire_cover_radius = Site.RADIUS * .91
    inst:SetPhysicsRadiusOverride(1.1)
    inst.AnimState:SetBank(BANK)
    inst.AnimState:SetBuild(BANK)
    inst.AnimState:PlayAnimation("idle", true)
    inst.AnimState:SetSymbolLightOverride("glow", .9)
    inst:AddTag("structure")
    inst:AddTag(BANK)
    inst:AddTag("kei_power_device")
    inst:AddTag("kei_power_node")
    inst.kei_power_node_type = "device"
    inst.kei_power_device = inst
    inst.kei_power_rating = Ore.POWER
    inst.kei_power_consumption = 0
    inst._kei_powered = net_bool(inst.GUID, BANK .. ".powered", "keioredirty")
    inst._ore_sample = net_string(inst.GUID, BANK .. ".sample", "keioredirty")
    inst._ore_state = net_string(inst.GUID, BANK .. ".state", "keioredirty")
    inst._ore_percent = net_byte(inst.GUID, BANK .. ".percent", "keioredirty")
    inst.displaynamefn = DisplayName
    inst.entity:SetPristine()
    Projection.SetUp(inst)
    if not TheWorld.ismastersim then return inst end

    inst:AddComponent("inspectable")
    inst.components.inspectable.descriptionfn = Describe
    inst:AddComponent("kei_orereconstructor")
    inst.SetPowerState = SetPowerState
    inst.GetPowerWorkRemaining = function(entity) return entity.components.kei_orereconstructor.remaining or 0 end
    inst.OnPowerTick = function(entity, dt) entity.components.kei_orereconstructor:Advance(dt) end
    Power.RegisterDevice(inst)
    inst:AddComponent("lootdropper")
    inst:AddComponent("workable")
    inst.components.workable:SetWorkAction(ACTIONS.HAMMER)
    inst.components.workable:SetWorkLeft(4)
    inst.components.workable:SetOnFinishCallback(OnHammered)
    inst:ListenForEvent("onbuilt", function()
        inst.Transform:SetPosition(Site.Center(inst:GetPosition()):Get())
        inst.AnimState:PlayAnimation("place")
        inst.AnimState:PushAnimation("idle", true)
    end)
    inst.OnSave = Power.SaveConnections
    inst.OnLoadPostPass = Power.LoadConnections
    return inst
end

local function ScanFx()
    local inst = CreateEntity()
    inst.entity:AddTransform()
    inst.entity:AddAnimState()
    inst.entity:AddNetwork()
    inst:AddTag("FX")
    inst:AddTag("NOCLICK")
    inst.AnimState:SetBank(BANK)
    inst.AnimState:SetBuild(BANK)
    inst.AnimState:SetFinalOffset(2)
    inst.AnimState:SetLightOverride(1)
    inst.AnimState:PlayAnimation("scan")
    inst.entity:SetPristine()
    if not TheWorld.ismastersim then return inst end
    inst.persists = false
    inst:ListenForEvent("animover", inst.Remove)
    return inst
end

return Prefab(BANK, fn, assets, Ore.Dependencies()),
    Prefab("kei_ore_scan_fx", ScanFx, assets),
    MakePlacer(BANK .. "_placer", BANK, BANK, "idle", nil, nil, nil, nil, nil, nil, Projection.Place)
