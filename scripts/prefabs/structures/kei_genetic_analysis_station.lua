require("prefabutil")

local Power = require("kei/power/system")
local Automation = require("kei/power/automation")

local Skin = require("kei/skins/floorlamp")
local STYLE = Skin.ANALYZER
local BANK = STYLE.DEVICE
local assets = {
    Asset("ANIM", "anim/kei_genetic_analysis_station.zip"),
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

local function OnBuilt(inst, data)
    -- Unlike a kit, a recipe placed directly on the ground only receives onbuilt.
    if data and data.builder and data.builder.components.builder then
        Skin.OnPreBuilt(inst, data.builder)
    end
    if TheWorld ~= nil and TheWorld.Map ~= nil then
        local cx, cy, cz = TheWorld.Map:GetTileCenterPoint(inst.Transform:GetWorldPosition())
        if inst.Physics ~= nil then
            inst.Physics:Teleport(cx, cy, cz)
        else
            inst.Transform:SetPosition(cx, cy, cz)
        end
    end
    PreventCharacterCollisionsWithPlacedObjects(inst)
    inst.AnimState:PlayAnimation("place", false)
    inst.AnimState:PushAnimation("on", true)
end

local function GetStatus(inst)
    local analyzer = inst.components.kei_seedanalyzer
    if inst.kei_power_work_signal == false then return "SIGNAL_OFF" end
    if analyzer ~= nil and analyzer.working then
        if analyzer.paused then
            return "NO_POWER"
        else
            return "WORKING"
        end
    end
    local container = inst.components.container
    for slot = 5, 8 do
        if container:GetItemInSlot(slot) then return "DONE" end
    end
    if analyzer and not analyzer:IsPowered() then return "NO_POWER" end
    for slot = 1, 4 do
        if container:GetItemInSlot(slot) then return "WAITING" end
    end
    return "GENERIC"
end

-- Match the research stations in warm daylight. Only the powered display
-- has a brightness floor. Its symbol is absent in both idle animations.
local function UpdateAnalyzerLighting(inst)
    local red, _, blue = TheSim:GetAmbientColour()
    if inst._kei_lab_red == red and inst._kei_lab_blue == blue then
        return
    end
    inst._kei_lab_red, inst._kei_lab_blue = red, blue
    local ambient = red / 255
    local warmth = math.max(0, red - blue) / 255
    -- Keep the cool glass legible in warm sunlight. Leave the base skin
    -- and moonlight unchanged, and clear this tint when sweeping back.
    local dew = Skin.IsEnabled(inst) and math.min(warmth, 0.38) or 0
    inst.AnimState:SetSymbolLightOverride("lab", ambient)
    inst.AnimState:SetSymbolMultColour("lab", 1 - 0.55 * warmth - 0.45 * dew, 1 - 0.32 * warmth - 0.12 * dew, 1, 1)
    inst.AnimState:SetSymbolLightOverride("lab_glow", math.max(0.7, ambient))
    inst.AnimState:SetSymbolMultColour("lab_glow", 1 - 0.9 * dew, 1 - 0.23 * dew, 1, 1)
end

local function StartAnalyzerLighting(inst)
    UpdateAnalyzerLighting(inst)
    if not inst._kei_lab_light_task then
        inst._kei_lab_light_task = inst:DoPeriodicTask(0.2, UpdateAnalyzerLighting)
    end
end

local function StopAnalyzerLighting(inst)
    if inst._kei_lab_light_task then
        inst._kei_lab_light_task:Cancel()
        inst._kei_lab_light_task = nil
    end
end

local function fn()
    local inst = CreateEntity()
    inst.entity:AddTransform()
    inst.entity:AddAnimState()
    inst.entity:AddSoundEmitter()
    inst.entity:AddNetwork()

    Power.MakeDevicePhysics(inst, BANK)
    inst:SetDeploySmartRadius(0.8)

    inst.AnimState:SetBank(BANK)
    inst.AnimState:SetBuild(BANK)
    inst.AnimState:PlayAnimation("on", true)
    inst.AnimState:SetScale(2, 2)

    inst.entity:AddDynamicShadow()
    inst.DynamicShadow:SetSize(3.55, 1.64)
    if not TheNet:IsDedicated() then
        inst.OnEntityWake = StartAnalyzerLighting
        inst.OnEntitySleep = StopAnalyzerLighting
        if not inst:IsAsleep() then
            StartAnalyzerLighting(inst)
        end
    end

    inst:AddTag("structure")
    inst:AddTag("chest")
    inst:AddTag("kei_power_device")
    inst:AddTag("kei_power_node")
    inst.kei_power_node_type = "device"
    inst.kei_power_device = inst
    inst.kei_power_rating = 400
    inst.kei_power_consumption = 0

    inst._kei_powered = net_bool(inst.GUID, "kei_genetic_analysis_station._powered", "keipowerstatedirty")

    Skin.Attach(inst, STYLE)
    inst.entity:SetPristine()
    if not TheWorld.ismastersim then
        inst.OnEntityReplicated = function(station)
            station.replica.container:WidgetSetup("kei_genetic_analysis_station")
        end
        return inst
    end

    inst:AddComponent("inspectable")
    inst.components.inspectable.getstatus = GetStatus
    inst.components.inspectable.descriptionfn = function(entity, viewer)
        local description = GetDescription(viewer, entity, GetStatus(entity))
        return (description and description .. "\n" or "") .. Automation.DescribeInput(entity)
    end

    inst:AddComponent("container")
    inst.components.container:WidgetSetup("kei_genetic_analysis_station")

    require("kei/power/output_slot").AllowInternalWrites(inst.components.container)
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
        data.analyzer_slots = 8
        Skin.Save(entity, data)
        return Power.SaveConnections(entity, data)
    end
    inst.OnPreLoad = function(entity, data)
        -- Legacy two-slot saves put the finished stack in today's second input.
        local items = data and data.container and data.container.items
        if items and not data.analyzer_slots and items[2] and not items[5] then
            items[5], items[2] = items[2], nil
        end
    end
    inst.OnLoad = function(entity, data)
        Skin.Load(entity, data)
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
    inst.components.placer.onbuilderset = function(ghost)
        local builder = ghost.components.placer.builder
        local controller = builder and builder.components.playercontroller
        local bank = controller and controller.placer_recipe_skin == STYLE.BUILD and STYLE.BUILD or BANK
        ghost.AnimState:SetBank(bank)
        ghost.AnimState:SetBuild(bank)
        ghost.AnimState:PlayAnimation("on", true)
    end
    local outline = SpawnPrefab("tile_outline")
    if outline ~= nil then
        outline.entity:SetParent(inst.entity)
        inst.components.placer:LinkEntity(outline)
    end
end

return Prefab("kei_genetic_analysis_station", fn, assets, prefabs),
    Skin.MakePrefab(BANK, STYLE.BUILD),
    MakePlacer("kei_genetic_analysis_station_placer", BANK, BANK, "on", nil, nil, nil, nil, nil, nil, PlacerPostInit)
