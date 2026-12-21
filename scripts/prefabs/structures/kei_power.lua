require("prefabutil")

local Power = require("kei/power/system")
local DeviceSkin = require("kei/skins/floorlamp")
local Automation = require("kei/power/automation")
local ResearchDefs = require("kei/research/defs")
local DataMiner = require("kei/power/data_miner")
local DiscPress = require("kei/power/disc_press")
local Synth = require("kei/power/battery_synth")
local MinerVisual = require("kei/power/miner_visual")
local BatterySlots = require("kei/power/battery_slots")
local Charger = require("kei/power/charger")
local Cell = require("kei/power/cell_visual")
local FanIce = require("kei/power/fan_ice")
local OilWell = require("kei/power/oil_well")
local PetrolVisual = require("kei/power/petrol_visual")
local WoodVisual = require("kei/power/wood_visual")
local SolarVisual = require("kei/power/solar_visual")
local Tide = require("kei/power/tidal")
local Wind = require("kei/power/wind")
local Pulse = require("kei/power/pulse_tower")
local SkyField = require("kei/power/sky_field")
local Star = require("kei/power/star_devices")
local Storage = require("kei/power/storage_visual")
local Thermal = require("kei/power/thermal_visual")
local MakeWire = require("kei/power/wire_prefab")

local DEVICE_VISUAL_SCALE = 2
local BATTERY_HAMMER_ANIM_SPEED = 3
local PETROL_METER_LEVELS = 29

local SetChargerMeter = Charger.SetChargerMeter
local RefreshChargerMeter = Charger.RefreshChargerMeter
local StopChargerPostTask = Charger.StopChargerPostTask
local SetChargerPowered = Charger.SetChargerPowered

local FAN_ICE_PER_BLOCK_DURATION = FanIce.FAN_ICE_PER_BLOCK_DURATION
local HasFanIceBlock = FanIce.HasFanIceBlock
local HasFanIceFuel = FanIce.HasFanIceFuel
local UpdateFanIcePowerDemand = FanIce.UpdateFanIcePowerDemand
local SetFanIcePowered = FanIce.SetFanIcePowered
local OnFanIceItemChanged = FanIce.OnFanIceItemChanged

local function UpdatePetrolMeter(inst)
    local fueled = inst.components.fueled
    local oil = inst.components.container:GetItemInSlot(1)
    local stack = oil ~= nil and oil.components.stackable or nil
    -- The slot holds sealed units, and fueled holds the remainder of the opened unit.
    local available = (stack ~= nil and stack:StackSize() or 0) * fueled.maxfuel + fueled.currentfuel
    local slot_capacity = stack ~= nil and (stack.originalmaxsize or stack.maxsize) or TUNING.STACK_SIZE_SMALLITEM
    local capacity = (slot_capacity + 1) * fueled.maxfuel
    local level = available > 0.001 and math.min(PETROL_METER_LEVELS,
        math.ceil(PETROL_METER_LEVELS * available / capacity)) or 0
    if level == inst.kei_petrol_meter_level then return end
    inst.kei_petrol_meter_level = level
    if level == 0 then
        inst.AnimState:ClearOverrideSymbol("energy_meter_fill")
    else
        inst.AnimState:OverrideSymbol("energy_meter_fill", inst.AnimState:GetBuild(), string.format("petrol_gauge_%02d", level))
    end
end

local function SetBatteryVisual(inst)
    if inst and inst._storage_frames then return Storage.Refresh(inst) end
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

-- The server owns this queue: the power flag alone cannot distinguish
-- an empty socket from a seated shard on a disconnected generator.
local REACTOR_TURN = 168
local REACTOR_RETURN = 36

local BRAKING_CLIPS = { "park_a", "park_b", "eject_a", "eject_b" }

local function ReactorPhase(anim)
    if anim:IsCurrentAnimation("working_loop") then
        return anim:GetCurrentAnimationTime() / anim:GetCurrentAnimationLength() % 1
    end
    for _, phase in ipairs(BRAKING_CLIPS) do
        if anim:IsCurrentAnimation(phase) then
            local frame = anim:GetCurrentAnimationTime() / FRAMES
            local offset = 0.5 * math.max(0, 1 - frame / REACTOR_RETURN) ^ 1.5
            return phase:sub(-1) == "a" and offset or 1 - offset
        end
    end
end

-- A short logic pulse can reverse the lift before the shard has travelled
-- all the way. Both clips use the same height curve in opposite directions.
local function PlayReactorLift(anim, rising, target)
    local clip = rising and "working_pre" or "working_pst"
    local reverse = anim:IsCurrentAnimation(rising and "working_pst" or "working_pre")
    local t = 0
    if reverse then
        local duration = anim:GetCurrentAnimationLength() - (rising and FRAMES or 0)
        t = 1 - math.min(1, anim:GetCurrentAnimationTime() / duration)
    end
    anim:PlayAnimation(clip)
    if t > 0 then
        local frames = math.floor(anim:GetCurrentAnimationLength() / FRAMES + 0.5)
        local frame = math.floor(t * (rising and frames or frames - 1) + 0.5)
        anim:SetFrame(math.min(frames - 1, frame))
    end
    anim:PushAnimation(target, true)
end

local function SetReactorAnimation(inst, powered)
    local loaded = inst:GetGenerationAvailability() > 0
    local target = not loaded and "off" or powered and "working_loop" or "on"
    local previous = inst._kei_reactor_target or "off"
    inst.kei_power_animation_powered = powered
    if target == previous then return end
    inst._kei_reactor_target = target
    local anim = inst.AnimState
    if POPULATING or inst._kei_loading_core then
        anim:PlayAnimation(target, true)
        return
    end

    -- The rotating hoop and its two braking arcs use the same baked poses.
    -- Enter the nearest return frame instead of snapping back to the front.
    local phase = ReactorPhase(anim)
    local lotus = DeviceSkin.IsEnabled(inst) and DeviceSkin.NUCLEAR.VISUAL
    if lotus and phase == nil and lotus.MoveCore(anim, target) then return end
    if powered and loaded then
        if phase ~= nil then
            anim:PlayAnimation(target, true)
            anim:SetFrame(math.floor(phase * REACTOR_TURN + 0.5) % REACTOR_TURN)
        else
            PlayReactorLift(anim, true, target)
        end
    elseif phase ~= nil then
        local offset = 2 * math.min(phase, 1 - phase)
        local frame = math.floor(REACTOR_RETURN * (1 - offset ^ (2 / 3)) + 0.5)
        local clip = (loaded and "park_" or "eject_") .. (phase <= 0.5 and "a" or "b")
        anim:PlayAnimation(clip)
        anim:SetFrame(frame)
        if lotus then return lotus.FinishTurn(anim, clip, target) end
        if loaded then anim:PushAnimation("working_pst", false) end
        anim:PushAnimation(target, true)
    elseif loaded and anim:IsCurrentAnimation("working_pre") then
        PlayReactorLift(anim, false, target)
    elseif loaded and previous == "off" then
        anim:PlayAnimation("insert")
        anim:PushAnimation(target, true)
    else
        anim:PlayAnimation(target, true)
    end
end

-- Both lamps have paired deployment clips. Keep the mechanical pose if
-- power changes before the assembly finishes.
local function DeployLamp(inst, frame)
    local powered = inst._kei_powered:value()
    local anim = inst.AnimState
    anim:PlayAnimation(powered and "deploy_lit" or "deploy", false)
    if frame ~= nil then anim:SetFrame(frame) end
    anim:PushAnimation(powered and inst.kei_power_work_animation or inst.kei_power_idle_animation, true)
end

local function SetDeviceAnimation(inst, powered)
    if inst.prefab == "kei_disc_press" then return DiscPress.SetPowered(inst, powered) end
    if inst.prefab == "kei_battery_synth" then return Synth.SetPowered(inst, powered) end
    if inst._star_kind then return Star.SetPowered(inst, powered) end
    if inst._storage_frames then return Storage.SetFlow(inst, powered) end
    if inst.prefab == "kei_sky_field" then return SkyField.SetPowered(inst, powered) end
    if inst.prefab == "kei_pulse_tower" then return Pulse.SetPowered(inst, powered) end
    if inst.prefab == "kei_wind_turbine" then return Wind.SetPowered(inst, powered) end
    if inst.prefab == "kei_oil_well" then return OilWell.SetPowered(inst, powered) end
    if inst.prefab == "kei_generator_petrol" then return PetrolVisual.SetPowered(inst, powered) end
    if inst.prefab == "kei_generator_wood" then return WoodVisual.SetPowered(inst, powered) end
    if inst._kei_miner_visual then return MinerVisual.SetPowered(inst, powered) end
    if inst.prefab == "kei_solar_panel" then SolarVisual.Prepare(inst, powered) end
    if inst.kei_power_core_item ~= nil then
        if TheWorld.ismastersim then SetReactorAnimation(inst, powered) end
        return
    end
    if inst.kei_power_is_charger or inst.kei_uses_signal_animation then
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
            if not inst._thermal_frames and not inst._kei_lamp then
                inst.AnimState:SetBloomEffectHandle("shaders/anim.ksh")
            end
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
    if inst.prefab == "kei_turbine_reef" then return Tide.Transition(inst, powered) end
    if TheWorld ~= nil and TheWorld.ismastersim and inst.kei_power_is_daylight and powered then
        ResumeNearbyPlants(inst)
    end

    -- The server sends the complete transition queue, including the exact
    -- return route. A client dirty event must not restart the animation locally.
    local style = inst._kei_device_style
    if style and style.VISUAL and DeviceSkin.IsEnabled(inst) then
        if TheWorld.ismastersim then style.VISUAL.SetWorking(inst, powered) end
        return
    end
    if inst._kei_lamp then
        -- Light state is local. The server owns the animation queue.
        if not TheWorld.ismastersim then return end
        local anim = inst.AnimState
        if anim:IsCurrentAnimation("deploy") or anim:IsCurrentAnimation("deploy_lit") then
            return DeployLamp(inst, anim:GetCurrentAnimationFrame())
        end
    end
    if inst._thermal_frames then return Thermal.Play(inst, powered) end
    if inst._kei_cell_display then return Cell.Play(inst, powered and "working_loop" or "stop") end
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
    if inst._kei_powered:value() then
        SetDeviceAnimation(inst, true)
    else
        SetDeviceAnimation(inst, false)
    end
end

local function DeviceOnSave(inst, data)
    data.powered = inst._kei_powered:value()
    if inst._kei_device_style then DeviceSkin.Save(inst, data) end
    data.star_seconds = inst._star_seconds
    data.synth_seconds = inst._synth_seconds
    data.press_seconds, data.press_target = inst._press_seconds, inst._press_target
    if inst._pulse_charge ~= nil then data.pulse_charge = inst._pulse_charge end
    data.disk_progress, data.disk_calibrated = inst.kei_disk_progress, inst.kei_disk_calibrated
    if (inst.kei_power_battery_capacity or 0) > 0 then
        data.battery_level = inst.kei_power_battery_level or 0
    end
    if inst.kei_signal_type ~= nil then
        data.signal_settings, data.signal_output = inst.kei_signal_settings, inst.kei_signal_output
        data.gate_elapsed = inst.kei_gate_elapsed and math.max(0, inst.kei_gate_elapsed)
    end
    return Power.SaveConnections(inst, data)
end

local function DeviceOnLoad(inst, data)
    if inst._kei_device_style then DeviceSkin.Load(inst, data) end
    if inst._star_seconds ~= nil then Star.Load(inst, data) end
    if inst._press_seconds ~= nil and data then DiscPress.Load(inst, data) end
    if inst._synth_seconds ~= nil and data then Synth.Load(inst, data) end
    if inst.kei_disk_progress ~= nil and data then DataMiner.Load(inst, data) end
    if inst._pulse_charge ~= nil and data then
        inst._pulse_charge = math.clamp(tonumber(data.pulse_charge) or 0, 0, Pulse.PERIOD)
    end
    -- Legacy reactors stored seconds of fuel. Fueled omitted its save data at full charge.
    if inst.kei_power_core_item ~= nil and data ~= nil and data.container == nil
        and (data.fueled ~= nil and (data.fueled.fuel or 0) > 0
            or data.fueled == nil and data.powered ~= nil)
        and inst.components.container:IsEmpty() then
        inst.components.container:GiveItem(SpawnPrefab(inst.kei_power_core_item), 1)
    end
    if inst.kei_power_cell_seconds then
        inst.kei_electrobank_loading = nil
        inst:RefillDischarger()
    end
    if inst.UpdateFuelMeter ~= nil then inst:UpdateFuelMeter() end
    if inst.kei_signal_type ~= nil then Automation.Load(inst, data) end
    if data ~= nil and data.battery_level ~= nil then
        inst.kei_power_battery_level = math.max(0, math.min(
            inst.kei_power_battery_capacity or 0, data.battery_level))
        if inst._kei_battery_level ~= nil then
            inst._kei_battery_level:set(inst.kei_power_battery_level)
        end
        SetBatteryVisual(inst)
    end
    inst._kei_loading_core = nil
    -- Power is recomputed from the restored network; never resume stale saved output.
end

local function RestoreConnections(inst, newents, data)
    Power.LoadConnections(inst, newents, data)
end

local function OnDeviceHammered(inst)
    -- Remove every logical connection and all of its generated visual pieces
    -- before handling the device's own contents or deleting the entity.
    -- This applies to generators, ordinary consumers, and the charger.
    if inst.kei_power_cell_seconds then inst.kei_electrobank_loading = true end
    Power.DisconnectAll(inst)
    if inst.kei_power_is_charger then StopChargerPostTask(inst) end
    if inst.kei_power_is_charger or inst.kei_power_cell_seconds then
        if inst.components.container ~= nil then
            local input = inst.components.container:GetItemInSlot(1)
            if input then input.components.inventoryitem.islockedinslot = false end
            inst.components.container:DropEverything()
        end
    end
    if inst.kei_power_is_fan_ice then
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
    if inst.kei_power_slot_fuel ~= nil or inst.kei_power_core_item ~= nil or inst.kei_disk_progress ~= nil
        or inst._star_seconds ~= nil or inst._press_seconds ~= nil or inst._synth_seconds ~= nil then
        inst.components.container:DropEverything()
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


-- A deposited cell fills the existing reserve and returns its casing to the lower slot.
local function RefillDischarger(inst)
    if inst.kei_electrobank_loading or inst.kei_electrobank_converting or inst.kei_charger_transferring then return end
    local fueled = inst.components.fueled
    local seconds = inst.kei_power_cell_seconds
    while fueled.maxfuel - fueled.currentfuel + 1e-8 >= seconds and BatterySlots.ConvertOne(inst) do
        fueled:DoDelta(seconds)
    end
    BatterySlots.UpdateState(inst)
    Cell.UpdateContents(inst)
end

local function OnDischargerContentsChanged(inst)
    BatterySlots.UpdateState(inst)
    -- Finish the slot/stack operation before exchanging cells or refreshing the circuit.
    if inst.kei_refill_task == nil then
        inst.kei_refill_task = inst:DoTaskInTime(0, function(entity)
            entity.kei_refill_task = nil
            RefillDischarger(entity)
            Power.RefreshAll(0)
        end)
    end
end

-- Keep the blue and white housing distinct under DST's warm daylight.
-- The housing follows ambient light down to zero. The original 0.7 light
-- floor keeps the placement and working effects visible in dim light.
local function ApplyStationLighting(anim, ambient, warmth)
    anim:SetSymbolLightOverride("lab", ambient)
    anim:SetSymbolMultColour("lab", 1 - 0.55 * warmth, 1 - 0.32 * warmth, 1, 1)
    anim:SetSymbolLightOverride("lab_glow", math.max(0.7, ambient))
end

local function UpdateStationLighting(inst)
    if inst._star_arms and not TheWorld.ismastersim then Star.CheckAlignment(inst) end
    local red, _, blue = TheSim:GetAmbientColour()
    if inst._kei_lab_red == red and inst._kei_lab_blue == blue then
        return
    end
    inst._kei_lab_red, inst._kei_lab_blue = red, blue
    local ambient = red / 255
    local warmth = math.max(0, red - blue) / 255
    if inst._thermal_frames then return Thermal.UpdateLighting(inst, ambient, warmth) end
    if inst._kei_cell_display then return Cell.UpdateLighting(inst, ambient, warmth) end
    if inst._kei_miner_visual then return MinerVisual.UpdateLighting(inst, ambient, warmth) end
    local style = inst._kei_device_style
    if style and style.VISUAL and DeviceSkin.IsEnabled(inst) then
        return style.VISUAL.UpdateLighting(inst, ambient, warmth)
    end
    if style == DeviceSkin.NUCLEAR then
        inst.AnimState:SetSymbolMultColour("lab_glow", 1, 1, 1, 1)
    end
    ApplyStationLighting(inst.AnimState, ambient, warmth)
    if inst._star_arms then
        for _, arm in ipairs(inst._star_arms) do
            ApplyStationLighting(arm.AnimState, ambient, warmth)
        end
    end
end

local function StartStationLighting(inst)
    if inst._star_arms then Star.QueueAlignment(inst) end
    UpdateStationLighting(inst)
    if not inst._kei_lab_light_task then
        inst._kei_lab_light_task = inst:DoPeriodicTask(0.2, UpdateStationLighting)
    end
end

local function StopStationLighting(inst)
    if inst._kei_lab_light_task then
        inst._kei_lab_light_task:Cancel()
        inst._kei_lab_light_task = nil
    end
end

local function OnDeviceBuilt(inst)
    inst.AnimState:PlayAnimation("place", false)
    inst.AnimState:PushAnimation(inst.kei_power_idle_animation, true)
end

local function MakePowerDevice(prefab, bank, build, tags, config, on_work)
    config = config or {}
    local ground_scale = Power.GROUND_DEVICE_SCALES[prefab]
    local sensor = Power.SENSOR_BASES[prefab]
    local station = ResearchDefs.STATIONS[prefab]
    local cell_station = config.is_charger or config.cell_seconds ~= nil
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

        if ground_scale then
            local physics = inst.entity:AddPhysics()
            physics:SetMass(0)
            physics:SetCollisionGroup(COLLISION.OBSTACLES)
            physics:SetCollisionMask(COLLISION.GROUND)
            physics:SetSphere(0.42)
            physics:SetDontRemoveOnSleep(true)
            Power.SetGroundDeviceVisual(inst)
        elseif config.tidal then
            MakeWaterObstaclePhysics(inst, Tide.RADIUS, 2, 0.75)
            inst:AddTag("ignorewalkableplatforms")
            inst.Physics:SetDontRemoveOnSleep(true)
        elseif config.star ~= "gate" then -- The pad must admit a player at its centre.
            Power.MakeDevicePhysics(inst, prefab)
        end
        inst:SetDeploySmartRadius(0.5)
        if sensor then
            inst.Transform:SetFourFaced()
        elseif not ground_scale and not station and not config.tidal and not config.wind and not config.pulse and not config.sky_field and not config.star and not config.storage_frames
            and not config.thermal_frames and not cell_station and not config.is_oil_well and not config.disc_press and not config.synth then
            inst.Transform:SetEightFaced()
        end

        inst.AnimState:SetBank(bank)
        inst.AnimState:SetBuild(build)
        -- The readout stays visible in low light without emitting light onto the sensor.
        if sensor then inst.AnimState:SetSymbolLightOverride("signal_lamp", 1) end
        if prefab == "kei_generator_petrol" then PetrolVisual.SetUp(inst) end
        if prefab == "kei_generator_wood" then WoodVisual.SetUp(inst) end
        if config.data_miner then MinerVisual.SetUp(inst) end
        if config.disc_press or config.synth then
            inst.entity:AddMiniMapEntity()
            inst.MiniMapEntity:SetIcon(prefab .. ".tex")
        end
        if config.is_oil_well then
            inst.AnimState:SetFinalOffset(3)
            inst.AnimState:SetSymbolLightOverride("pump_lit", 1)
            inst.AnimState:SetSymbolLightOverride("meter_fill", .7)
        end
        if config.lamp then
            inst._kei_lamp = true
            inst.AnimState:SetSymbolLightOverride("lamp_lit", 1)
        end
        inst.kei_power_core_item = config.core_item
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
        -- A device's footprint stays fixed across animations and camera angles.
        local visual_scale = ground_scale or (sensor and sensor.scale) or (station and station.visual_scale)
            or config.visual_scale or DEVICE_VISUAL_SCALE
        inst.AnimState:SetScale(visual_scale, visual_scale)
        local shadow_size = sensor and sensor.shadow or config.shadow_size
        if shadow_size ~= nil then
            inst.entity:AddDynamicShadow()
            inst.DynamicShadow:SetSize(shadow_size[1] * visual_scale, shadow_size[2] * visual_scale)
        end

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
        inst.kei_power_cell_seconds = config.cell_seconds
        inst.kei_power_is_fan_ice = config.is_fan_ice == true
        inst.kei_power_is_daylight = config.daylight == true
        inst.kei_power_light_radius = config.light and config.light.radius or 5.5
        if inst.kei_power_is_fan_ice then
            inst.kei_power_consumption = 0
        end
        if inst.kei_power_is_charger then
            inst.kei_power_idle_animation = "off"
            inst.kei_power_work_animation = "working_loop"
            -- The input draws power only while there is room for its output.
            inst.kei_power_consumption = 0
        end
        if inst.kei_power_is_charger then
            inst.kei_electrobank_power = config.power_consumption
                or Power.ELECTROBANK_CHARGER_POWER
            inst.kei_electrobank_charge_progress = 0
            inst.kei_electrobank_powered = false
            inst._kei_charger_progress = net_float(
                inst.GUID,
                prefab .. "._charger_progress",
                "keichargerprogressdirty"
            )
            inst._kei_charger_progress:set(0)
            -- All authored meter layers are present in every charger
            -- animation. Explicitly hide them before the first frame is
            -- rendered so a newly spawned, empty charger cannot look full.
            SetChargerMeter(inst, 0)
        end
        if cell_station then
            inst._kei_charger_contents = net_tinybyte(
                inst.GUID,
                prefab .. "._contents",
                "keichargercontentsdirty"
            )
            inst._kei_charger_contents:set(0)
        end
        inst._kei_powered = net_bool(inst.GUID, prefab .. "._powered", "keipowerstatedirty")
        local device_style = DeviceSkin.DEVICES[prefab]
        if device_style then DeviceSkin.Attach(inst, device_style) end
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
        if station then
            inst:AddTag("kei_research_station")
        end
        if config.solar then SolarVisual.Attach(inst) end
        if config.tidal then Tide.Attach(inst) end
        if config.wind then Wind.Attach(inst) end
        if config.sky_field then SkyField.Attach(inst) end
        if config.pulse then Pulse.Attach(inst) end
        if config.star then Star.Attach(inst, config.star, prefab) end
        if config.thermal_frames then Thermal.Attach(inst, config.thermal_frames) end
        if cell_station then Cell.Attach(inst) end
        if (station or config.core_item or config.wind or config.pulse or config.sky_field or config.storage_frames or config.thermal_frames
            or cell_station or config.data_miner or config.disc_press or config.synth or config.star) and not TheNet:IsDedicated() then
            if config.core_item or config.data_miner then inst.RefreshReactorLighting = UpdateStationLighting end
            inst.OnEntityWake = StartStationLighting
            inst.OnEntitySleep = StopStationLighting
            if not inst:IsAsleep() then
                StartStationLighting(inst)
            end
        end
        if config.signal_type ~= nil then
            Automation.InitNetwork(inst, config.signal_type)
            if config.signal_type ~= "battery" then inst:AddTag("kei_signal_device") end
        end
        if config.storage_frames then Storage.Attach(inst, config.storage_frames, build) end
        inst.entity:SetPristine()

        if not TheWorld.ismastersim then
            inst:ListenForEvent("keipowerstatedirty", OnPowerStateDirty)
            inst:DoTaskInTime(0, function()
                if inst:IsValid() and inst._kei_powered ~= nil and inst._kei_powered:value() then
                    SetDeviceAnimation(inst, true)
                end
            end)
            if inst.kei_power_is_charger then
                inst:ListenForEvent("keichargerprogressdirty", RefreshChargerMeter)
                -- Initial progress can already be set when the client joins.
                RefreshChargerMeter(inst)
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
        if device_style then
            inst.onPreBuilt = DeviceSkin.OnPreBuilt
        end
        if config.data_miner then
            DataMiner.SetUp(inst)
        end
        if config.star then Star.SetUp(inst) end
        if config.disc_press then DiscPress.SetUp(inst) end
        if config.synth then Synth.SetUp(inst) end
        if station then
            inst:AddComponent("kei_researchstation")
            inst.components.kei_researchstation.definition = station
        end
        if station or config.core_item then
            inst:ListenForEvent("onbuilt", OnDeviceBuilt)
        elseif config.lamp then
            inst:ListenForEvent("onbuilt", function(entity) DeployLamp(entity) end)
        end
        if config.signal_type ~= nil then Automation.Publish(inst) end
        if config.signal_type == "temperature" then
            inst:AddComponent("temperature")
            inst.components.temperature:SetTemperature(TheWorld.state.temperature)
        end
        inst.components.inspectable.descriptionfn = function(entity)
            local text = entity.kei_signal_type ~= nil and Automation.Description(entity) or ""
            if not entity:HasTag("kei_signal_device") then
                text = text .. (text ~= "" and "\n" or "") .. Automation.DescribeInput(entity)
                    .. "\n" .. Power.DescribeCircuit(entity)
            end
            if config.tidal then text = text .. "\n" .. Tide.Describe(entity) end
            if config.wind then text = text .. "\n" .. Wind.Describe(entity) end
            if config.sky_field then text = text .. "\n" .. SkyField.Describe(entity) end
            if config.pulse then text = text .. "\n" .. Pulse.Describe(entity) end
            if config.star then text = text .. "\n" .. Star.Describe(entity) end
            if config.disc_press then text = text .. "\n" .. DiscPress.Describe(entity) end
            if config.synth then text = text .. "\n" .. Synth.Describe(entity) end
            if config.storage_frames then
                text = text .. string.format("\n本机储电 %.0f / %.0f J", entity.kei_power_battery_level, entity.kei_power_battery_capacity)
            end
            local lab = entity.components.kei_researchstation
            if entity.kei_disk_progress ~= nil then text = text .. "\n" .. DataMiner.Describe(entity) end
            if lab ~= nil then
                text = text .. string.format("\n在线研究 %d 人 | 最后完成还需 %d 秒",
                    lab.count or 0, math.ceil(lab.remaining or 0))
            end
            if entity.kei_power_slot_fuel ~= nil then
                local _, count = entity.components.container:Has(entity.kei_power_slot_fuel, 1)
                text = text .. string.format("\n待用石油 %d 份，机内余油可运行 %d 秒",
                    count, math.ceil(entity.components.fueled.currentfuel))
            elseif entity.kei_power_core_item ~= nil then
                text = text .. (entity:GetGenerationAvailability() > 0
                    and "\n已装入启迪碎片，可持续供电" or "\n装入启迪碎片后可供电")
            elseif entity.components.fueled ~= nil then
                text = text .. string.format("\n剩余工作时间：%d / %d 秒",
                    math.ceil(entity.components.fueled.currentfuel), entity.components.fueled.maxfuel)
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
            inst.kei_fan_elapsed = 0
            inst.OnPowerTick = FanIce.OnPowerTick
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
            Thermal.BindContainer(inst)

            inst.OnEntitySleep = function(entity)
                if not TheNet:IsDedicated() then StopStationLighting(entity) end
                if entity.SoundEmitter ~= nil then
                    entity.SoundEmitter:KillSound("fan_loop")
                end
            end
            inst.OnEntityWake = function(entity)
                if not TheNet:IsDedicated() then StartStationLighting(entity) end
                if entity.kei_fan_working and entity.SoundEmitter ~= nil and not entity.SoundEmitter:PlayingSound("fan_loop") then
                    entity.SoundEmitter:PlaySound("dontstarve/common/fan_twirl_LP", "fan_loop")
                end
            end
        end
        if inst.kei_power_is_charger then
            inst:AddComponent("container")
            Charger.SetUpChargerContainer(inst)
        end
        if config.slot_fuel ~= nil or config.core_item ~= nil then
            inst.kei_power_slot_fuel = config.slot_fuel
            inst.UpdateFuelMeter = config.update_fuel_meter
            inst:AddComponent("container")
            inst.components.container:WidgetSetup(prefab)
        end
        if (config.fuel_capacity or 0) > 0 then
            inst:AddComponent("fueled")
            inst.components.fueled.fueltype = config.fuel_type or FUELTYPE.BURNABLE
            inst.components.fueled.accepting = config.slot_fuel == nil and config.cell_seconds == nil
            inst.components.fueled.maxfuel = config.fuel_capacity
            inst.components.fueled:InitializeFuelLevel(config.initial_fuel
                or config.fuel_capacity)
            inst.components.fueled:SetDepletedFn(function(entity)
                Power.RefreshAll(0)
            end)
        end
        if config.cell_seconds then
            inst:AddComponent("container")
            BatterySlots.SetUp(inst, prefab, OnDischargerContentsChanged)
            inst.RefillDischarger = RefillDischarger
            inst.UpdateFuelMeter = Cell.UpdateContents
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
                Power.RefreshAll(0)
            end
        end
        if config.core_item ~= nil then
            inst.OnPreLoad = function(entity) entity._kei_loading_core = true end
            inst.GetGenerationAvailability = function(entity)
                local core = entity.components.container:GetItemInSlot(1)
                return core ~= nil and core.prefab == entity.kei_power_core_item and 1 or 0
            end
            local function OnCoreChanged() Power.RefreshAll(0) end
            inst:ListenForEvent("itemget", OnCoreChanged)
            inst:ListenForEvent("itemlose", OnCoreChanged)
        elseif config.solar then
            inst.GetGenerationAvailability = function()
                if TheWorld:HasTag("cave") then return 0 end
                if TheWorld.state.isday then return 1 end
                return TheWorld.state.isdusk and 0.5 or 0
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
            if entity.UpdateFuelMeter ~= nil then entity:UpdateFuelMeter() end
        end
        inst.OnSave = DeviceOnSave
        inst.OnLoad = DeviceOnLoad
        inst.OnLoadPostPass = RestoreConnections
        if config.fuel_capacity ~= nil then
            inst.OnPreLoad = function(entity, data)
                if config.cell_seconds then entity.kei_electrobank_loading = true end
                if data ~= nil and data.fueled ~= nil and data.fueled.fuel ~= nil then
                    -- Fueled otherwise raises its capacity when loading a larger legacy reserve.
                    data.fueled.fuel = math.min(data.fueled.fuel, config.fuel_capacity)
                elseif data ~= nil and data.powered ~= nil and data.fueled == nil then
                    -- Fueled omits its save record when the tank is full.
                    entity.components.fueled:InitializeFuelLevel(config.fuel_capacity)
                end
            end
        end
        if inst.kei_power_is_charger then
            inst.OnSave = function(entity, data)
                local refs = DeviceOnSave(entity, data)
                data.charger_progress = entity.kei_electrobank_charge_progress or 0
                return refs
            end
            inst.OnPreLoad = Charger.OnChargerPreLoad
            inst.OnLoad = function(entity, data)
                DeviceOnLoad(entity, data)
                entity.kei_electrobank_loading = nil
                -- Old two-slot saves show a full meter while waiting for their single output to be taken.
                local progress = data and data.charger_progress or 0
                Charger.RefreshChargerContents(entity, progress < 1 and progress or 0)
            end
        end
        if inst.kei_power_is_fan_ice then
            inst.OnSave = function(entity, data)
                local refs = DeviceOnSave(entity, data)
                data.fan_ice_time_left = entity.kei_fan_ice_time_left or 0
                data.fan_elapsed = entity.kei_fan_elapsed
                return refs
            end
            inst.OnLoad = function(entity, data)
                DeviceOnLoad(entity, data)
                if data ~= nil and data.fan_ice_time_left ~= nil then
                    entity.kei_fan_ice_time_left = data.fan_ice_time_left
                end
                entity.kei_fan_elapsed = data and data.fan_elapsed or 0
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
        if config.is_oil_well then
            OilWell.SetUp(inst, DeviceOnSave, DeviceOnLoad, OnDeviceHammered)
        end
        return inst
    end

    return Prefab(prefab, fn, assets, config.prefabs)
end

-- Old worlds can contain saved vents under working turbines. Consume those
-- records without loading artwork, removing equipment or editing any links.
local function RetiredTidalVent()
    local inst = CreateEntity()
    inst.entity:AddTransform()
    inst.persists = false
    inst:DoTaskInTime(0, inst.Remove)
    return inst
end

local prefabs = {
    Prefab("kei_tidal_vent", RetiredTidalVent),
    MakePowerDevice("kei_battery_synth", "kei_battery_synth", "kei_battery_synth", { "kei_power_consumer" }, {
        synth = true, visual_scale = 1, shadow_size = { 2.72, 1.28 },
        idle_animation = "off", work_animation = "working_loop", prefabs = Synth.ITEMS,
    }),
    MakePowerDevice("kei_disc_press", "kei_disc_press", "kei_disc_press", { "kei_power_consumer" }, {
        disc_press = true, visual_scale = 1, shadow_size = { 3.05, 1.28 },
        idle_animation = "off", work_animation = "working_loop", prefabs = DiscPress.ITEMS,
    }),
    DeviceSkin.MakePrefab(DeviceSkin.MINER.DEVICE, DeviceSkin.MINER.BUILD),
    MakePowerDevice("kei_data_miner", "kei_data_miner", "kei_data_miner",
        { "kei_power_consumer" }, { data_miner = true, visual_scale = 1.5,
            idle_animation = "off", work_animation = "working_loop",
            work_pre_animation = "working_pre", work_post_animation = "working_pst" }),
    DeviceSkin.MakePrefab(DeviceSkin.WELL.DEVICE, DeviceSkin.WELL.BUILD),
    MakePowerDevice("kei_oil_well", "kei_geyser_oil_cap", "kei_geyser_oil_cap",
        { "kei_power_consumer" }, {
            is_oil_well = true, power_consumption = 240, visual_scale = 1,
            idle_animation = "off", work_animation = "working_loop",
            shadow_size = { 3.1, 1.42 },
        }),
    MakePowerDevice("kei_generator_wood", "kei_generator_wood", "kei_generator_wood",
        { "kei_power_source" }, {
            power_generation = 400, idle_animation = "on", work_animation = "working_loop",
            shadow_size = { 1.2, 0.65 },
            fuel_capacity = 480, initial_fuel = 0, fuel_rate = 1,
            fuels = { log = 30, charcoal = 30, boards = 120 },
        }),
    DeviceSkin.MakePrefab(DeviceSkin.WOOD.DEVICE, DeviceSkin.WOOD.BUILD),
    MakePowerDevice("kei_solar_panel", "kei_solar_panel", "kei_solar_panel",
        { "kei_power_source" }, {
            power_generation = 600, solar = true, visual_scale = SolarVisual.SCALE, shadow_size = { 3.12, 1.12 },
            idle_animation = "on", work_animation = "working_loop",
            work_pre_animation = "working_pre", work_post_animation = "working_pst",
        }),
    DeviceSkin.MakePrefab(DeviceSkin.SOLAR.DEVICE, DeviceSkin.SOLAR.BUILD),
    Star.OrbPrefab(),
    Star.FxPrefab("kei_star_cast_fx", "orb_cast", 1.4),
    Star.FxPrefab("kei_star_scan_fx", "scan", 32 * FRAMES),
    MakePowerDevice("kei_star_gate", "kei_star_gate", "kei_star_gate", { "kei_power_consumer" }, {
        star = "gate", power_consumption = Star.GATE_WATTS, visual_scale = 1,
        idle_animation = "off", work_animation = "working_loop",
        prefabs = { "globalmapicon", "kei_recorder_grid_fx", "kei_star_scan_fx" },
    }),
    MakePowerDevice("kei_star_forge", "kei_star_forge", "kei_star_forge", { "kei_power_consumer" }, {
        star = "forge", power_consumption = Star.FORGE_WATTS, visual_scale = 1,
        idle_animation = "off", work_animation = "working_loop", shadow_size = { 2.65, 1.18 },
        prefabs = { "kei_star_orb" },
    }),
    SkyField.DeflectPrefab(),
    MakePowerDevice("kei_sky_field", "kei_sky_field", "kei_sky_field",
        { "kei_power_consumer" }, {
            sky_field = true, power_consumption = SkyField.WATTS, visual_scale = 1,
            idle_animation = "off", work_animation = "working_loop", shadow_size = { 2.35, .9 },
            prefabs = { "kei_sky_deflect_fx" },
        }),
    Pulse.WavePrefab(),
    MakePowerDevice("kei_pulse_tower", "kei_pulse_tower", "kei_pulse_tower",
        { "kei_power_consumer" }, {
            pulse = true, power_consumption = Pulse.WATTS, visual_scale = 1,
            idle_animation = "off", work_animation = "working_loop", shadow_size = { 2.28, 0.86 },
            prefabs = { "kei_pulse_wave_fx" },
        }),
    MakePowerDevice("kei_wind_turbine", "kei_wind_turbine", "kei_wind_turbine",
        { "kei_power_source" }, {
            power_generation = Wind.MAX_WATTS, wind = true, visual_scale = 1,
            idle_animation = "idle", work_animation = "working_loop", shadow_size = { 1.62, 0.68 },
        }),
    DeviceSkin.MakePrefab(DeviceSkin.WIND.DEVICE, DeviceSkin.WIND.BUILD),
    MakePowerDevice("kei_turbine_reef", "kei_turbine_reef", "kei_turbine_reef",
        { "kei_power_source" }, {
            power_generation = Tide.MAX_WATTS, tidal = true, visual_scale = 1,
            idle_animation = "idle", work_animation = "exhale_loop",
            work_pre_animation = "exhale_pre", work_post_animation = "exhale_pst",
        }),
    DeviceSkin.MakePrefab(DeviceSkin.TIDE.DEVICE, DeviceSkin.TIDE.BUILD),
    MakePowerDevice("kei_generator_petrol", "kei_generator_petrol", "kei_generator_petrol",
        { "kei_power_source" }, {
            power_generation = 800, visual_scale = Power.PETROL_GENERATOR_VISUAL_SCALE,
            shadow_size = { 2.1, 1.1 },
            idle_animation = "on", work_animation = "working_loop",
            work_pre_animation = "working_pre", work_post_animation = "working_pst",
            slot_fuel = "kei_crude_oil", fuel_capacity = 120, initial_fuel = 0, fuel_rate = 1,
            update_fuel_meter = UpdatePetrolMeter,
        }),
    DeviceSkin.MakePrefab(DeviceSkin.PETROL.DEVICE, DeviceSkin.PETROL.BUILD),
    MakePowerDevice("kei_generator_nuclear", "kei_generator_nuclear", "kei_generator_nuclear",
        { "kei_power_source" }, {
            power_generation = 2000, visual_scale = 1, idle_animation = "off", work_animation = "working_loop",
            core_item = "alterguardianhatshard", shadow_size = { 3.4, 1.36 },
        }),
    DeviceSkin.MakePrefab(DeviceSkin.NUCLEAR.DEVICE, DeviceSkin.NUCLEAR.BUILD),
    MakePowerDevice("kei_electrobank_discharger_large", "kei_electrobank_discharger_large", "kei_electrobank_discharger_large",
        { "kei_power_source" }, {
            power_generation = 400, idle_animation = "off", work_animation = "working_loop",
            fuel_capacity = 120, initial_fuel = 0, fuel_rate = 1,
            cell_seconds = 60,
        }),
    DeviceSkin.MakePrefab(DeviceSkin.DISCHARGER.DEVICE, DeviceSkin.DISCHARGER.BUILD),
    MakePowerDevice("kei_smartbattery", "kei_smartbattery", "kei_smartbattery",
        {}, { battery_capacity = 24000, battery_initial = 0, signal_type = "battery",
            storage_frames = 44, visual_scale = 1, shadow_size = { 1.75, 0.65 },
            idle_animation = "on", work_animation = "working_loop" }),
    DeviceSkin.MakePrefab(DeviceSkin.SMART.DEVICE, DeviceSkin.SMART.BUILD),
    MakePowerDevice("kei_largebattery", "kei_largebattery", "kei_largebattery",
        {}, { battery_capacity = 120000, battery_initial = 0,
            storage_frames = 55, visual_scale = 1, shadow_size = { 2.02, 0.77 },
            idle_animation = "on", work_animation = "working_loop" }),
    DeviceSkin.MakePrefab(DeviceSkin.LARGE.DEVICE, DeviceSkin.LARGE.BUILD),
    MakePowerDevice("kei_logic_not", "kei_logic_not", "kei_logic_not",
        {}, { signal_type = "not" }),
    MakePowerDevice("kei_logic_filter", "kei_logic_filter", "kei_logic_filter",
        {}, { signal_type = "filter" }),
    MakePowerDevice("kei_logic_buffer", "kei_logic_buffer", "kei_logic_buffer",
        {}, { signal_type = "buffer" }),
    MakePowerDevice("kei_sensor_light", "kei_sensor_light", "kei_sensor_light",
        {}, { signal_type = "light" }),
    MakePowerDevice("kei_sensor_time", "kei_sensor_time", "kei_sensor_time",
        {}, { signal_type = "time" }),
    MakePowerDevice("kei_sensor_cycle", "kei_sensor_cycle", "kei_sensor_cycle",
        {}, { signal_type = "cycle" }),
    MakePowerDevice("kei_sensor_temperature", "kei_sensor_temperature", "kei_sensor_temperature",
        {}, { signal_type = "temperature" }),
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
            shadow_size = { 1.74, 0.85 },
            idle_animation = "on",
            work_pre_animation = "working_pre",
            work_animation = "working_loop",
            work_post_animation = "working_pst",
        }
    ),
    DeviceSkin.MakePrefab(DeviceSkin.LAB.DEVICE, DeviceSkin.LAB.BUILD),
    MakePowerDevice(
        "kei_research_center2",
        "kei_research_center2",
        "kei_research_center2",
        { "kei_power_consumer" },
        {
            power_consumption = 800,
            shadow_size = { 1.88, 0.9 },
            idle_animation = "on",
            work_pre_animation = "working_pre",
            work_animation = "working_loop",
            work_post_animation = "working_pst",
        }
    ),
    DeviceSkin.MakePrefab(DeviceSkin.LAB2.DEVICE, DeviceSkin.LAB2.BUILD),
    MakePowerDevice(
        "kei_research_space",
        "kei_research_space",
        "kei_research_space",
        { "kei_power_consumer" },
        {
            power_consumption = 1200,
            shadow_size = { 2.5, 1.2 },
            idle_animation = "on",
            work_pre_animation = "working_pre",
            work_animation = "kei_working_loop",
            work_post_animation = "working_pst",
        }
    ),
    DeviceSkin.MakePrefab(DeviceSkin.LAB3.DEVICE, DeviceSkin.LAB3.BUILD),
    MakePowerDevice(
        "kei_material_research_centre",
        "kei_material_research_centre",
        "kei_material_research_centre",
        { "kei_power_consumer" },
        {
            power_consumption = 1600,
            shadow_size = { 2.7, 1.25 },
            idle_animation = "on",
            work_pre_animation = "working_pre",
            work_animation = "working_loop",
            work_post_animation = "working_pst",
        }
    ),
    DeviceSkin.MakePrefab(DeviceSkin.LAB4.DEVICE, DeviceSkin.LAB4.BUILD),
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
    DeviceSkin.MakePrefab(DeviceSkin.CHARGER.DEVICE, DeviceSkin.CHARGER.BUILD),
    DeviceSkin.MakePrefab(DeviceSkin.FLOOR.DEVICE, DeviceSkin.FLOOR.BUILD),
    MakePowerDevice(
        "kei_floorlamp_bristle_blossom",
        "kei_floorlamp_bristle_blossom",
        "kei_floorlamp_bristle_blossom",
        { "kei_power_consumer", "lamp" },
        {
            power_consumption = 50,
            lamp = true,
            work_pre_animation = "warm_up",
            shadow_size = { 0.55, 0.35 },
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
        false,
        true,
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
            thermal_frames = 42,
            power_consumption = 200,
            shadow_size = { 0.95, 0.55 },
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
    DeviceSkin.MakePrefab(DeviceSkin.HEATER.DEVICE, DeviceSkin.HEATER.BUILD),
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
        nil,
        Thermal.Placer
    ),
    MakePowerDevice(
        "kei_fanice",
        "kei_fanice",
        "kei_fanice",
        { "kei_power_consumer", "wildfireprotected", "fridge" },
        {
            thermal_frames = 49,
            power_consumption = 200,
            is_fan_ice = true,
            shadow_size = { 1.45, 0.7 },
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
        nil,
        Thermal.Placer
    ),
    DeviceSkin.MakePrefab(DeviceSkin.FAN.DEVICE, DeviceSkin.FAN.BUILD),
    Prefab("kei_fanIce", function()
        return SpawnPrefab("kei_fanice")
    end),
    DeviceSkin.MakePrefab(DeviceSkin.SUN.DEVICE, DeviceSkin.SUN.BUILD),
    MakePowerDevice(
        "kei_sun_lamp",
        "kei_sun_lamp",
        "kei_sun_lamp",
        { "kei_power_consumer", "lamp" },
        {
            power_consumption = 200,
            daylight = true,
            lamp = true,
            shadow_size = { 1.1, 0.54 },
            work_pre_animation = "warm_up",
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
        false,
        nil,
        2,
        nil,
        "eight",
        function(inst) inst.components.placer.snap_to_tile = true end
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
