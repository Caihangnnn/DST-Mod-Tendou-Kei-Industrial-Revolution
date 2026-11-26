require("prefabutil")

local Power = require("kei/power/system")
local Automation = require("kei/power/automation")
local ResearchDefs = require("kei/research/defs")
local Charger = require("kei/power/charger")
local FanIce = require("kei/power/fan_ice")
local MakeWire = require("kei/power/wire_prefab")

local DEVICE_VISUAL_SCALE = 2
local BATTERY_HAMMER_ANIM_SPEED = 3

local GetChargerBattery = Charger.GetChargerBattery
local DisableChargerOpening = Charger.DisableChargerOpening
local IsEmptyElectrobank = Charger.IsEmptyElectrobank
local IsFullElectrobank = Charger.IsFullElectrobank
local SetChargerContentsState = Charger.SetChargerContentsState
local GetChargerContentsState = Charger.GetChargerContentsState
local SetChargerMeter = Charger.SetChargerMeter
local RefreshChargerMeter = Charger.RefreshChargerMeter
local QueueChargerAnimationSync = Charger.QueueChargerAnimationSync
local ReconcileChargerAnimation = Charger.ReconcileChargerAnimation
local OnChargerAnimationDirty = Charger.OnChargerAnimationDirty
local OnChargerPauseDirty = Charger.OnChargerPauseDirty
local OnChargerResumeDirty = Charger.OnChargerResumeDirty
local OnChargerProgressDirty = Charger.OnChargerProgressDirty
local StopChargerTask = Charger.StopChargerTask
local StopChargerPostTask = Charger.StopChargerPostTask
local SetChargerAnimation = Charger.SetChargerAnimation
local UpdateChargerPowerDemand = Charger.UpdateChargerPowerDemand
local ReevaluateChargerWorkState = Charger.ReevaluateChargerWorkState
local OnChargerItemGet = Charger.OnChargerItemGet
local OnChargerItemLose = Charger.OnChargerItemLose
local SetChargerPowered = Charger.SetChargerPowered

local FAN_ICE_PER_BLOCK_DURATION = FanIce.FAN_ICE_PER_BLOCK_DURATION
local HasFanIceBlock = FanIce.HasFanIceBlock
local HasFanIceFuel = FanIce.HasFanIceFuel
local UpdateFanIcePowerDemand = FanIce.UpdateFanIcePowerDemand
local StopFanIceTask = FanIce.StopFanIceTask
local SetFanIcePowered = FanIce.SetFanIcePowered
local OnFanIceItemChanged = FanIce.OnFanIceItemChanged

local function SetBatteryVisual(inst)
    if inst == nil or inst.AnimState == nil
        or inst.kei_power_battery_empty_animation == nil
    then
        return
    end
    local animation = (inst.kei_power_battery_level or 0) <= 0
        and inst.kei_power_battery_empty_animation
        or inst.kei_power_battery_full_animation
    if animation ~= nil then
        inst.AnimState:PlayAnimation(animation, true)
    end
end

local function ResumeNearbyPlants(inst)
    if inst == nil or not inst:IsValid() then
        return
    end
    local x, y, z = inst.Transform:GetWorldPosition()
    local radius = (inst.Light ~= nil and inst.Light:GetCalculatedRadius() or 12) * 0.7
    for _, plant in ipairs(TheSim:FindEntities(x, 0, z, radius, nil, { "INLIMBO", "burnt" })) do
        if plant:IsValid() and plant.components.growable ~= nil then
            if plant.components.burnable == nil or not plant.components.burnable:IsBurning() then
                plant.components.growable:Resume()
            end
        end
    end
end

local function SetDeviceAnimation(inst, powered)
    if inst.kei_power_is_charger then
        return
    end
    if (inst.kei_power_battery_capacity or 0) > 0 then
        SetBatteryVisual(inst)
        return
    end
    local animation = powered and inst.kei_power_work_animation
        or inst.kei_power_idle_animation

    if inst.kei_power_animation_powered == powered then
        return
    end

    if inst.Light ~= nil then
        inst.Light:Enable(powered == true)
        if powered then
            inst.AnimState:SetBloomEffectHandle("shaders/anim.ksh")
            if inst.kei_power_is_daylight then
                inst:AddTag("daylight")
                inst:AddTag("lightsource")
            end
        else
            inst.AnimState:ClearBloomEffectHandle()
            if inst.kei_power_is_daylight then
                inst:RemoveTag("daylight")
                inst:RemoveTag("lightsource")
            end
        end
    end

    if inst.components.heater ~= nil then
        if powered then
            if inst.kei_power_heater_endothermic then
                inst.components.heater:SetThermics(false, true)
            else
                inst.components.heater:SetThermics(true, false)
            end
            inst.components.heater.heat = inst.kei_power_heat or 115
        else
            inst.components.heater:SetThermics(false, false)
            inst.components.heater.heat = 0
        end
    end

    if TheWorld ~= nil and TheWorld.ismastersim and inst.SoundEmitter ~= nil and inst.kei_power_sound_toggle ~= nil then
        if not POPULATING and inst.kei_power_animation_powered ~= nil and inst.kei_power_animation_powered ~= powered then
            inst.SoundEmitter:PlaySound(inst.kei_power_sound_toggle)
        end
    end

    inst.kei_power_animation_powered = powered
    if TheWorld ~= nil and TheWorld.ismastersim and inst.kei_power_is_daylight and powered then
        ResumeNearbyPlants(inst)
    end

    local transition_animation = powered
        and inst.kei_power_work_pre_animation
        or inst.kei_power_work_post_animation
    if inst.kei_power_work_pre_animation ~= nil
        or inst.kei_power_work_post_animation ~= nil
    then
        if not POPULATING and transition_animation ~= nil then
            inst.AnimState:PlayAnimation(transition_animation, false)
            inst.AnimState:PushAnimation(animation, true)
        elseif animation ~= nil then
            inst.AnimState:PlayAnimation(animation, true)
        end
        return
    end
    if animation ~= nil then
        inst.AnimState:PlayAnimation(animation, true)
    end
end

FanIce.SetDeviceAnimationFn(SetDeviceAnimation)



local function OnBatteryLevelDirty(inst)
    inst.kei_power_battery_level = inst._kei_battery_level:value()
    SetBatteryVisual(inst)
end

local function OnPowerStateDirty(inst)
    if inst.kei_power_is_charger then
        QueueChargerAnimationSync(inst)
        return
    end
    if inst._kei_powered:value() then
        SetDeviceAnimation(inst, true)
    else
        SetDeviceAnimation(inst, false)
    end
end

local function DeviceOnSave(inst, data)
    data.powered = inst._kei_powered:value()
    if (inst.kei_power_battery_capacity or 0) > 0 then
        data.battery_level = inst.kei_power_battery_level or 0
    end
    if inst.kei_signal_type ~= nil then
        data.signal_settings, data.signal_output = inst.kei_signal_settings, inst.kei_signal_output
    end
    return Power.SaveConnections(inst, data)
end

local function DeviceOnLoad(inst, data)
    if inst.kei_signal_type ~= nil then Automation.Load(inst, data) end
    if data ~= nil and data.battery_level ~= nil then
        inst.kei_power_battery_level = math.max(0, math.min(
            inst.kei_power_battery_capacity or 0, data.battery_level))
        if inst._kei_battery_level ~= nil then
            inst._kei_battery_level:set(inst.kei_power_battery_level)
        end
        SetBatteryVisual(inst)
    end
    -- Power is recomputed from the restored network; never resume stale saved output.
end

local function RestoreConnections(inst, newents, data)
    Power.LoadConnections(inst, newents, data)
end

local function OnDeviceHammered(inst)
    -- Remove every logical connection and all of its generated visual pieces
    -- before handling the device's own contents or deleting the entity.
    -- This applies to generators, ordinary consumers, and the charger.
    Power.DisconnectAll(inst)
    if inst.kei_power_is_charger then
        StopChargerTask(inst)
        StopChargerPostTask(inst)
        if inst.kei_electrobank_pre_task ~= nil then
            inst.kei_electrobank_pre_task:Cancel()
            inst.kei_electrobank_pre_task = nil
        end
        if inst.components.container ~= nil then
            inst.components.container:DropEverything()
        end
    end
    if inst.kei_power_is_fan_ice then
        StopFanIceTask(inst)
        if inst.SoundEmitter ~= nil then
            inst.SoundEmitter:KillSound("fan_loop")
        end
        if inst.components.temperatureoverrider ~= nil then
            inst.components.temperatureoverrider:Disable()
        end
        if inst.components.container ~= nil then
            inst.components.container:DropEverything()
        end
    end
    if inst.components.lootdropper ~= nil then
        local recipe = AllRecipes[inst.prefab] or AllRecipes[inst.prefab .. "_item"]
        if recipe ~= nil then
            local loot = inst.components.lootdropper:GetRecipeLoot(recipe)
            for _, item_name in ipairs(loot) do
                inst.components.lootdropper:SpawnLootPrefab(item_name)
            end
        else
            inst.components.lootdropper:DropLoot()
        end
    end
    local fx = SpawnPrefab("collapse_small")
    if fx ~= nil then
        fx.Transform:SetPosition(inst.Transform:GetWorldPosition())
    end
    inst:Remove()
end

local function PlayBatteryHammerAnimation(inst)
    -- Use the battery's dedicated hit animation, then restore the current
    -- power-state loop after the one-shot animation finishes.
    if inst._kei_hammer_speed_task ~= nil then
        inst._kei_hammer_speed_task:Cancel()
        inst._kei_hammer_speed_task = nil
    end

    inst.AnimState:SetDeltaTimeMultiplier(BATTERY_HAMMER_ANIM_SPEED)
    inst.AnimState:PlayAnimation("on_pre", false)
    inst.AnimState:PushAnimation(
        inst._kei_powered:value() and inst.kei_power_work_animation
            or inst.kei_power_idle_animation,
        true
    )

    local duration = inst.AnimState:GetCurrentAnimationLength()
    inst._kei_hammer_speed_task = inst:DoTaskInTime(
        math.max(FRAMES, duration / BATTERY_HAMMER_ANIM_SPEED),
        function(entity)
            entity._kei_hammer_speed_task = nil
            if entity:IsValid() then
                entity.AnimState:SetDeltaTimeMultiplier(1)
            end
        end
    )
end

local function OnBatteryWorked(inst)
    PlayBatteryHammerAnimation(inst)
    if inst._kei_work_event ~= nil then
        inst._kei_work_event:push()
    end
end


local function MakePowerDevice(prefab, bank, build, tags, config, on_work)
    config = config or {}
    local assets = { Asset("ANIM", "anim/" .. build .. ".zip") }

    local function fn()
        local inst = CreateEntity()

        inst.entity:AddTransform()
        inst.entity:AddAnimState()
        inst.entity:AddSoundEmitter()
        if config.light ~= nil then
            inst.entity:AddLight()
            inst.Light:SetRadius(config.light.radius or 5.5)
            inst.Light:SetFalloff(config.light.falloff or 0.85)
            inst.Light:SetIntensity(config.light.intensity or 0.75)
            inst.Light:SetColour(unpack(config.light.colour or { 0.65, 0.65, 0.5 }))
            inst.Light:Enable(false)
        end
        inst.entity:AddNetwork()

        MakeObstaclePhysics(inst, 0.42)
        inst.Physics:SetDontRemoveOnSleep(true)
        inst:SetDeploySmartRadius(0.5)
        inst.Transform:SetEightFaced()

        inst.AnimState:SetBank(bank)
        inst.AnimState:SetBuild(build)
        inst.kei_power_idle_animation = config.idle_animation or "off"
        inst.kei_power_work_animation = config.work_animation
            or inst.kei_power_idle_animation
        inst.kei_power_work_pre_animation = config.work_pre_animation
        inst.kei_power_work_post_animation = config.work_post_animation
        inst.kei_power_battery_full_animation = config.battery_full_animation
        inst.kei_power_battery_empty_animation = config.battery_empty_animation
        inst.kei_power_set_battery_visual = SetBatteryVisual
        inst.kei_power_sound_toggle = config.sound_toggle
        inst.kei_power_animation_powered = false
        inst.AnimState:PlayAnimation(inst.kei_power_idle_animation, true)
        -- Enlarge only the rendered device.  Physics remains the same
        -- alchemy-engine-sized obstacle created above.
        local visual_scale = config.visual_scale or DEVICE_VISUAL_SCALE
        inst.AnimState:SetScale(visual_scale, visual_scale)

        inst:AddTag("structure")
        inst:AddTag("kei_power_device")
        inst:AddTag("kei_power_node")
        inst.kei_power_node_type = "device"
        for _, tag in ipairs(tags) do
            inst:AddTag(tag)
        end

        inst.kei_power_device = inst
        inst.kei_power_generation = config.power_generation or 0
        inst.kei_power_consumption = config.power_consumption or 0
        inst.kei_power_battery_capacity = config.battery_capacity or 0
        inst.kei_power_battery_level = config.battery_initial
            or inst.kei_power_battery_capacity
        inst.kei_power_fuel_type = config.fuel_type
        inst.kei_power_fuel_rate = config.fuel_rate or 0
        inst.kei_power_work_signal = config.default_work_signal ~= false
        inst.kei_power_battery_full_build = config.battery_full_build
        inst.kei_power_battery_empty_build = config.battery_empty_build
        inst.kei_power_is_charger = config.is_charger == true
        inst.kei_power_is_fan_ice = config.is_fan_ice == true
        inst.kei_power_is_daylight = config.daylight == true
        inst.kei_power_light_radius = config.light and config.light.radius or 5.5
        if inst.kei_power_is_fan_ice then
            inst.kei_power_consumption = 0
        end
        if inst.kei_power_is_charger then
            inst.kei_power_idle_animation = "off"
            inst.kei_power_work_animation = "working_loop"
            -- An empty charger must not draw power.  Demand is enabled only
            -- after an empty mobile battery has finished the insert animation.
            inst.kei_power_consumption = 0
        end
        if inst.kei_power_is_charger then
            inst.kei_electrobank_power = config.power_consumption
                or Power.ELECTROBANK_CHARGER_POWER
            inst.kei_electrobank_charge_progress = 0
            inst.kei_electrobank_pre_done = false
            inst.kei_electrobank_powered = false
            inst._kei_charger_animation = net_string(
                inst.GUID,
                prefab .. "._charger_animation",
                "keichargeranimationdirty"
            )
            inst._kei_charger_progress = net_float(
                inst.GUID,
                prefab .. "._charger_progress",
                "keichargerprogressdirty"
            )
            inst._kei_charger_pause = net_event(
                inst.GUID,
                prefab .. "._charger_pause",
                "keichargerpausedirty"
            )
            inst._kei_charger_resume = net_event(
                inst.GUID,
                prefab .. "._charger_resume",
                "keichargerresumeddirty"
            )
            inst._kei_charger_progress:set(0)
            -- All authored meter layers are present in every charger
            -- animation. Explicitly hide them before the first frame is
            -- rendered so a newly spawned, empty charger cannot look full.
            SetChargerMeter(inst, 0)
            inst._kei_charger_contents = net_tinybyte(
                inst.GUID,
                prefab .. "._contents",
                "keichargercontentsdirty"
            )
            inst._kei_charger_contents:set(0)
        end
        inst._kei_powered = net_bool(inst.GUID, prefab .. "._powered", "keipowerstatedirty")
        if (config.battery_capacity or 0) > 0 then
            inst._kei_battery_level = net_float(inst.GUID, prefab .. "._battery_level", "keibatteryleveldirty")
            inst._kei_battery_level:set(inst.kei_power_battery_level)
        end
        if on_work ~= nil then
            inst._kei_work_event = net_event(inst.GUID, prefab .. "._work")
        end
        if config.heater ~= nil then
            inst:AddTag("HASHEATER")
        end
        if inst.kei_power_is_fan_ice then
            inst:AddComponent("temperatureoverrider")
        end
        if ResearchDefs.STATIONS[prefab] ~= nil then
            inst:AddTag("kei_research_station")
        end
        if config.signal_type ~= nil then
            Automation.InitNetwork(inst, config.signal_type)
            if config.signal_type ~= "battery" then inst:AddTag("kei_signal_device") end
        end
        inst.entity:SetPristine()

        if not TheWorld.ismastersim then
            inst:ListenForEvent("keipowerstatedirty", OnPowerStateDirty)
            inst:DoTaskInTime(0, function()
                if inst:IsValid() and inst._kei_powered ~= nil and inst._kei_powered:value() then
                    SetDeviceAnimation(inst, true)
                end
            end)
            if inst.kei_power_is_charger then
                inst:ListenForEvent("keichargeranimationdirty", OnChargerAnimationDirty)
                inst:ListenForEvent("keichargerprogressdirty", OnChargerProgressDirty)
                inst:ListenForEvent("keichargerpausedirty", OnChargerPauseDirty)
                inst:ListenForEvent("keichargerresumeddirty", OnChargerResumeDirty)
                -- Net variables may already contain the server value before
                -- the dirty listeners are installed. Apply that value
                -- immediately instead of relying on a later dirty event.
                RefreshChargerMeter(inst)
                -- A charger can change from paused to powered without its
                -- animation name changing, so do not rely solely on dirty
                -- events to resume `working_loop`.
                inst._kei_charger_animation_reconcile_task = inst:DoPeriodicTask(
                    0.1,
                    ReconcileChargerAnimation
                )
                -- The initial net value may already be present before the
                -- dirty listener is installed. Refresh once on the next
                -- simulation tick as well, so a newly created client charger
                -- cannot retain an authored/full frame.
                inst:DoTaskInTime(0, RefreshChargerMeter)
            end
            if inst._kei_battery_level ~= nil then
                inst:ListenForEvent("keibatteryleveldirty", OnBatteryLevelDirty)
            end
            if on_work ~= nil then
                inst:ListenForEvent(prefab .. "._work", PlayBatteryHammerAnimation)
            end
            return inst
        end

        inst:AddComponent("inspectable")
        inst:AddComponent("lootdropper")
        if ResearchDefs.STATIONS[prefab] ~= nil then
            inst:AddComponent("kei_researchstation")
            inst.components.kei_researchstation.definition = ResearchDefs.STATIONS[prefab]
        end
        if config.signal_type ~= nil then Automation.Publish(inst) end
        if config.signal_type == "temperature" then
            inst:AddComponent("temperature")
            inst.components.temperature:SetTemperature(TheWorld.state.temperature)
        end
        inst.components.inspectable.descriptionfn = function(entity)
            local text = entity.kei_signal_type ~= nil and Automation.Description(entity) or ""
            if not entity:HasTag("kei_signal_device") then
                text = text .. (text ~= "" and "\n" or "") .. Power.DescribeCircuit(entity)
            end
            local lab = entity.components.kei_researchstation
            if lab ~= nil then
                text = text .. string.format("\n在线研究 %d 人 | 最后完成还需 %d 秒",
                    lab.count or 0, math.ceil(lab.remaining or 0))
            end
            if entity.components.fueled ~= nil then
                text = text .. string.format("\n剩余燃料：%.0f / %.0f 秒（满负载）",
                    entity.components.fueled.currentfuel, entity.components.fueled.maxfuel)
            end
            return text
        end
        if config.heater ~= nil then
            inst:AddComponent("heater")
            local heat = type(config.heater) == "table" and config.heater.heat or 115
            inst.kei_power_heat = heat
            inst.kei_power_heater_endothermic = type(config.heater) == "table" and config.heater.endothermic == true
            if type(config.heater) == "table" and config.heater.radius_cutoff ~= nil then
                inst.components.heater:SetHeatRadiusCutoff(config.heater.radius_cutoff)
            end
            inst.components.heater:SetThermics(false, false)
            inst.components.heater.heat = 0
        end
        if inst.kei_power_is_fan_ice then
            inst.kei_fan_power = config.power_consumption or 200
            inst.kei_power_consumption = 0
            inst.kei_fan_ice_time_left = 0
            inst.kei_fan_working = false
            inst.SetFanIcePowered = SetFanIcePowered

            inst:AddComponent("container")
            inst.components.container:WidgetSetup("kei_fanice")
            inst.components.container.onopenfn = function(entity)
                entity.SoundEmitter:PlaySound("dontstarve/common/icebox_open")
            end
            inst.components.container.onclosefn = function(entity)
                entity.SoundEmitter:PlaySound("dontstarve/common/icebox_close")
            end

            inst:AddComponent("preserver")
            inst.components.preserver:SetPerishRateMultiplier(0)

            local override_radius = config.temperatureoverrider and config.temperatureoverrider.radius or 10
            local override_temp = config.temperatureoverrider and config.temperatureoverrider.temperature or 5
            inst.components.temperatureoverrider:SetRadius(override_radius)
            inst.components.temperatureoverrider:SetTemperature(override_temp)
            inst.components.temperatureoverrider:Disable()

            inst:ListenForEvent("itemget", OnFanIceItemChanged)
            inst:ListenForEvent("itemlose", OnFanIceItemChanged)

            inst.OnEntitySleep = function(entity)
                if entity.SoundEmitter ~= nil then
                    entity.SoundEmitter:KillSound("fan_loop")
                end
            end
            inst.OnEntityWake = function(entity)
                if entity.kei_fan_working and entity.SoundEmitter ~= nil and not entity.SoundEmitter:PlayingSound("fan_loop") then
                    entity.SoundEmitter:PlaySound("dontstarve/common/fan_twirl_LP", "fan_loop")
                end
            end
        end
        if inst.kei_power_is_charger then
            inst:AddComponent("container")
            inst.components.container:WidgetSetup("kei_electrobank_charger_small")
            DisableChargerOpening(inst)
            inst.components.container.onopenfn = function(entity)
                entity:PushEvent("kei_charger_opened")
            end
            inst.components.container.onclosefn = function(entity)
                entity:PushEvent("kei_charger_closed")
            end
            inst:ListenForEvent("itemget", OnChargerItemGet)
            inst:ListenForEvent("itemlose", OnChargerItemLose)
        end
        if (config.fuel_capacity or 0) > 0 then
            inst:AddComponent("fueled")
            inst.components.fueled.fueltype = config.fuel_type or FUELTYPE.BURNABLE
            inst.components.fueled.accepting = true
            inst.components.fueled.maxfuel = config.fuel_capacity
            inst.components.fueled:InitializeFuelLevel(config.initial_fuel
                or config.fuel_capacity)
            inst.components.fueled:SetDepletedFn(function(entity)
                Power.RefreshAll(0)
            end)
        end
        if config.fuels ~= nil then
            inst.components.fueled.accepting = false
            inst:AddComponent("trader")
            inst.components.trader:SetAbleToAcceptTest(function(entity, item, giver, count)
                local value = config.fuels[item.prefab]
                if value == nil then return false, "KEI_INVALID_FUEL" end
                if item.components.container ~= nil and not item.components.container:IsEmpty() then
                    return false, "KEI_FUEL_NOT_EMPTY"
                end
                if entity.components.fueled.currentfuel + value * (count or 1) > entity.components.fueled.maxfuel + 0.001 then
                    return false, "KEI_FUEL_FULL"
                end
                return true
            end)
            inst.components.trader.onaccept = function(entity, giver, item, count)
                entity.components.fueled:DoDelta(config.fuels[item.prefab] * (count or 1))
                if config.empty_return ~= nil then
                    local empty = SpawnPrefab(config.empty_return)
                    if empty ~= nil then
                        if (count or 1) > 1 then empty.components.stackable:SetStackSize(count) end
                        if giver ~= nil and giver.components.inventory ~= nil then
                            giver.components.inventory:GiveItem(empty)
                        else empty.Transform:SetPosition(entity.Transform:GetWorldPosition()) end
                    end
                end
                Power.RefreshAll(0)
            end
        end
        if config.solar then
            inst.GetGenerationAvailability = function()
                return not TheWorld:HasTag("cave") and TheWorld.state.isday and 1 or 0
            end
        end
        Power.RegisterDevice(inst)
        inst:DoTaskInTime(0, function(entity)
            if entity:IsValid() then
                -- Devices no longer inherit connections from nodes on the
                -- same tile.  All device-to-node connections must be made
                -- explicitly with the wire interaction.
                Power.RefreshAll(0)
            end
        end)
        inst:AddComponent("workable")
        inst.components.workable:SetWorkAction(ACTIONS.HAMMER)
        inst.components.workable:SetWorkLeft(3)
        if on_work ~= nil then
            inst.components.workable:SetOnWorkCallback(on_work)
        end
        inst.components.workable:SetOnFinishCallback(OnDeviceHammered)
        if inst.kei_power_is_daylight then
            inst:WatchWorldState("isnight", function(entity, isnight)
                if isnight and entity._kei_powered ~= nil and entity._kei_powered:value() then
                    ResumeNearbyPlants(entity)
                end
            end)
        end

        inst.SetPowerState = function(entity, powered)
            entity._kei_powered:set(powered == true)
            if entity.kei_power_is_charger then
                SetChargerPowered(entity, powered == true)
            elseif entity.kei_power_is_fan_ice then
                SetFanIcePowered(entity, powered == true)
            else
                SetDeviceAnimation(entity, powered == true)
            end
        end
        inst.OnSave = DeviceOnSave
        inst.OnLoad = DeviceOnLoad
        inst.OnLoadPostPass = RestoreConnections
        if inst.kei_power_is_charger then
            inst.OnSave = function(entity, data)
                local refs = DeviceOnSave(entity, data)
                data.charger_progress = entity.kei_electrobank_charge_progress or 0
                data.charger_pre_done = entity.kei_electrobank_pre_done == true
                return refs
            end
            inst.OnLoad = function(entity, data)
                DeviceOnLoad(entity, data)
                entity.kei_electrobank_loading = true
                if data ~= nil then
                    entity.kei_electrobank_charge_progress = math.max(0, math.min(
                        1,
                        data.charger_progress or 0
                    ))
                    entity.kei_electrobank_pre_done = data.charger_pre_done == true
                    if entity._kei_charger_progress ~= nil then
                        entity._kei_charger_progress:set(entity.kei_electrobank_charge_progress)
                    end
                end
            end
            inst.OnLoadPostPass = function(entity, newents, data)
                RestoreConnections(entity, newents, data)
                entity:DoTaskInTime(0, function(charger)
                    if not charger:IsValid() then
                        return
                    end
                    if charger.kei_electrobank_pre_task ~= nil then
                        charger.kei_electrobank_pre_task:Cancel()
                        charger.kei_electrobank_pre_task = nil
                    end
                    local battery = GetChargerBattery(charger)
                    SetChargerContentsState(charger, GetChargerContentsState(charger))
                    if IsFullElectrobank(battery) then
                        charger.kei_electrobank_pre_done = false
                        charger.kei_power_consumption = 0
                        DisableChargerOpening(charger)
                        SetChargerAnimation(charger, "on")
                    elseif IsEmptyElectrobank(battery) then
                        DisableChargerOpening(charger)
                        -- A loaded empty battery follows the same state as a
                        -- newly inserted one: start at working_loop, then
                        -- switch to stop if the circuit cannot currently power it.
                        charger.kei_electrobank_pre_done = true
                        SetChargerAnimation(charger, "working_loop")
                        UpdateChargerPowerDemand(charger)
                    else
                        -- An empty charger has no progress to display.
                        SetChargerMeter(charger, 0)
                        DisableChargerOpening(charger)
                        SetChargerAnimation(charger, "off")
                    end
                    charger.kei_electrobank_loading = nil
                    Power.RefreshAll(0)
                    if IsEmptyElectrobank(GetChargerBattery(charger)) then
                        ReevaluateChargerWorkState(charger)
                    end
                end)
            end
        end
        if inst.kei_power_is_fan_ice then
            inst.OnSave = function(entity, data)
                local refs = DeviceOnSave(entity, data)
                data.fan_ice_time_left = entity.kei_fan_ice_time_left or 0
                return refs
            end
            inst.OnLoad = function(entity, data)
                DeviceOnLoad(entity, data)
                if data ~= nil and data.fan_ice_time_left ~= nil then
                    entity.kei_fan_ice_time_left = data.fan_ice_time_left
                end
            end
            inst.OnLoadPostPass = function(entity, newents, data)
                RestoreConnections(entity, newents, data)
                entity:DoTaskInTime(0, function(fan)
                    if not fan:IsValid() then
                        return
                    end
                    UpdateFanIcePowerDemand(fan)
                    if HasFanIceBlock(fan) and (fan.kei_fan_ice_time_left == nil or fan.kei_fan_ice_time_left <= 0) then
                        fan.kei_fan_ice_time_left = FAN_ICE_PER_BLOCK_DURATION
                    end
                    Power.RefreshAll(0)
                    if fan._kei_powered ~= nil and fan._kei_powered:value() and HasFanIceFuel(fan) then
                        SetFanIcePowered(fan, true)
                    else
                        SetFanIcePowered(fan, false)
                    end
                end)
            end
        end
        return inst
    end

    return Prefab(prefab, fn, assets)
end

local prefabs = {
    MakePowerDevice("kei_generator_wood", "kei_generator_wood", "kei_generator_wood",
        { "kei_power_source" }, {
            power_generation = 400, idle_animation = "on", work_animation = "working_loop",
            fuel_capacity = 960, initial_fuel = 0, fuel_rate = 1,
            fuels = { log = 120, charcoal = 120, boards = 480 },
        }),
    MakePowerDevice("kei_solar_panel", "kei_solar_panel", "kei_solar_panel",
        { "kei_power_source" }, {
            power_generation = 600, solar = true, idle_animation = "on", work_animation = "working_loop",
        }),
    MakePowerDevice("kei_generator_nuclear", "kei_generator_nuclear", "kei_generator_nuclear",
        { "kei_power_source" }, {
            power_generation = 2000, idle_animation = "off", work_animation = "working_loop",
            fuel_capacity = 1920, initial_fuel = 0, fuel_rate = 1,
            fuels = { alterguardianhatshard = 480 },
        }),
    MakePowerDevice("kei_electrobank_discharger_large", "kei_electrobank_discharger_large", "kei_electrobank_discharger_large",
        { "kei_power_source" }, {
            power_generation = 400, idle_animation = "off", work_animation = "working_loop",
            fuel_capacity = 120, initial_fuel = 0, fuel_rate = 1,
            fuels = { kei_electrobank = 60 }, empty_return = "kei_emptyelectrobank",
        }),
    MakePowerDevice("kei_smartbattery", "kei_smartbattery", "kei_smartbattery",
        {}, { battery_capacity = 2000, battery_initial = 0, signal_type = "battery",
            idle_animation = "on", work_animation = "working_loop" }),
    MakePowerDevice("kei_logic_not", "kei_logic_wires", "kei_logic_wires",
        {}, { signal_type = "not", visual_scale = 2, idle_animation = "LR", work_animation = "LR" }),
    MakePowerDevice("kei_sensor_light", "kei_floorlamp_bristle_blossom", "kei_floorlamp_bristle_blossom",
        {}, { signal_type = "light", visual_scale = 0.9, idle_animation = "off" }),
    MakePowerDevice("kei_sensor_time", "kei_research_space", "kei_research_space",
        {}, { signal_type = "time", visual_scale = 0.65, idle_animation = "on" }),
    MakePowerDevice("kei_sensor_temperature", "kei_space_heater", "kei_space_heater",
        {}, { signal_type = "temperature", visual_scale = 0.9, idle_animation = "on" }),
    MakePowerDevice(
        "kei_dev_generator",
        "kei_dev_generator",
        "kei_dev_generator",
        { "kei_power_source" },
        {
            power_generation = Power.TEST_GENERATOR_POWER,
            idle_animation = "off",
            work_animation = "working_loop",
        }
    ),
    MakePowerDevice(
        "kei_batterysm",
        "kei_batterySm",
        "kei_batterysm",
        { "kei_power_consumer" },
        {
            power_consumption = 480,
            idle_animation = "off",
            work_animation = "working_loop",
        },
        OnBatteryWorked
    ),
    MakePowerDevice(
        "kei_research_center",
        "kei_research_center",
        "kei_research_center",
        { "kei_power_consumer" },
        {
            power_consumption = 400,
            idle_animation = "on",
            work_pre_animation = "working_pre",
            work_animation = "working_loop",
            work_post_animation = "working_pst",
        }
    ),
    MakePowerDevice(
        "kei_research_center2",
        "kei_research_center2",
        "kei_research_center2",
        { "kei_power_consumer" },
        {
            power_consumption = 800,
            idle_animation = "on",
            work_pre_animation = "working_pre",
            work_animation = "working_loop",
            work_post_animation = "working_pst",
        }
    ),
    MakePowerDevice(
        "kei_research_space",
        "kei_research_space",
        "kei_research_space",
        { "kei_power_consumer" },
        {
            power_consumption = 1200,
            visual_scale = DEVICE_VISUAL_SCALE * 0.8,
            idle_animation = "on",
            work_pre_animation = "working_pre",
            work_animation = "kei_working_loop",
            work_post_animation = "working_pst",
        }
    ),
    MakePowerDevice(
        "kei_material_research_centre",
        "kei_material_research_centre",
        "kei_material_research_centre",
        { "kei_power_consumer" },
        {
            power_consumption = 1600,
            visual_scale = DEVICE_VISUAL_SCALE * 0.8,
            idle_animation = "on",
            work_pre_animation = "working_pre",
            work_animation = "working_loop",
            work_post_animation = "working_pst",
        }
    ),
    MakePowerDevice(
        "kei_electrobank_charger_small",
        "kei_electrobank_charger_small",
        "kei_electrobank_charger_small",
        { "kei_power_consumer" },
        {
            power_consumption = Power.ELECTROBANK_CHARGER_POWER,
            is_charger = true,
            idle_animation = "off",
            work_animation = "working_loop",
        }
    ),
    MakePowerDevice(
        "kei_floorlamp_bristle_blossom",
        "kei_floorlamp_bristle_blossom",
        "kei_floorlamp_bristle_blossom",
        { "kei_power_consumer", "lamp" },
        {
            power_consumption = 50,
            idle_animation = "off",
            work_animation = "on",
            sound_toggle = "dontstarve/common/together/mushroom_lamp/lantern_1_on",
            light = {
                radius = 5.5,
                falloff = 0.85,
                intensity = 0.75,
                colour = { 0.65, 0.65, 0.5 },
            },
        }
    ),
    MakePlacer(
        "kei_floorlamp_bristle_blossom_placer",
        "kei_floorlamp_bristle_blossom",
        "kei_floorlamp_bristle_blossom",
        "place",
        false,
        true,
        nil,
        2,
        nil,
        "eight"
    ),
    MakePowerDevice(
        "kei_space_heater",
        "kei_space_heater",
        "kei_space_heater",
        { "kei_power_consumer", "wildfireprotected" },
        {
            power_consumption = 200,
            idle_animation = "on",
            work_pre_animation = "working_pre",
            work_animation = "working_loop",
            work_post_animation = "working_pst",
            sound_toggle = "dontstarve/common/together/dragonfly_furnace/light",
            light = {
                radius = 1.0,
                falloff = 0.9,
                intensity = 0.5,
                colour = { 235 / 255, 121 / 255, 12 / 255 },
            },
            heater = {
                heat = 115,
            },
        }
    ),
    MakePlacer(
        "kei_space_heater_placer",
        "kei_space_heater",
        "kei_space_heater",
        "place",
        false,
        true,
        nil,
        2,
        nil,
        "eight"
    ),
    MakePowerDevice(
        "kei_fanice",
        "kei_fanice",
        "kei_fanice",
        { "kei_power_consumer", "wildfireprotected", "fridge" },
        {
            power_consumption = 200,
            is_fan_ice = true,
            idle_animation = "off",
            work_pre_animation = "working_pre",
            work_animation = "working_loop",
            work_post_animation = "working_pst",
            temperatureoverrider = {
                radius = 10,
                temperature = 5,
            },
            heater = {
                heat = 5,
                endothermic = true,
                radius_cutoff = 10,
            },
        }
    ),
    MakePlacer(
        "kei_fanice_placer",
        "kei_fanice",
        "kei_fanice",
        "place",
        false,
        true,
        nil,
        2,
        nil,
        "eight"
    ),
    Prefab("kei_fanIce", function()
        return SpawnPrefab("kei_fanice")
    end),
    MakePowerDevice(
        "kei_sun_lamp",
        "kei_sun_lamp",
        "kei_sun_lamp",
        { "kei_power_consumer", "lamp" },
        {
            power_consumption = 200,
            daylight = true,
            idle_animation = "off",
            work_animation = "on",
            sound_toggle = "dontstarve/common/together/mushroom_lamp/lantern_1_on",
            light = {
                radius = 12,
                falloff = 0.75,
                intensity = 0.75,
                colour = { 223 / 255, 208 / 255, 69 / 255 },
            },
        }
    ),
    MakePlacer(
        "kei_sun_lamp_placer",
        "kei_sun_lamp",
        "kei_sun_lamp",
        "place",
        false,
        true,
        nil,
        2,
        nil,
        "eight"
    ),
    -- Each ordinary wire grade has its own node prefab and visual build.
    MakeWire("kei_power_wire_node", true, "power", "kei_utilities_electric", "None", "kei_utilities_electric"),
    MakeWire("kei_power_conduct_wire_node", true, "power", "kei_utilities_electric_conduct", "None", "kei_utilities_electric_conduct"),
    MakeWire("kei_power_hiwatt_wire_node", true, "power", "kei_utilities_electric_conduct_hiwatt", "None", "kei_utilities_electric_conduct_hiwatt"),
    MakeWire("kei_power_wire_segment", false),
    MakeWire(
        "kei_logic_wire_node",
        true,
        "signal",
        "kei_logic_wires",
        "None",
        "signal"
    ),
    MakeWire("kei_logic_wire_segment", false, "signal"),
}

return unpack(prefabs)