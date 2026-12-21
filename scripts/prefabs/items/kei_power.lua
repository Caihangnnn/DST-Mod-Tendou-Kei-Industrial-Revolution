require("prefabutil")

local Power = require("kei/power/system")
local DeviceSkin = require("kei/skins/floorlamp")
local SolarVisual = require("kei/power/solar_visual")
local Tide = require("kei/power/tidal")
local OilWell = require("kei/power/oil_well")
local Wind = require("kei/power/wind")
local Pulse = require("kei/power/pulse_tower")
local SkyField = require("kei/power/sky_field")
local Star = require("kei/power/star_devices")
local Thermal = require("kei/power/thermal_visual")
local ResearchDefs = require("kei/research/defs")

local IR_ATLAS = "images/inventoryimages/kei_items_ir.xml"
local prefabs = {}

-- InventoryItem:ChangeImageName receives the atlas element basename and adds
-- ".tex" itself when it is networked.  Passing "foo.tex" would therefore
-- look up "foo.tex.tex" and leave the inventory icon blank.
local function InventoryImageName(image)
    return image ~= nil and image:gsub("%.tex$", "") or nil
end

local function ConsumeOne(inst)
    if inst ~= nil and inst.components.stackable ~= nil then
        local one = inst.components.stackable:Get()
        if one ~= nil then
            one:Remove()
        end
    elseif inst ~= nil then
        inst:Remove()
    end
end

local function GiveOrDropEmptyElectrobank(eater)
    local empty = SpawnPrefab("kei_emptyelectrobank")
    if empty == nil then
        return
    end

    local inventory = eater ~= nil and eater.components ~= nil
        and eater.components.inventory or nil
    if inventory ~= nil and inventory:GiveItem(empty) then
        return
    end

    -- The source battery is consumed after OnEaten returns.  If the new empty
    -- battery cannot fit in the inventory, leave it at the eater's feet.
    if eater ~= nil and eater.Transform ~= nil then
        local x, y, z = eater.Transform:GetWorldPosition()
        if empty.Physics ~= nil then
            empty.Physics:Teleport(x, y, z)
        else
            empty.Transform:SetPosition(x, y, z)
        end
    end
    if empty.components ~= nil and empty.components.inventoryitem ~= nil then
        empty.components.inventoryitem:OnDropped(true, 0.5)
    end
end

local function ElectrobankOnEaten(inst, eater)
    if eater == nil or eater.components == nil then
        return
    end

    if eater.components.hunger ~= nil then
        -- This is intentionally an absolute restore rather than a +100 value:
        -- the battery always leaves the user's power at 100% of its maximum.
        eater.components.hunger:SetPercent(1)
    end

    if eater.components.talker ~= nil
        and STRINGS.CHARACTERS.KEI ~= nil
        and STRINGS.CHARACTERS.KEI.ANNOUNCE_KEI_CHARGED ~= nil
    then
        eater.components.talker:Say(STRINGS.CHARACTERS.KEI.ANNOUNCE_KEI_CHARGED)
    end

    GiveOrDropEmptyElectrobank(eater)
end

local function MakeElectrobankItem(prefab, animation, image, on_eaten)
    local assets = {
        Asset("ANIM", "anim/kei_electrobank.zip"),
        Asset("ATLAS", IR_ATLAS),
        Asset("IMAGE", "images/inventoryimages/kei_items_ir.tex"),
    }

    local function fn()
        local inst = CreateEntity()
        inst.entity:AddTransform()
        inst.entity:AddAnimState()
        inst.entity:AddNetwork()

        MakeInventoryPhysics(inst)
        inst.AnimState:SetBank("kei_electrobank")
        inst.AnimState:SetBuild("kei_electrobank")
        -- The item uses the authored ground animation, not the building
        -- animation or a deploy placer.
        inst.AnimState:PlayAnimation(animation, true)
        inst.AnimState:SetScale(1.5, 1.5)
        inst:AddTag("kei_mobile_battery")

        MakeInventoryFloatable(inst, "small", nil, 0.8)
        inst.entity:SetPristine()

        if not TheWorld.ismastersim then
            return inst
        end

        inst:AddComponent("inspectable")
        inst:AddComponent("inventoryitem")
        inst.components.inventoryitem.atlasname = IR_ATLAS
        inst.components.inventoryitem:ChangeImageName(image)

        inst:AddComponent("stackable")
        inst.components.stackable.maxsize = TUNING.STACK_SIZE_SMALLITEM

        if on_eaten ~= nil then
            inst:AddComponent("edible")
            inst.components.edible.foodtype = FOODTYPE.KEI_DEVICE
            inst.components.edible.healthvalue = 0
            inst.components.edible.hungervalue = 0
            inst.components.edible.sanityvalue = 0
            inst.components.edible:SetOnEatenFn(on_eaten)
            inst:AddTag("quickeat")
        end

        MakeHauntableLaunch(inst)
        return inst
    end

    return Prefab(prefab, fn, assets)
end

local function GroundPlacerPostInit(inst)
    Power.SetGroundDeviceVisual(inst)
    inst.components.placer.snap_to_tile = not inst.components.placer.snap_to_meters
end

local function MakeDeviceItem(prefab, deployed_prefab, bank, build, image, item_animation, placer_animation, visual_scale, placement, atlas)
    atlas = atlas or IR_ATLAS
    local device_style = DeviceSkin.KITS[prefab]
    if device_style then
        -- Restore each kit's own atlas and ground animation when the skin is cleared.
        device_style.DEFAULT_ATLAS, device_style.ITEM_ANIM = atlas, item_animation or "ui"
    end
    local wall_grid = placement ~= nil and placement.wall_grid == true
    local ground_scale = Power.GROUND_DEVICE_SCALES[deployed_prefab]
    local sensor = Power.SENSOR_BASES[deployed_prefab]
    local station = ResearchDefs.STATIONS[deployed_prefab]
    local facing = (ground_scale or sensor) and "four" or "eight"
    if placement and placement.fixed_facing then facing = nil end
    if station then
        visual_scale = station.visual_scale
        facing = nil
    end
    local find_site = placement and placement.find
    local snap_point = find_site or (wall_grid and Power.SnapWallPoint or Power.GetDeviceTileCenter)
    local assets = {
        Asset("ANIM", "anim/" .. build .. ".zip"),
        Asset("ATLAS", atlas),
        Asset("IMAGE", (atlas:gsub("%.xml$", ".tex"))),
    }
    local function fn()
        local inst = CreateEntity()
        inst.entity:AddTransform()
        inst.entity:AddAnimState()
        inst.entity:AddNetwork()
        MakeInventoryPhysics(inst)
        inst.AnimState:SetBank(bank)
        inst.AnimState:SetBuild(build)
        -- Ground item appearance.  The placement preview keeps its own
        -- animation below; this is the dropped/in-world item entity.
        inst.AnimState:PlayAnimation(item_animation or "ui", true)
        inst:AddTag("kei_power_device_item")
        if device_style then DeviceSkin.Attach(inst, device_style) end
        inst.extra_deploy_distance = placement and placement.extra_deploy_distance
        if ground_scale then
            Power.SetGroundDeviceVisual(inst)
            inst.AnimState:SetScale(ground_scale, ground_scale)
        elseif sensor then
            inst.Transform:SetFourFaced()
            inst.AnimState:SetScale(sensor.scale, sensor.scale)
        end
        if find_site ~= nil then
            inst._custom_candeploy_fn = function(_, pt) return find_site(pt) ~= nil end
        elseif not wall_grid then
            inst._custom_candeploy_fn = Power.CanDeployDevice
        end
        inst.entity:SetPristine()
        if not TheWorld.ismastersim then
            return inst
        end
        inst:AddComponent("inspectable")
        inst:AddComponent("inventoryitem")
        inst.components.inventoryitem.atlasname = atlas
        inst.components.inventoryitem:ChangeImageName(InventoryImageName(image))
        if device_style then
            inst.onPreBuilt = DeviceSkin.OnPreBuilt
            inst.OnSave = DeviceSkin.Save
            inst.OnLoad = DeviceSkin.Load
        end
        inst:AddComponent("deployable")
        inst.components.deployable.ondeploy = function(item, pt, deployer)
            local center, site = snap_point(pt)
            if center == nil or (not wall_grid and Power.IsDeviceTileOccupied(center))
                or (ground_scale and Power.FindNodeAtPoint(center.x, center.z, 0.7) ~= nil) then
                return
            end
            local structure = SpawnPrefab(deployed_prefab)
            if structure ~= nil then
                if device_style and DeviceSkin.IsEnabled(item) then
                    DeviceSkin.Set(structure, true)
                end
                local x, _, z = center:Get()
                if wall_grid then
                    Power.PositionAtWallPoint(structure, center)
                else
                    structure.Transform:SetPosition(x, 0, z)
                end
                if site ~= nil then placement.bind(structure, site) end
                if structure.physicsradiusoverride ~= nil then
                    PreventCharacterCollisionsWithPlacedObjects(structure)
                end
                structure:PushEvent("onbuilt", { builder = deployer, pos = Vector3(x, 0, z), deployable = item })
                ConsumeOne(item)
            end
        end
        inst.components.deployable._custom_candeploy_fn = inst._custom_candeploy_fn
        inst.components.deployable:SetDeployMode(wall_grid and DEPLOYMODE.WALL or DEPLOYMODE.CUSTOM)
        inst.components.deployable:SetDeploySpacing(DEPLOYSPACING.LESS)
        return inst
    end
    local postinit = ground_scale and GroundPlacerPostInit or (placement and placement.placer_postinit)
    table.insert(prefabs, MakePlacer(deployed_prefab .. "_placer", bank or build, build, placer_animation or "ui_place",
        ground_scale ~= nil, not wall_grid, wall_grid, ground_scale or (sensor and sensor.scale) or visual_scale or 2, nil,
        facing, postinit))
    return Prefab(prefab, fn, assets),
        MakePlacer(prefab .. "_placer", bank or build, build, placer_animation or "ui_place",
            ground_scale ~= nil, not wall_grid, wall_grid, ground_scale or (sensor and sensor.scale) or visual_scale or 2, nil,
            facing, postinit)
end

local function MakeWireItem(prefab, build, image, wire_kind, node_prefab)
    local assets = {
        Asset("ANIM", "anim/" .. build .. ".zip"),
        Asset("ATLAS", IR_ATLAS),
        Asset("IMAGE", "images/inventoryimages/kei_items_ir.tex"),
    }
    local function fn()
        local inst = CreateEntity()
        inst.entity:AddTransform()
        inst.entity:AddAnimState()
        inst.entity:AddNetwork()
        MakeInventoryPhysics(inst)
        inst.AnimState:SetBank(build)
        inst.AnimState:SetBuild(build)
        -- Ground item appearance.  Wire connection geometry belongs to the
        -- deployed node/segment prefabs, not to this inventory item.
        inst.AnimState:PlayAnimation("ui", true)
        inst:AddTag("kei_power_wire_item")
        inst.kei_power_grade = build
        inst.kei_power_wire_kind = wire_kind or "power"
        inst.kei_power_node_prefab = node_prefab
        inst.entity:SetPristine()
        if not TheWorld.ismastersim then
            return inst
        end
        inst:AddComponent("inspectable")
        inst:AddComponent("inventoryitem")
        inst.components.inventoryitem.atlasname = IR_ATLAS
        inst.components.inventoryitem:ChangeImageName(InventoryImageName(image))
        inst:AddComponent("stackable")
        inst.components.stackable.maxsize = TUNING.STACK_SIZE_MEDITEM
        inst:AddComponent("deployable")
        inst.components.deployable.ondeploy = function(item, pt)
            Power.PlaceNode(item, pt, build, wire_kind)
        end
        -- Match the game's wall placement. Power.PlaceNode also repeats the
        -- snap on the server because the custom RMB action receives raw input.
        inst.components.deployable:SetDeployMode(DEPLOYMODE.WALL)
        inst.components.deployable:SetDeploySpacing(DEPLOYSPACING.LESS)
        return inst
    end
    return Prefab(prefab, fn, assets),
        MakePlacer(prefab .. "_placer", build, build, "None_place", false, false, true, nil, nil, "eight")
end

-- MakePlacer's snap flag uses a one-unit grid. These kits deploy at the turf
-- centre, so the default and skinned previews must use the tile grid too.
local function DeviceTilePlacerPostInit(inst)
    inst.components.placer.snaptogrid = false
    inst.components.placer.snap_to_tile = true
end

local TILE_PLACEMENT = { placer_postinit = DeviceTilePlacerPostInit }

local wheel, wheel_placer = MakeDeviceItem("kei_rabbit_wheel_item", "kei_rabbit_wheel", "kei_rabbit_wheel",
    "kei_rabbit_wheel", "kei_rabbit_wheel.tex", "ui", "idle", 1, TILE_PLACEMENT, "images/inventoryimages/kei_rabbit_wheel.xml")
table.insert(prefabs, wheel)
table.insert(prefabs, wheel_placer)
local wheel_style = DeviceSkin.WHEEL
table.insert(prefabs, DeviceSkin.MakePrefab(wheel_style.KIT, wheel_style.ICON))
table.insert(prefabs, MakePlacer(wheel_style.ICON .. "_placer", wheel_style.BUILD, wheel_style.BUILD,
    "idle", false, true, false, 1, nil, "eight", DeviceTilePlacerPostInit))

local nuclear, nuclear_placer = MakeDeviceItem("kei_generator_nuclear_item", "kei_generator_nuclear",
    "kei_generator_nuclear", "kei_generator_nuclear", "kei_generator_nuclear.tex", "off", "off", 1, TILE_PLACEMENT)
table.insert(prefabs, nuclear)
table.insert(prefabs, nuclear_placer)
local nuclear_style = DeviceSkin.NUCLEAR
table.insert(prefabs, DeviceSkin.MakePrefab(nuclear_style.KIT, nuclear_style.ICON))
table.insert(prefabs, MakePlacer(nuclear_style.ICON .. "_placer", nuclear_style.BUILD, nuclear_style.BUILD,
    "off", false, true, false, 1, nil, "eight", DeviceTilePlacerPostInit))

-- Keep both the preview and the server position on the same grid as wire nodes.
for _, device in ipairs({ "kei_logic_not", "kei_logic_filter", "kei_logic_buffer" }) do
    local item, placer = MakeDeviceItem(device .. "_item", device, device, device, device .. ".tex",
        "idle", "idle", nil, { wall_grid = true }, "images/inventoryimages/" .. device .. ".xml")
    table.insert(prefabs, item)
    table.insert(prefabs, placer)
end
for _, device in ipairs({ "kei_sensor_light", "kei_sensor_time", "kei_sensor_temperature", "kei_sensor_cycle" }) do
    local atlas = device == "kei_sensor_cycle" and "images/inventoryimages/kei_sensor_cycle.xml" or "images/inventoryimages/kei_sensors.xml"
    local item, placer = MakeDeviceItem(device .. "_item", device, device, device, device .. ".tex",
        "off", "off", nil, { wall_grid = true }, atlas)
    table.insert(prefabs, item)
    table.insert(prefabs, placer)
end

local turbine, turbine_placer = MakeDeviceItem("kei_turbine_reef_item", "kei_turbine_reef",
    "kei_turbine_reef", "kei_turbine_reef", "kei_turbine_reef.tex", "ui", "place", 1,
    { find = Tide.FindSite, placer_postinit = Tide.AttachPlacer, fixed_facing = true,
      extra_deploy_distance = TILE_SCALE }, "images/inventoryimages/kei_turbine_reef.xml")
table.insert(prefabs, turbine)
table.insert(prefabs, turbine_placer)
local tide_style = DeviceSkin.TIDE
table.insert(prefabs, DeviceSkin.MakePrefab(tide_style.KIT, tide_style.ICON))
table.insert(prefabs, MakePlacer(tide_style.ICON .. "_placer", tide_style.BUILD, tide_style.BUILD,
    "place", false, true, false, 1, nil, nil, Tide.AttachLotusPlacer))

-- Preserve each solar design's camera scaling while using the same tile.
local function SolarTilePlacer(setup)
    return function(inst)
        DeviceTilePlacerPostInit(inst)
        setup(inst)
    end
end

-- AttachPlacer supplies the full AnimState scale. Keep the placer Transform at 1.
local solar, solar_placer = MakeDeviceItem("kei_solar_panel_item", "kei_solar_panel",
    "kei_solar_panel", "kei_solar_panel", "kei_solar_panel.tex", "ui", "on", 1,
    { placer_postinit = SolarTilePlacer(SolarVisual.AttachPlacer) }, "images/inventoryimages/kei_solar_panel.xml")
table.insert(prefabs, solar)
table.insert(prefabs, solar_placer)
local solar_style = DeviceSkin.SOLAR
table.insert(prefabs, DeviceSkin.MakePrefab(solar_style.KIT, solar_style.ICON))
table.insert(prefabs, MakePlacer(solar_style.ICON .. "_placer", solar_style.BUILD, solar_style.BUILD,
    "on", false, true, false, 1, nil, nil, SolarTilePlacer(SolarVisual.ApplyFlowerPose)))

for _, bank in ipairs({ "kei_smartbattery", "kei_largebattery" }) do
    local item, placer = MakeDeviceItem(bank .. "_item", bank, bank, bank, bank .. ".tex", "ui", "place", 1,
        { fixed_facing = true, placer_postinit = DeviceTilePlacerPostInit }, "images/inventoryimages/" .. bank .. ".xml")
    table.insert(prefabs, item)
    table.insert(prefabs, placer)
    local style = DeviceSkin.DEVICES[bank]
    table.insert(prefabs, DeviceSkin.MakePrefab(style.KIT, style.ICON))
    table.insert(prefabs, MakePlacer(style.ICON .. "_placer", style.BUILD, style.BUILD,
        "place", false, true, false, 1, nil, nil, DeviceTilePlacerPostInit))
end

for _, bank in ipairs({ "kei_star_gate", "kei_star_forge" }) do
    local postinit = bank == "kei_star_gate" and Star.AttachGatePlacer or DeviceTilePlacerPostInit
    local kit, placer = MakeDeviceItem(bank .. "_item", bank, bank, bank, bank .. ".tex", "ui", "place", 1,
        { fixed_facing = true, placer_postinit = postinit }, "images/inventoryimages/" .. bank .. ".xml")
    table.insert(prefabs, kit)
    table.insert(prefabs, placer)
end

local sky, sky_placer = MakeDeviceItem("kei_sky_field_item", "kei_sky_field",
    "kei_sky_field", "kei_sky_field", "kei_sky_field.tex", "ui", "place", 1, {
        fixed_facing = true,
        placer_postinit = function(inst)
            DeviceTilePlacerPostInit(inst)
            Pulse.ShowRange(inst, SkyField.RADIUS)
        end,
    }, "images/inventoryimages/kei_sky_field.xml")
table.insert(prefabs, sky)
table.insert(prefabs, sky_placer)

local pulse, pulse_placer = MakeDeviceItem("kei_pulse_tower_item", "kei_pulse_tower",
    "kei_pulse_tower", "kei_pulse_tower", "kei_pulse_tower.tex", "ui", "place", 1, {
        fixed_facing = true,
        placer_postinit = function(inst)
            DeviceTilePlacerPostInit(inst)
            Pulse.ShowRange(inst)
        end,
    }, "images/inventoryimages/kei_pulse_tower.xml")
table.insert(prefabs, pulse)
table.insert(prefabs, pulse_placer)

local wind, wind_placer = MakeDeviceItem("kei_wind_turbine_item", "kei_wind_turbine",
    "kei_wind_turbine", "kei_wind_turbine", "kei_wind_turbine.tex", "ui", "place", 1,
    { placer_postinit = Wind.AttachPlacer, fixed_facing = true }, "images/inventoryimages/kei_wind_turbine.xml")
table.insert(prefabs, wind)
table.insert(prefabs, wind_placer)
local wind_style = DeviceSkin.WIND
table.insert(prefabs, DeviceSkin.MakePrefab(wind_style.KIT, wind_style.ICON))
table.insert(prefabs, MakePlacer(wind_style.ICON .. "_placer", wind_style.BUILD, wind_style.BUILD,
    "place", false, true, false, 1, nil, nil, Wind.AttachPlacer))

local miner, miner_placer = MakeDeviceItem("kei_data_miner_item", "kei_data_miner", "kei_data_miner",
    "kei_data_miner", "kei_data_miner.tex", "ui", "place", 1.5,
    { placer_postinit = DeviceTilePlacerPostInit }, "images/inventoryimages/kei_data_miner.xml")
table.insert(prefabs, miner)
table.insert(prefabs, miner_placer)
local miner_style = DeviceSkin.MINER
table.insert(prefabs, DeviceSkin.MakePrefab(miner_style.KIT, miner_style.ICON))
table.insert(prefabs, MakePlacer(miner_style.ICON .. "_placer", miner_style.BUILD, miner_style.BUILD,
    "place", false, true, false, 1.5, nil, "eight", DeviceTilePlacerPostInit))

local press, press_placer = MakeDeviceItem("kei_disc_press_item", "kei_disc_press", "kei_disc_press",
    "kei_disc_press", "kei_disc_press.tex", "ui", "preview", 1,
    { fixed_facing = true, placer_postinit = DeviceTilePlacerPostInit }, "images/inventoryimages/kei_disc_press.xml")
table.insert(prefabs, press)
table.insert(prefabs, press_placer)

local synth, synth_placer = MakeDeviceItem("kei_battery_synth_item", "kei_battery_synth", "kei_battery_synth",
    "kei_battery_synth", "kei_battery_synth.tex", "ui", "preview", 1,
    { fixed_facing = true, placer_postinit = DeviceTilePlacerPostInit }, "images/inventoryimages/kei_battery_synth.xml")
table.insert(prefabs, synth)
table.insert(prefabs, synth_placer)

local wood, wood_placer = MakeDeviceItem("kei_generator_wood_item", "kei_generator_wood",
    "kei_generator_wood", "kei_generator_wood", "kei_generator_wood.tex", "on", "on", 2,
    { placer_postinit = DeviceTilePlacerPostInit })
table.insert(prefabs, wood)
table.insert(prefabs, wood_placer)
local wood_style = DeviceSkin.WOOD
table.insert(prefabs, DeviceSkin.MakePrefab(wood_style.KIT, wood_style.ICON))
table.insert(prefabs, MakePlacer(wood_style.ICON .. "_placer", wood_style.BUILD, wood_style.BUILD,
    "on", false, true, false, 2, nil, nil, DeviceTilePlacerPostInit))

local petrol, petrol_placer = MakeDeviceItem("kei_generator_petrol_item", "kei_generator_petrol",
    "kei_generator_petrol", "kei_generator_petrol", "kei_generator_petrol.tex", "ui", "on",
    Power.PETROL_GENERATOR_VISUAL_SCALE, TILE_PLACEMENT)
table.insert(prefabs, petrol)
table.insert(prefabs, petrol_placer)
local petrol_style = DeviceSkin.PETROL
table.insert(prefabs, DeviceSkin.MakePrefab(petrol_style.KIT, petrol_style.ICON))
table.insert(prefabs, MakePlacer(petrol_style.ICON .. "_placer", petrol_style.BUILD, petrol_style.BUILD,
    "on", false, true, false, Power.PETROL_GENERATOR_VISUAL_SCALE, nil, nil, DeviceTilePlacerPostInit))

local well, well_placer = MakeDeviceItem("kei_oil_well_item", "kei_oil_well", "kei_geyser_oil_cap",
    "kei_geyser_oil_cap", "kei_geyser_oil_cap.tex", "ui", "place", 1, {
        find = OilWell.FindSite, bind = OilWell.Bind, fixed_facing = true, placer_postinit = OilWell.AttachPlacer,
    })
table.insert(prefabs, well)
table.insert(prefabs, well_placer)
local well_style = DeviceSkin.WELL
table.insert(prefabs, DeviceSkin.MakePrefab(well_style.KIT, well_style.ICON))
table.insert(prefabs, MakePlacer(well_style.ICON .. "_placer", well_style.BUILD, well_style.BUILD,
    "place", false, true, false, 1, nil, nil, OilWell.AttachPlacer))
local generator, generator_placer = MakeDeviceItem("kei_dev_generator_item", "kei_dev_generator", "kei_dev_generator", "kei_dev_generator", "kei_dev_generator.tex")
table.insert(prefabs, generator)
table.insert(prefabs, generator_placer)
local battery, battery_placer = MakeDeviceItem("kei_batterysm_item", "kei_batterysm", "kei_batterySm", "kei_batterysm", "kei_batterysm.tex")
table.insert(prefabs, battery)
table.insert(prefabs, battery_placer)
for _, device in ipairs({
    { "kei_research_center", "kei_research_center" },
    { "kei_research_center2", "kei_research_center2" },
    { "kei_research_space", "kei_research_space" },
    { "kei_material_research_centre", "kei_material_research_centre" },
}) do
    local prefab = device[1]
    local build = device[2]
    local item, placer = MakeDeviceItem(
        prefab .. "_item",
        prefab,
        build,
        build,
        prefab .. ".tex",
        "on",
        "on",
        nil,
        TILE_PLACEMENT
    )
    table.insert(prefabs, item)
    table.insert(prefabs, placer)
    local style = DeviceSkin.DEVICES[prefab]
    if style then
        table.insert(prefabs, DeviceSkin.MakePrefab(style.KIT, style.ICON))
        table.insert(prefabs, MakePlacer(style.ICON .. "_placer", style.BUILD, style.BUILD,
            "on", false, true, false, ResearchDefs.STATIONS[prefab].visual_scale, nil, nil, DeviceTilePlacerPostInit))
    end
end
-- Mobile batteries are inventory items rather than placeable power devices.
-- A full one restores Kei's hunger/power to 100% and returns an empty one.
table.insert(prefabs, MakeElectrobankItem(
    "kei_electrobank",
    "kei_electrobank",
    "kei_electrobank",
    ElectrobankOnEaten
))
table.insert(prefabs, MakeElectrobankItem(
    "kei_emptyelectrobank",
    "kei_emptyelectrobank",
    "kei_emptyelectrobank"
))
for _, bank in ipairs({ "kei_electrobank_charger_small", "kei_electrobank_discharger_large" }) do
    local item, placer = MakeDeviceItem(bank .. "_item", bank, bank, bank, bank .. ".tex", "ui", "place", 2,
        { fixed_facing = true, placer_postinit = DeviceTilePlacerPostInit }, "images/inventoryimages/" .. bank .. ".xml")
    table.insert(prefabs, item)
    table.insert(prefabs, placer)
    local style = DeviceSkin.DEVICES[bank]
    table.insert(prefabs, DeviceSkin.MakePrefab(style.KIT, style.ICON))
    table.insert(prefabs, MakePlacer(style.ICON .. "_placer", style.BUILD, style.BUILD,
        "place", false, true, false, 2, nil, nil, DeviceTilePlacerPostInit))
end
local floorlamp, floorlamp_placer = MakeDeviceItem(
    "kei_floorlamp_bristle_blossom_item",
    "kei_floorlamp_bristle_blossom",
    "kei_floorlamp_bristle_blossom",
    "kei_floorlamp_bristle_blossom",
    "kei_floorlamp_bristle_blossom.tex",
    "ui",
    "place",
    2,
    { wall_grid = true }
)
table.insert(prefabs, floorlamp)
table.insert(prefabs, floorlamp_placer)
local function AddLampAppearance(style, wall_grid)
    table.insert(prefabs, DeviceSkin.MakePrefab(style.KIT, style.ICON))
    table.insert(prefabs, MakePlacer(style.ICON .. "_placer", style.BUILD, style.BUILD,
        "place", false, not wall_grid, wall_grid, 2, nil, "eight",
        not wall_grid and DeviceTilePlacerPostInit or nil))
end
AddLampAppearance(DeviceSkin.FLOOR, true)
local space_heater, space_heater_placer = MakeDeviceItem(
    "kei_space_heater_item",
    "kei_space_heater",
    "kei_space_heater",
    "kei_space_heater",
    "kei_space_heater.tex",
    "ui",
    "place",
    2,
    { fixed_facing = true, placer_postinit = Thermal.Placer },
    "images/inventoryimages/kei_space_heater.xml"
)
table.insert(prefabs, space_heater)
table.insert(prefabs, space_heater_placer)
local heater_style = DeviceSkin.HEATER
table.insert(prefabs, DeviceSkin.MakePrefab(heater_style.KIT, heater_style.ICON))
table.insert(prefabs, MakePlacer(heater_style.ICON .. "_placer", heater_style.BUILD, heater_style.BUILD,
    "place", false, true, false, 2, nil, nil, Thermal.Placer))

local fan_ice, fan_ice_placer = MakeDeviceItem(
    "kei_fanice_item",
    "kei_fanice",
    "kei_fanice",
    "kei_fanice",
    "kei_fanice.tex",
    "ui",
    "place",
    2,
    { fixed_facing = true, placer_postinit = Thermal.Placer },
    "images/inventoryimages/kei_fanice.xml"
)
table.insert(prefabs, fan_ice)
table.insert(prefabs, fan_ice_placer)
local fan_style = DeviceSkin.FAN
table.insert(prefabs, DeviceSkin.MakePrefab(fan_style.KIT, fan_style.ICON))
table.insert(prefabs, MakePlacer(fan_style.ICON .. "_placer", fan_style.BUILD, fan_style.BUILD,
    "place", false, true, false, 2, nil, nil, Thermal.Placer))
table.insert(prefabs, Prefab("kei_fanIce_item", function()
    return SpawnPrefab("kei_fanice_item")
end))
local sun_lamp, sun_lamp_placer = MakeDeviceItem(
    "kei_sun_lamp_item",
    "kei_sun_lamp",
    "kei_sun_lamp",
    "kei_sun_lamp",
    "kei_sun_lamp.tex",
    "ui",
    "place",
    2,
    { placer_postinit = DeviceTilePlacerPostInit }
)
table.insert(prefabs, sun_lamp)
table.insert(prefabs, sun_lamp_placer)
AddLampAppearance(DeviceSkin.SUN, false)
local wire, wire_placer = MakeWireItem(
    "kei_utilities_electric_item",
    "kei_utilities_electric",
    "kei_utilities_electric.tex",
    "power",
    "kei_power_wire_node"
)
table.insert(prefabs, wire)
table.insert(prefabs, wire_placer)
local conduct, conduct_placer = MakeWireItem(
    "kei_utilities_electric_conduct_item",
    "kei_utilities_electric_conduct",
    "kei_utilities_electric_conduct.tex",
    "power",
    "kei_power_conduct_wire_node"
)
table.insert(prefabs, conduct)
table.insert(prefabs, conduct_placer)
local hiwatt, hiwatt_placer = MakeWireItem(
    "kei_utilities_electric_conduct_hiwatt_item",
    "kei_utilities_electric_conduct_hiwatt",
    "kei_utilities_electric_conduct_hiwatt.tex",
    "power",
    "kei_power_hiwatt_wire_node"
)

local signal, signal_placer = MakeWireItem(
    "kei_logic_wires_item",
    "kei_logic_wires",
    "kei_logic_wires.tex",
    "signal",
    "kei_logic_wire_node"
)
table.insert(prefabs, signal)
table.insert(prefabs, signal_placer)
table.insert(prefabs, hiwatt)
table.insert(prefabs, hiwatt_placer)

return unpack(prefabs)
