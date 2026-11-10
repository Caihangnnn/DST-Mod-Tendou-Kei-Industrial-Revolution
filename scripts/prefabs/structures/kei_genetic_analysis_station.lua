require("prefabutil")

local Power = require("kei/power_system")

local BANK = "kei_genetic_analysis_station"
local assets = {
    Asset("ANIM", "anim/kei_genetic_analysis_station.zip"),
    Asset("ANIM", "anim/ui_chest_1x2.zip"),
    Asset("ATLAS", "images/inventoryimages/kei_items_ir.xml"),
    Asset("IMAGE", "images/inventoryimages/kei_items_ir.tex"),
}
local prefabs = { "collapse_small" }

local function OnHammered(inst)
    Power.DisconnectAll(inst)
    if inst.components.container ~= nil then
        inst.components.container:DropEverything()
    end
    if inst.components.lootdropper ~= nil then
        inst.components.lootdropper:DropLoot()
    end
    local fx = SpawnPrefab("collapse_small")
    if fx ~= nil then
        fx.Transform:SetPosition(inst.Transform:GetWorldPosition())
        fx:SetMaterial("wood")
    end
    inst:Remove()
end

local function OnBuilt(inst)
    if TheWorld ~= nil and TheWorld.Map ~= nil then
        local cx, cy, cz = TheWorld.Map:GetTileCenterPoint(inst.Transform:GetWorldPosition())
        if inst.Physics ~= nil then
            inst.Physics:Teleport(cx, cy, cz)
        else
            inst.Transform:SetPosition(cx, cy, cz)
        end
    end
end

local function GetStatus(inst)
    local analyzer = inst.components.kei_seedanalyzer
    if analyzer ~= nil and analyzer.working then
        if analyzer.paused then
            return "NO_POWER"
        else
            return "WORKING"
        end
    end
    local container = inst.components.container
    if container ~= nil and container:GetItemInSlot(2) ~= nil then
        return "DONE"
    end
    if analyzer ~= nil and not analyzer:IsPowered() and container ~= nil and container:GetItemInSlot(1) ~= nil then
        return "NO_POWER"
    end
    if container ~= nil and container:GetItemInSlot(1) ~= nil then
        return "WAITING"
    end
    if analyzer ~= nil and not analyzer:IsPowered() then
        return "NO_POWER"
    end
    return "GENERIC"
end

local function fn()
    local inst = CreateEntity()
    inst.entity:AddTransform()
    inst.entity:AddAnimState()
    inst.entity:AddSoundEmitter()
    inst.entity:AddNetwork()

    MakeObstaclePhysics(inst, 0.7)
    inst.Physics:SetDontRemoveOnSleep(true)
    inst:SetDeploySmartRadius(0.8)

    inst.AnimState:SetBank(BANK)
    inst.AnimState:SetBuild(BANK)
    inst.AnimState:PlayAnimation("on", true)
    inst.AnimState:SetScale(2, 2)

    inst:AddTag("structure")
    inst:AddTag("chest")
    inst:AddTag("kei_power_device")
    inst:AddTag("kei_power_node")
    inst.kei_power_node_type = "device"
    inst.kei_power_device = inst
    inst.kei_power_rating = 400
    inst.kei_power_consumption = 0

    inst._kei_powered = net_bool(inst.GUID, "kei_genetic_analysis_station._powered", "keipowerstatedirty")

    inst.entity:SetPristine()
    if not TheWorld.ismastersim then
        inst.OnEntityReplicated = function(station)
            station.replica.container:WidgetSetup("kei_genetic_analysis_station")
        end
        return inst
    end

    inst:AddComponent("inspectable")
    inst.components.inspectable.getstatus = GetStatus

    inst:AddComponent("container")
    inst.components.container:WidgetSetup("kei_genetic_analysis_station")

    inst:AddComponent("kei_seedanalyzer")

    inst:AddComponent("lootdropper")
    inst:AddComponent("workable")
    inst.components.workable:SetWorkAction(ACTIONS.HAMMER)
    inst.components.workable:SetWorkLeft(4)
    inst.components.workable:SetOnFinishCallback(OnHammered)
    inst:ListenForEvent("onbuilt", OnBuilt)

    Power.RegisterDevice(inst)
    inst:DoTaskInTime(0, function(entity)
        if entity:IsValid() then
            Power.RefreshAll(0)
        end
    end)

    inst.SetPowerState = function(entity, powered)
        entity._kei_powered:set(powered == true)
        entity.is_powered = (powered == true)
        if entity.components.kei_seedanalyzer ~= nil then
            entity.components.kei_seedanalyzer:OnPowerStateChanged(powered == true)
        end
    end

    inst.OnSave = function(entity, data)
        data.powered = entity._kei_powered:value()
        Power.SaveConnections(entity, data)
    end

    inst.OnLoad = function(entity, data)
        if data ~= nil and data.powered then
            entity:DoTaskInTime(0, function(ent)
                if ent:IsValid() then
                    ent:SetPowerState(true)
                end
            end)
        end
    end

    inst.OnLoadPostPass = function(entity, newents, data)
        Power.LoadConnections(entity, newents, data)
    end

    MakeHauntableWork(inst)
    return inst
end

local function PlacerPostInit(inst)
    inst.AnimState:SetScale(2, 2)
    inst.components.placer.snap_to_tile = true
    local outline = SpawnPrefab("tile_outline")
    if outline ~= nil then
        outline.entity:SetParent(inst.entity)
        inst.components.placer:LinkEntity(outline)
    end
end

return Prefab("kei_genetic_analysis_station", fn, assets, prefabs),
    MakePlacer("kei_genetic_analysis_station_placer", BANK, BANK, "on", nil, nil, nil, nil, nil, nil, PlacerPostInit)
