-- 模组资源统一清单。
local LifeProtocolDefs = require("kei/protocols/life")

Assets = {
    Asset("SOUNDPACKAGE", "sound/tendou_kei_vc.fev"),
    Asset("SOUND", "sound/tendou_kei_vc.fsb"),
    Asset("SOUNDPACKAGE", "sound/kei_hit_sound.fev"),
    Asset("SOUND", "sound/kei_hit_sound.fsb"),
    Asset("SOUNDPACKAGE", "sound/kei_carol_a01.fev"),
    Asset("SOUND", "sound/kei_carol_a01.fsb"),
}

local ANIM_ASSETS = {
    "anim/kei.zip",
    "anim/ghost_kei_build.zip",
    "anim/kei_custom_idles.zip",
    "anim/kei_items.zip",
    "anim/kei_protocol_ground.zip",
    "anim/kei_data_recorder.zip",
    "anim/kei_record_drone.zip",
    "anim/kei_data_miner.zip",
    "anim/kei_data_miner_lightcore.zip",
    "anim/kei_disc_press.zip",
    "anim/kei_battery_synth.zip",
    "anim/kei_battery.zip",
    "anim/kei_sky_field.zip",
    "anim/kei_pulse_tower.zip",
    "anim/kei_star_gate.zip",
    "anim/kei_star_forge.zip",
    "anim/kei_star_orb.zip",
    "anim/kei_star_map_corners.zip",
    "anim/vaultorbdestination.zip", -- The vanilla map hover trail.
    "anim/kei_protocol_binder.zip",
    "anim/kei_protocol_popup.zip",
    "anim/wx_chassis.zip",
    "anim/status_meter_wx_shield.zip",
    "anim/kei_dev_generator.zip",
    "anim/kei_portable_generator.zip",
    "anim/kei_portable_generator_starlotus.zip",
    "anim/kei_batterysm.zip",
    "anim/kei_smartbattery_bellfruit.zip",
    "anim/kei_largebattery_fruitcluster.zip",
    "anim/kei_generator_wood_smokecap.zip",
    "anim/kei_generator_petrol_emberbamboo.zip",
    "anim/kei_generator_nuclear_moonlotus.zip",
    "anim/kei_rabbit_wheel_acornwheel.zip",
    "anim/kei_solar_panel_sunseed.zip",
    "anim/kei_wind_turbine_windbloom.zip",
    "anim/kei_turbine_reef_tidebloom.zip",
    "anim/kei_oil_well_ambercone.zip",
    "anim/kei_electrobank.zip",
    "anim/kei_electrobank_charger_small.zip",
    "anim/kei_electrobank_charger_small_dewlotus.zip",
    "anim/kei_electrobank_discharger_large_rilllotus.zip",
    "anim/kei_research_center.zip",
    "anim/kei_research_center_songharp.zip",
    "anim/kei_research_center2.zip",
    "anim/kei_research_center2_honeyhorn.zip",
    "anim/kei_research_space.zip",
    "anim/kei_research_space_wingchime.zip",
    "anim/kei_material_research_centre.zip",
    "anim/kei_material_research_centre_fireflyqin.zip",
    "anim/kei_genetic_analysis_station_dewbell.zip",
    "anim/kei_plant_projector_heartwood.zip",
    "anim/kei_utilities_electric.zip",
    "anim/kei_floorlamp_bristle_blossom.zip",
    "anim/kei_floorlamp_bristle_blossom_glowbell.zip",
    "anim/kei_space_heater.zip",
    "anim/kei_space_heater_emberbloom.zip",
    "anim/kei_fanice.zip",
    "anim/kei_fanice_frostlotus.zip",
    "anim/kei_sun_lamp.zip",
    "anim/kei_sun_lamp_sunbloom.zip",
    "anim/kei_utilities_electric_conduct.zip",
    "anim/kei_utilities_electric_conduct_hiwatt.zip",
    "anim/kei_logic_wires.zip",
    "anim/kei_logic_not.zip",
    "anim/kei_logic_filter.zip",
    "anim/kei_logic_buffer.zip",
    "anim/kei_sensor_light.zip",
    "anim/kei_sensor_time.zip",
    "anim/kei_sensor_cycle.zip",
    "anim/kei_sensor_temperature.zip",
    "anim/drone_icons_kei.zip",
}

local ATLAS_ASSETS = {
    "bigportraits/kei",
    "bigportraits/kei_none",
    "images/names_kei",
    "images/avatars/avatar_kei",
    "images/avatars/avatar_ghost_kei",
    "images/avatars/self_inspect_kei",
    "images/map_icons/kei",
    "images/map_icons/wandering_trader",
    "images/map_icons/kei_drone",
    "images/saveslot_portraits/kei",
    "images/inventoryimages/kei_items",
    "images/inventoryimages/kei_exp",
    "images/inventoryimages/kei_implant",
    "images/inventoryimages/kei_potential",
    "images/inventoryimages/kei_life_protocols",
    "images/inventoryimages/kei_biome_cd_item",
    "images/inventoryimages/kei_beast_purple_cd_item",
    "images/inventoryimages/kei_beast_golden_cd_item",
    "images/inventoryimages/kei_protocol_binder",
    "images/inventoryimages/kei_mini_alice",
    "images/inventoryimages/kei_protocol_slot_states",
    "images/hud/kei_protocol_slot_locked",
    "images/hud/kei_protocol_slot_unlocked",
    "images/hud/kei_container_skin",
    "images/hud/kei_alice_toolbar",
    "images/hud/kei_machine_containers",
    "images/hud/kei_wheel_fan_slots",
    "images/hud/kei_disc_press_slots",
    "images/hud/kei_plant_projector",
    "images/hud/kei_oil_well_slot",
    "images/hud/kei_data_miner_slot",
    "images/hud/kei_survey_hint",
    "images/hud/kei_petrol_fuel_slot",
    "images/hud/kei_nuclear_shard_slot",
    "images/hud/kei_time_sensor_panel",
    "images/hud/kei_temperature_sensor_panel",
    "images/hud/kei_cycle_sensor_panel",
    "images/hud/kei_smart_battery_panel",
    "images/hud/kei_task_book",
    "images/hud/kei_task_book_status",
    "images/hud/kei_stickers",
    "images/hud/kei_research_tree",
    "images/hud/kei_research_upgrades",
    "images/hud/kei_vitals",
    "images/hud/kei_vital_reservoir",
    "images/hud/kei_power_crystal",
    "images/hud/kei_status_details",
    "images/hud/kei_experience_emblem",
    "images/hud/kei_rotor_pilot_overlay",
    "images/inventoryimages/transparent_slot",
    "images/inventoryimages/kei_alice_slot",
    "images/inventoryimages/analysis_cd_slot",
    "images/inventoryimages/kei_protocol_backgrounds",
    "images/inventoryimages/kei_protocol_bg_fx",
    "images/inventoryimages/kei_items_ir",
    "images/inventoryimages/kei_floorlamp_bristle_blossom_item_glowbell",
    "images/inventoryimages/kei_sun_lamp_item_sunbloom",
    "images/inventoryimages/kei_research_center_item_songharp",
    "images/inventoryimages/kei_research_center2_item_honeyhorn",
    "images/inventoryimages/kei_research_space_item_wingchime",
    "images/inventoryimages/kei_material_research_centre_item_fireflyqin",
    "images/inventoryimages/kei_genetic_analysis_station_dewbell",
    "images/inventoryimages/kei_data_miner",
    "images/inventoryimages/kei_data_miner_item_lightcore",
    "images/inventoryimages/kei_disc_press",
    "images/inventoryimages/kei_battery_synth",
    "images/inventoryimages/kei_battery",
    "images/hud/kei_battery_tray",
    "images/inventoryimages/kei_plant_projector",
    "images/inventoryimages/kei_plant_projector_heartwood",
    "images/inventoryimages/kei_holo_lures",
    "images/inventoryimages/kei_em_turret",
    "images/inventoryimages/kei_meteor_cannon",
    "images/inventoryimages/kei_ores",
    "images/inventoryimages/kei_rabbit_wheel",
    "images/inventoryimages/kei_rabbit_wheel_item_acornwheel",
    "images/inventoryimages/kei_generator_wood_item_smokecap",
    "images/inventoryimages/kei_generator_petrol_item_emberbamboo",
    "images/inventoryimages/kei_generator_nuclear_item_moonlotus",
    "images/inventoryimages/kei_solar_panel",
    "images/inventoryimages/kei_solar_panel_item_sunseed",
    "images/inventoryimages/kei_turbine_reef",
    "images/inventoryimages/kei_turbine_reef_item_tidebloom",
    "images/inventoryimages/kei_oil_well_item_ambercone",
    "images/inventoryimages/kei_sky_field",
    "images/inventoryimages/kei_pulse_tower",
    "images/inventoryimages/kei_star_gate",
    "images/inventoryimages/kei_star_forge",
    "images/inventoryimages/kei_star_orb",
    "images/inventoryimages/kei_wind_turbine",
    "images/inventoryimages/kei_wind_turbine_item_windbloom",
    "images/inventoryimages/kei_smartbattery",
    "images/inventoryimages/kei_largebattery",
    "images/inventoryimages/kei_smartbattery_item_bellfruit",
    "images/inventoryimages/kei_largebattery_item_fruitcluster",
    "images/inventoryimages/kei_electrobank_charger_small",
    "images/inventoryimages/kei_electrobank_discharger_large",
    "images/inventoryimages/kei_electrobank_charger_small_item_dewlotus",
    "images/inventoryimages/kei_electrobank_discharger_large_item_rilllotus",
    "images/inventoryimages/kei_fanice",
    "images/inventoryimages/kei_fanice_item_frostlotus",
    "images/inventoryimages/kei_space_heater",
    "images/inventoryimages/kei_space_heater_item_emberbloom",
    "images/map_icons/kei_storage",
    "images/inventoryimages/kei_data_disk",
    "images/inventoryimages/kei_sensors",
    "images/inventoryimages/kei_sensor_cycle",
    "images/inventoryimages/kei_logic_not",
    "images/inventoryimages/kei_logic_filter",
    "images/inventoryimages/kei_logic_buffer",
    "images/inventoryimages/kei_crude_oil",
    "images/inventoryimages/kei_portable_generators",
    "images/inventoryimages/kei_portable_generator_item_starlotus",
}

for _, path in ipairs(ANIM_ASSETS) do
    table.insert(Assets, Asset("ANIM", path))
end

for _, path in ipairs(ATLAS_ASSETS) do
    table.insert(Assets, Asset("ATLAS", path .. ".xml"))
    table.insert(Assets, Asset("IMAGE", path .. ".tex"))
end

for _, def in ipairs(LifeProtocolDefs.LIFE_PROTOCOL_LIST) do
    RegisterInventoryItemAtlas(LifeProtocolDefs.ICON_ATLAS, def.prefab .. ".tex")
end

PreloadAssets = {
    Asset("ATLAS", "images/hud/kei_vitals.xml"),
    Asset("IMAGE", "images/hud/kei_vitals.tex"),
    Asset("ATLAS", "images/hud/kei_vital_reservoir.xml"),
    Asset("IMAGE", "images/hud/kei_vital_reservoir.tex"),
    Asset("ATLAS", "images/hud/kei_power_crystal.xml"),
    Asset("IMAGE", "images/hud/kei_power_crystal.tex"),
    Asset("ATLAS", "images/hud/kei_status_details.xml"),
    Asset("IMAGE", "images/hud/kei_status_details.tex"),
    Asset("ATLAS", "images/hud/kei_experience_emblem.xml"),
    Asset("IMAGE", "images/hud/kei_experience_emblem.tex"),
}

RegisterInventoryItemAtlas("images/inventoryimages/kei_crude_oil.xml", "kei_crude_oil.tex")
local DeviceSkin = require("kei/skins/floorlamp")
for _, style in ipairs(DeviceSkin.ALL) do
    if style.KIT then RegisterInventoryItemAtlas(style.ATLAS, style.ICON .. ".tex") end
    RegisterInventoryItemAtlas(style.ATLAS, style.BUILD .. ".tex")
end
RegisterInventoryItemAtlas("images/inventoryimages/kei_data_miner.xml", "kei_data_miner.tex")
RegisterInventoryItemAtlas("images/inventoryimages/kei_disc_press.xml", "kei_disc_press.tex")
RegisterInventoryItemAtlas("images/inventoryimages/kei_battery_synth.xml", "kei_battery_synth.tex")
RegisterInventoryItemAtlas("images/inventoryimages/kei_battery.xml", "kei_battery.tex")
RegisterInventoryItemAtlas("images/inventoryimages/kei_rabbit_wheel.xml", "kei_rabbit_wheel.tex")
RegisterInventoryItemAtlas("images/inventoryimages/kei_solar_panel.xml", "kei_solar_panel.tex")
RegisterInventoryItemAtlas("images/inventoryimages/kei_turbine_reef.xml", "kei_turbine_reef.tex")
RegisterInventoryItemAtlas("images/inventoryimages/kei_sky_field.xml", "kei_sky_field.tex")
RegisterInventoryItemAtlas("images/inventoryimages/kei_pulse_tower.xml", "kei_pulse_tower.tex")
for _, name in ipairs({ "kei_star_gate", "kei_star_forge", "kei_star_orb" }) do
    RegisterInventoryItemAtlas("images/inventoryimages/" .. name .. ".xml", name .. ".tex")
end
RegisterInventoryItemAtlas("images/inventoryimages/kei_wind_turbine.xml", "kei_wind_turbine.tex")
RegisterInventoryItemAtlas("images/inventoryimages/kei_smartbattery.xml", "kei_smartbattery.tex")
RegisterInventoryItemAtlas("images/inventoryimages/kei_largebattery.xml", "kei_largebattery.tex")
RegisterInventoryItemAtlas("images/inventoryimages/kei_items_ir.xml", "kei_electrobank.tex")
RegisterInventoryItemAtlas("images/inventoryimages/kei_items_ir.xml", "kei_emptyelectrobank.tex")
RegisterInventoryItemAtlas("images/inventoryimages/kei_electrobank_charger_small.xml", "kei_electrobank_charger_small.tex")
RegisterInventoryItemAtlas("images/inventoryimages/kei_electrobank_discharger_large.xml", "kei_electrobank_discharger_large.tex")
RegisterInventoryItemAtlas("images/inventoryimages/kei_data_disk.xml", "kei_data_disk.tex")
RegisterInventoryItemAtlas("images/inventoryimages/kei_sensor_cycle.xml", "kei_sensor_cycle.tex")
RegisterInventoryItemAtlas("images/inventoryimages/kei_logic_not.xml", "kei_logic_not.tex")
RegisterInventoryItemAtlas("images/inventoryimages/kei_logic_filter.xml", "kei_logic_filter.tex")
RegisterInventoryItemAtlas("images/inventoryimages/kei_logic_buffer.xml", "kei_logic_buffer.tex")
for _, sensor in ipairs({ "kei_sensor_light", "kei_sensor_time", "kei_sensor_temperature" }) do
    RegisterInventoryItemAtlas("images/inventoryimages/kei_sensors.xml", sensor .. ".tex")
end
AddMinimapAtlas("images/map_icons/kei.xml")
AddMinimapAtlas("images/map_icons/wandering_trader.xml")
AddMinimapAtlas("images/map_icons/kei_drone.xml")
AddMinimapAtlas("images/inventoryimages/kei_items_ir.xml")
AddMinimapAtlas("images/inventoryimages/kei_turbine_reef.xml")
AddMinimapAtlas(DeviceSkin.TIDE.ATLAS)
AddMinimapAtlas("images/inventoryimages/kei_sky_field.xml")
AddMinimapAtlas("images/inventoryimages/kei_pulse_tower.xml")
AddMinimapAtlas("images/inventoryimages/kei_holo_lures.xml")
AddMinimapAtlas("images/inventoryimages/kei_em_turret.xml")
AddMinimapAtlas("images/inventoryimages/kei_meteor_cannon.xml")
AddMinimapAtlas("images/inventoryimages/kei_star_gate.xml")
AddMinimapAtlas("images/inventoryimages/kei_star_forge.xml")
AddMinimapAtlas("images/inventoryimages/kei_disc_press.xml")
AddMinimapAtlas("images/inventoryimages/kei_battery_synth.xml")
AddMinimapAtlas("images/inventoryimages/kei_wind_turbine.xml")
AddMinimapAtlas(DeviceSkin.WIND.ATLAS)
AddMinimapAtlas("images/map_icons/kei_storage.xml")
AddMinimapAtlas(DeviceSkin.SMART.ATLAS)
AddMinimapAtlas(DeviceSkin.LARGE.ATLAS)
AddMinimapAtlas("images/inventoryimages/kei_portable_generators.xml")
AddMinimapAtlas(DeviceSkin.PORTABLE.ATLAS)
RegisterInventoryItemAtlas(DeviceSkin.PORTABLE.ATLAS, DeviceSkin.PORTABLE.ICON .. "_socketed.tex")
RegisterInventoryItemAtlas("images/inventoryimages/kei_portable_generators.xml", "kei_portable_generator.tex")
RegisterInventoryItemAtlas("images/inventoryimages/kei_portable_generators.xml", "kei_portable_generator_socketed.tex")
