-- 模组资源统一清单。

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
    "anim/kei_items.zip",
    "anim/kei_life_cd.zip",
    "anim/kei_biome_cd.zip",
    "anim/kei_beast_purple_cd.zip",
    "anim/kei_beast_golden_cd.zip",
    "anim/kei_data_recorder.zip",
    "anim/kei_data_miner.zip",
    "anim/kei_protocol_binder.zip",
    "anim/kei_protocol_popup.zip",
    "anim/ui_kei_protocol_box_7x1.zip",
    "anim/ui_kei_mini_alice_box_14x1.zip",
    "anim/wx_chassis.zip",
    "anim/status_meter_wx_shield.zip",
    "anim/kei_dev_generator.zip",
    "anim/kei_portable_generator.zip",
    "anim/kei_batterysm.zip",
    "anim/kei_electrobank.zip",
    "anim/kei_electrobank_charger_small.zip",
    "anim/kei_research_center.zip",
    "anim/kei_research_center2.zip",
    "anim/kei_research_space.zip",
    "anim/kei_material_research_centre.zip",
    "anim/kei_utilities_electric.zip",
    "anim/kei_floorlamp_bristle_blossom.zip",
    "anim/kei_space_heater.zip",
    "anim/kei_fanice.zip",
    "anim/kei_sun_lamp.zip",
    "anim/kei_utilities_electric_conduct.zip",
    "anim/kei_utilities_electric_conduct_hiwatt.zip",
    "anim/kei_logic_wires.zip",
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
    "images/inventoryimages/kei_life_cd_item",
    "images/inventoryimages/kei_biome_cd_item",
    "images/inventoryimages/kei_beast_purple_cd_item",
    "images/inventoryimages/kei_beast_golden_cd_item",
    "images/inventoryimages/kei_protocol_binder",
    "images/inventoryimages/kei_mini_alice",
    "images/inventoryimages/kei_protocol_slot_states",
    "images/hud/kei_protocol_slot_locked",
    "images/hud/kei_protocol_slot_unlocked",
    "images/hud/kei_protocol_panel",
    "images/hud/kei_task_book",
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
    "images/inventoryimages/kei_items_ir",
    "images/inventoryimages/kei_portable_generators",
}

for _, path in ipairs(ANIM_ASSETS) do
    table.insert(Assets, Asset("ANIM", path))
end

for _, path in ipairs(ATLAS_ASSETS) do
    table.insert(Assets, Asset("ATLAS", path .. ".xml"))
    table.insert(Assets, Asset("IMAGE", path .. ".tex"))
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

AddMinimapAtlas("images/map_icons/kei.xml")
AddMinimapAtlas("images/map_icons/wandering_trader.xml")
AddMinimapAtlas("images/map_icons/kei_drone.xml")
AddMinimapAtlas("images/inventoryimages/kei_portable_generators.xml")
RegisterInventoryItemAtlas("images/inventoryimages/kei_portable_generators.xml", "kei_portable_generator.tex")
RegisterInventoryItemAtlas("images/inventoryimages/kei_portable_generators.xml", "kei_portable_generator_socketed.tex")
