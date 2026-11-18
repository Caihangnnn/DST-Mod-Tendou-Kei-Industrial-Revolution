-- Shared technology catalogue. UI and server use the same stable IDs.
local TECH_ICON_ATLAS = "images/inventoryimages/kei_items_ir.xml"
local TECH_CHARACTER_UPGRADES = {
    {
        prefab = "kei_protocol_slot_unlock", name = "插槽解锁",
        atlas = "images/inventoryimages/kei_protocol_slot_states.xml", image = "kei_protocol_slot_openable.tex",
    },
    {
        prefab = "kei_mini_alice_page_unlock", name = "娇小爱丽丝升级",
        atlas = "images/inventoryimages/kei_alice_slot.xml", image = "kei_alice_slot.tex",
    },
    {
        prefab = "kei_analysis_armor_upgrade", name = "虚拟护甲升级",
        atlas = "images/inventoryimages/kei_items.xml", image = "kei_analysis_cd.tex",
    },
}

local function MakeTechCharacterUpgradeRow(building)
    local row = {}
    for index, upgrade in ipairs(TECH_CHARACTER_UPGRADES) do
        row[index] = {
            id = upgrade.prefab .. ":" .. building,
            prefab = upgrade.prefab, name = upgrade.name, atlas = upgrade.atlas, image = upgrade.image,
            requirements = { building },
        }
    end
    return row
end

local TECH_LEVELS = {
    {
        building = "kei_research_center",
        left_rows = {
            {
                {
                    prefab = "kei_rotor_upgrade_mobility", anim = "icon_upgrade_mobility",
                    requirements = { "kei_research_center" },
                },
                {
                    prefab = "kei_rotor_upgrade_battery", anim = "icon_upgrade_battery",
                    requirements = { "kei_research_center" },
                },
            },
            MakeTechCharacterUpgradeRow("kei_research_center"),
            {
                { prefab = "kei_rotor_skill_resurrection", name = "苏生光束", anim = "icon_resurrection" },
                { prefab = "kei_rotor_skill_heal", name = "治愈光束", anim = "icon_heal" },
                {
                    id = "kei_rotor_skill_collect_1", prefab = "kei_rotor_skill_collect",
                    name = "收集光束 I", rank = "I", anim = "icon_collect",
                    description = "收集地面物品与巨大作物，并收入娇小爱丽丝。",
                    requirements = { "kei_research_center" },
                },
            },
        },
        right_rows = {
            {
                {
                    prefab = "kei_genetic_analysis_station",
                    atlas = TECH_ICON_ATLAS, image = "kei_genetic_analysis_station.tex",
                    requirements = { "kei_research_center" },
                },
            },
            {
                {
                    prefab = "kei_generator_wood", name = "木料发电机",
                    atlas = TECH_ICON_ATLAS, image = "kei_generator_wood.tex",
                    description = "以木料为燃料的发电设备。",
                    requirements = { "kei_research_center" },
                },
                {
                    prefab = "kei_floorlamp_bristle_blossom_item",
                    atlas = TECH_ICON_ATLAS, image = "kei_floorlamp_bristle_blossom.tex",
                    requirements = { "kei_research_center" },
                },
                {
                    prefab = "kei_data_miner", name = "数据挖掘机",
                    anim = "ui", bank = "kei_data_miner",
                    description = "用于挖掘数据的设备。",
                    requirements = { "kei_research_center" },
                },
            },
            {
                { prefab = "researchlab" },
                {
                    prefab = "kei_utilities_electric_item",
                    atlas = TECH_ICON_ATLAS, image = "kei_utilities_electric.tex",
                    requirements = { "kei_research_center" },
                },
                {
                    prefab = "kei_utilities_electric_conduct_item",
                    atlas = TECH_ICON_ATLAS, image = "kei_utilities_electric_conduct.tex",
                    requirements = { "kei_research_center", "kei_utilities_electric_item" },
                },
            },
        },
    },
    {
        building = "kei_research_center2",
        left_rows = {
            {
                {
                    id = "kei_rotor_skill_collect_2", prefab = "kei_rotor_skill_collect",
                    name = "收集光束 II", rank = "II", anim = "icon_collect",
                    description = "额外解锁范围采集作物，并收入娇小爱丽丝。",
                    requirements = { "kei_research_center2", "kei_rotor_skill_collect_1" },
                    split_top_inputs = true,
                },
            },
            MakeTechCharacterUpgradeRow("kei_research_center2"),
            {
                {
                    prefab = "kei_rotor_skill_confinement", name = "禁锢光束",
                    anim = "icon_confinement", requirements = { "kei_research_center2" },
                },
                {
                    id = "kei_rotor_skill_friendly_1", prefab = "kei_rotor_skill_friendly",
                    name = "隐匿光束 I", rank = "I",
                    anim = "icon_friendly", requirements = { "kei_research_center2" },
                },
                {
                    id = "kei_rotor_skill_nature_1", prefab = "kei_rotor_skill_nature",
                    name = "自然光束 I", rank = "I",
                    anim = "icon_nature", requirements = { "kei_research_center2" },
                },
            },
        },
        right_rows = {
            {
                { prefab = "researchlab2" },
                {
                    prefab = "kei_generator_petrol", name = "石油发电机",
                    atlas = TECH_ICON_ATLAS, image = "kei_generator_petrol.tex",
                    description = "以石油为燃料的发电设备。",
                    requirements = { "kei_research_center2" },
                },
                {
                    prefab = "kei_utilities_electric_conduct_hiwatt_item",
                    atlas = TECH_ICON_ATLAS, image = "kei_utilities_electric_conduct_hiwatt.tex",
                    requirements = { "kei_research_center2", "kei_utilities_electric_conduct_item" },
                    split_top_inputs = true,
                },
            },
            {
                {
                    prefab = "kei_electrobank",
                    atlas = TECH_ICON_ATLAS, image = "kei_electrobank.tex",
                    requirements = { "kei_research_center2" },
                },
                {
                    prefab = "kei_electrobank_charger_small_item", name = "移动电池充电机",
                    atlas = TECH_ICON_ATLAS, image = "kei_electrobank_charger_small.tex",
                    requirements = { "kei_research_center2" },
                },
                {
                    prefab = "kei_electrobank_discharger_large", name = "大型放电器",
                    atlas = TECH_ICON_ATLAS, image = "kei_electrobank_discharger_large.tex",
                    description = "移动电池用大型放电设备。",
                    requirements = { "kei_research_center2" },
                },
            },
            {
                {
                    prefab = "kei_space_heater_item",
                    atlas = TECH_ICON_ATLAS, image = "kei_space_heater.tex",
                    requirements = { "kei_research_center2" },
                },
                {
                    prefab = "kei_fanice_item",
                    atlas = TECH_ICON_ATLAS, image = "kei_fanice.tex",
                    requirements = { "kei_research_center2" },
                },
                {
                    prefab = "kei_sun_lamp_item",
                    atlas = TECH_ICON_ATLAS, image = "kei_sun_lamp.tex",
                    requirements = { "kei_research_center2" },
                },
            },
        },
    },
    {
        building = "kei_research_space",
        left_rows = {
            {
                {
                    id = "kei_rotor_skill_friendly_2", prefab = "kei_rotor_skill_friendly",
                    name = "隐匿光束 II", rank = "II", anim = "icon_friendly",
                    description = "隐匿光束的进阶研究。",
                    requirements = { "kei_research_space", "kei_rotor_skill_friendly_1" },
                    split_top_inputs = true,
                },
                {
                    id = "kei_rotor_skill_nature_2", prefab = "kei_rotor_skill_nature",
                    name = "自然光束 II", rank = "II", anim = "icon_nature",
                    description = "自然光束的进阶研究。",
                    requirements = { "kei_research_space", "kei_rotor_skill_nature_1" },
                    split_top_inputs = true,
                },
            },
            MakeTechCharacterUpgradeRow("kei_research_space"),
        },
        right_rows = {
            {
                { prefab = "researchlab4" },
                {
                    prefab = "kei_solar_panel", name = "太阳能发电机",
                    atlas = TECH_ICON_ATLAS, image = "kei_solar_panel.tex",
                    description = "利用阳光发电。",
                    requirements = { "kei_research_space" },
                },
                {
                    prefab = "kei_turbine_reef", name = "潮汐发电机",
                    atlas = TECH_ICON_ATLAS, image = "kei_turbine_reef.tex",
                    description = "利用潮汐发电。",
                    requirements = { "kei_research_space" },
                },
            },
        },
    },
    {
        building = "kei_material_research_centre",
        left_rows = { MakeTechCharacterUpgradeRow("kei_material_research_centre") },
        right_rows = {
            {
                { prefab = "researchlab3", name = "暗影操控仪" },
                {
                    prefab = "kei_generator_nuclear", name = "核能发电机",
                    atlas = TECH_ICON_ATLAS, image = "kei_generator_nuclear.tex",
                    description = "利用核能发电的设备。",
                    requirements = { "kei_material_research_centre" },
                },
            },
        },
    },
}

local Defs = { LEVELS = TECH_LEVELS, NODES = {}, RECIPES = {}, RADIUS = 8 }
Defs.STATIONS = {
    kei_research_center = { tier = 1, power = 400 },
    kei_research_center2 = { tier = 2, power = 800 },
    kei_research_space = { tier = 3, power = 1200 },
    kei_material_research_centre = { tier = 4, power = 1600 },
}
Defs.BOOTSTRAP = {
    kei_research_center = true, kei_research_center_item = true,
    kei_generator_wood = true, kei_generator_wood_item = true,
    kei_utilities_electric_item = true,
}

local function Device(prefab, name, image)
    return { prefab = prefab, name = name, atlas = TECH_ICON_ATLAS,
        image = (image or prefab:gsub("_item$", "")) .. ".tex" }
end
table.insert(TECH_LEVELS[1].right_rows, {
    Device("kei_smartbattery_item", "智能电池"),
    Device("kei_logic_wires_item", "信号线路"),
    Device("kei_logic_not_item", "非门", "kei_logic_wires"),
})
table.insert(TECH_LEVELS[1].right_rows, {
    Device("kei_sensor_light_item", "光敏传感器", "kei_floorlamp_bristle_blossom"),
    Device("kei_sensor_time_item", "时间传感器", "kei_research_space"),
    Device("kei_sensor_temperature_item", "温度传感器", "kei_space_heater"),
})
-- These XMind branches depend on fluid/geyser/world-generation gameplay.
-- Keep them visible as a roadmap, with no research button or false unlock.
local PLANNED = { kei_generator_petrol = true, kei_turbine_reef = true, kei_data_miner = true }
local SCANS = {
    kei_genetic_analysis_station = 5,
    kei_rotor_skill_resurrection = 3, kei_rotor_skill_heal = 5,
    kei_rotor_skill_confinement = 10, kei_rotor_skill_friendly_1 = 10,
    kei_rotor_skill_nature_1 = 10, kei_rotor_skill_friendly_2 = 20,
    kei_rotor_skill_nature_2 = 20,
}
local SKILLS = {
    kei_rotor_skill_resurrection = "resurrection", kei_rotor_skill_heal = "heal",
    kei_rotor_skill_collect_1 = "collect", kei_rotor_skill_collect_2 = "collect_harvest",
    kei_rotor_skill_confinement = "confinement", kei_rotor_skill_friendly_1 = "friendly",
    kei_rotor_skill_nature_1 = "nature",
}
local function Register(node, tier)
    node.id = node.id or node.prefab
    node.tier = tier
    node.duration = ({ 60, 120, 180, 240 })[tier]
    node.scans = SCANS[node.id] or 0
    node.planned = PLANNED[node.id] == true
    node.bootstrap = Defs.BOOTSTRAP[node.id] == true
    node.skill = SKILLS[node.id]
    node.prerequisites = {}
    for _, id in ipairs(node.requirements or {}) do
        if Defs.STATIONS[id] == nil then table.insert(node.prerequisites, id) end
    end
    local prefab = node.prefab
    if prefab == "kei_protocol_slot_unlock" then
        node.upgrade, node.cap = "slots", ({ 2, 4, 6, 7 })[tier]
    elseif prefab == "kei_mini_alice_page_unlock" then
        node.upgrade, node.cap = "alice", ({ 2, 3, 4, 10 })[tier]
    elseif prefab == "kei_analysis_armor_upgrade" then
        node.upgrade, node.cap = "armor", ({ 1, 2, 3, 5 })[tier]
    elseif prefab == "kei_rotor_upgrade_mobility" then
        node.upgrade, node.cap = "mobility", 5
    elseif prefab == "kei_rotor_upgrade_battery" then
        node.upgrade, node.cap = "battery", 10
    end
    if prefab == "kei_rotor_skill_friendly" and node.rank == "II" then
        node.description = "隐匿光束清除仇恨的间隔减半。"
    elseif prefab == "kei_rotor_skill_nature" and node.rank == "II" then
        node.description = "自然光束的作用半径增加 50%。"
    end
    if not node.planned and not node.bootstrap then
        if node.skill ~= nil or node.upgrade ~= nil or prefab:find("^kei_rotor_skill_") then
            Defs.RECIPES[prefab] = { research_only = true }
        elseif not prefab:find("^researchlab") then
            local recipe = prefab
            if prefab == "kei_generator_nuclear" or prefab == "kei_solar_panel"
                or prefab == "kei_electrobank_discharger_large" then
                recipe = prefab .. "_item"
            end
            node.recipe = recipe
            Defs.RECIPES[recipe] = { id = node.id }
        end
    end
    Defs.NODES[node.id] = node
end

for tier, level in ipairs(TECH_LEVELS) do
    local station = { id = level.building, prefab = level.building, tier = math.max(1, tier - 1),
        duration = (tier - 1) * 120, scans = math.max(0, (tier - 1) * 5),
        prerequisites = {}, bootstrap = tier == 1, recipe = level.building .. "_item" }
    if tier > 2 then station.prerequisites = { TECH_LEVELS[tier - 1].building } end
    Defs.NODES[station.id] = station
    if tier > 1 then Defs.RECIPES[station.recipe] = { id = station.id } end
    for _, rows in ipairs({ level.left_rows, level.right_rows }) do
        for _, row in ipairs(rows or {}) do
            for _, node in ipairs(row) do
                if not node.prefab:find("^researchlab") then Register(node, tier) end
            end
        end
    end
end
return Defs
