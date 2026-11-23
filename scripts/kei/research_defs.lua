-- Shared technology catalogue. UI and server use the same stable IDs.
local TECH_ICON_ATLAS = "images/inventoryimages/kei_items_ir.xml"
local CHARACTER_UPGRADE_ATLAS = "images/hud/kei_research_upgrades.xml"
local TECH_CHARACTER_UPGRADES = {
    { prefab = "kei_protocol_slot_unlock", name = "插槽解锁" },
    { prefab = "kei_mini_alice_page_unlock", name = "娇小爱丽丝升级" },
    { prefab = "kei_analysis_armor_upgrade", name = "虚拟护甲升级" },
}

local function MakeTechCharacterUpgradeRow(building)
    local row = {}
    for index, upgrade in ipairs(TECH_CHARACTER_UPGRADES) do
        row[index] = {
            id = upgrade.prefab .. ":" .. building,
            prefab = upgrade.prefab, name = upgrade.name,
            atlas = CHARACTER_UPGRADE_ATLAS, image = upgrade.prefab .. ".tex",
            requirements = { building },
        }
    end
    return row
end

local DRONE_UPGRADE_TEXT = {
    mobility = { name = "动力强化", description = "无人机飞行速度增加 3 单位/秒。" },
    battery = { name = "电池扩容", description = "控制器电量上限增加 600 点。" },
    signal = { name = "信号强化", description = "无人机控制半径增加 500。" },
}

local function DroneUpgrade(kind, stage, building)
    local prefab = "kei_rotor_upgrade_" .. kind
    local text = DRONE_UPGRADE_TEXT[kind]
    local rank = ({ "I", "II", "III", "IV" })[stage]
    local requirements = { building }
    if stage > 1 then table.insert(requirements, prefab .. "_" .. (stage - 1)) end
    return {
        id = prefab .. "_" .. stage, prefab = prefab, upgrade = kind, cap = stage,
        name = text.name .. " " .. rank, rank = rank, anim = "icon_upgrade_" .. kind,
        description = text.description,
        requirements = requirements,
    }
end

local TECH_LEVELS = {
    {
        building = "kei_research_center",
        left_rows = {
            {
                {
                    prefab = "kei_rotor_upgrade_power_reduction", anim = "icon_upgrade_power_reduction",
                    requirements = { "kei_research_center" },
                },
                DroneUpgrade("mobility", 1, "kei_research_center"),
                DroneUpgrade("battery", 1, "kei_research_center"),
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
                {
                    prefab = "researchlab", prototyper_tree = "SCIENCEMACHINE",
                    description = "永久获得科学机器的制作能力，可随身使用一级科学和一级魔法科技。",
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
                {
                    prefab = "kei_logic_wires_item", name = "信号线路",
                    atlas = TECH_ICON_ATLAS, image = "kei_logic_wires.tex",
                },
            },
        },
    },
    {
        building = "kei_research_center2",
        left_rows = {
            {
                DroneUpgrade("signal", 1, "kei_research_center2"),
                DroneUpgrade("mobility", 2, "kei_research_center2"),
                DroneUpgrade("battery", 2, "kei_research_center2"),
            },
            MakeTechCharacterUpgradeRow("kei_research_center2"),
            {
                {
                    prefab = "kei_rotor_skill_fishing", name = "捕捞光束", anim = "icon_fishing",
                    requirements = { "kei_research_center2" },
                },
                {
                    id = "kei_rotor_skill_collect_2", prefab = "kei_rotor_skill_collect",
                    name = "收集光束 II", rank = "II", anim = "icon_collect",
                    description = "额外解锁范围采集作物，并收入娇小爱丽丝。",
                    requirements = { "kei_research_center2", "kei_rotor_skill_collect_1" },
                },
            },
            {
                {
                    prefab = "kei_rotor_skill_confinement", name = "禁锢光束",
                    anim = "icon_confinement", requirements = { "kei_research_center2" },
                },
                {
                    id = "kei_rotor_skill_friendly_1", prefab = "kei_rotor_skill_friendly",
                    name = "隐匿光束 I", rank = "I",
                    description = "抑制敌人主动攻击，并定时清除光束范围内玩家的仇恨。",
                    anim = "icon_friendly", requirements = { "kei_research_center2" },
                },
                {
                    id = "kei_rotor_skill_nature_1", prefab = "kei_rotor_skill_nature",
                    name = "自然光束 I", rank = "I",
                    description = "为范围内的农田补水并补满三种养分。",
                    anim = "icon_nature", requirements = { "kei_research_center2" },
                },
            },
        },
        right_rows = {
            {
                {
                    prefab = "researchlab2", prototyper_tree = "ALCHEMYMACHINE",
                    description = "永久获得炼金引擎的制作能力，可随身使用二级科学和一级魔法科技。",
                    requirements = { "kei_research_center2", "researchlab" },
                },
                {
                    prefab = "kei_utilities_electric_conduct_hiwatt_item",
                    atlas = TECH_ICON_ATLAS, image = "kei_utilities_electric_conduct_hiwatt.tex",
                    requirements = { "kei_research_center2", "kei_utilities_electric_conduct_item" },
                },
                {
                    prefab = "kei_generator_petrol", name = "石油发电机",
                    atlas = TECH_ICON_ATLAS, image = "kei_generator_petrol.tex",
                    description = "以石油为燃料的发电设备。",
                    requirements = { "kei_research_center2" },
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
                DroneUpgrade("signal", 2, "kei_research_space"),
                DroneUpgrade("mobility", 3, "kei_research_space"),
                DroneUpgrade("battery", 3, "kei_research_space"),
            },
            MakeTechCharacterUpgradeRow("kei_research_space"),
            {
                {
                    id = "kei_rotor_skill_friendly_2", prefab = "kei_rotor_skill_friendly",
                    name = "隐匿光束 II", rank = "II", anim = "icon_friendly",
                    description = "光束内待机的玩家无法被选中或锁定，移动、攻击或交互时立即现形。",
                    requirements = { "kei_research_space", "kei_rotor_skill_friendly_1" },
                },
                {
                    id = "kei_rotor_skill_nature_2", prefab = "kei_rotor_skill_nature",
                    name = "自然光束 II", rank = "II", anim = "icon_nature",
                    description = "额外缩短范围内农作物当前阶段的剩余生长时间。",
                    requirements = { "kei_research_space", "kei_rotor_skill_nature_1" },
                },
            },
            {
                {
                    prefab = "kei_rotor_skill_strengthen", name = "强化光束", anim = "icon_strengthen",
                    requirements = { "kei_research_space" },
                },
                {
                    prefab = "kei_rotor_skill_dead", name = "死亡光束", anim = "icon_dead",
                    requirements = { "kei_research_space" },
                },
                {
                    prefab = "kei_rotor_skill_teleport", name = "传送光束", anim = "icon_teleport",
                    requirements = { "kei_research_space" },
                },
            },
        },
        right_rows = {
            {
                {
                    prefab = "researchlab4", prototyper_tree = "PRESTIHATITATOR",
                    description = "永久获得灵子分解器的制作能力，可随身使用二级魔法科技。",
                    requirements = { "kei_research_space", "researchlab2" },
                },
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
        left_rows = {
            {
                DroneUpgrade("mobility", 4, "kei_material_research_centre"),
                DroneUpgrade("battery", 4, "kei_material_research_centre"),
            },
            MakeTechCharacterUpgradeRow("kei_material_research_centre"),
        },
        right_rows = {
            {
                {
                    prefab = "researchlab3", name = "暗影操控仪", prototyper_tree = "SHADOWMANIPULATOR",
                    description = "永久获得暗影操控仪的制作能力，可随身使用三级魔法科技。",
                    requirements = { "kei_material_research_centre", "researchlab4" },
                },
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

local Defs = { LEVELS = TECH_LEVELS, NODES = {}, ORDERED_NODES = {}, SKILL_NODES = {}, RECIPES = {}, RADIUS = 8 }
Defs.MERGED_NODES = {}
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
    Device("kei_logic_not_item", "非门", "kei_logic_wires"),
    {
        id = "kei_sensors", prefab = "kei_sensor_light_item", name = "传感器",
        atlas = TECH_ICON_ATLAS, image = "kei_floorlamp_bristle_blossom.tex",
        description = "解锁光敏传感器、时间传感器和温度传感器的制作配方。",
        merged_recipes = { "kei_sensor_light_item", "kei_sensor_time_item", "kei_sensor_temperature_item" },
    },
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
    kei_rotor_skill_fishing = "fishing",
    kei_rotor_skill_collect_1 = "collect", kei_rotor_skill_collect_2 = "collect_harvest",
    kei_rotor_skill_confinement = "confinement", kei_rotor_skill_friendly_1 = "friendly",
    kei_rotor_skill_nature_1 = "nature",
    kei_rotor_skill_strengthen = "strengthen", kei_rotor_skill_dead = "dead",
    kei_rotor_skill_teleport = "teleport",
}
local function AddNode(node)
    Defs.NODES[node.id] = node
    table.insert(Defs.ORDERED_NODES, node)
end

local function Register(node, tier)
    node.id = node.id or node.prefab
    node.tier = tier
    node.duration = ({ 60, 120, 180, 240 })[tier]
    node.scans = SCANS[node.id] or 0
    node.planned = PLANNED[node.id] == true
    node.bootstrap = Defs.BOOTSTRAP[node.id] == true
    node.skill = SKILLS[node.id]
    if node.skill ~= nil then Defs.SKILL_NODES[node.skill] = node end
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
    elseif prefab == "kei_rotor_upgrade_power_reduction" then
        node.upgrade, node.cap = "power_reduction", 1
    end
    if not node.planned and not node.bootstrap and not prefab:find("^kei_rotor_") then
        if node.upgrade ~= nil then
            Defs.RECIPES[prefab] = { research_only = true }
        elseif node.merged_recipes ~= nil then
            for _, recipe in ipairs(node.merged_recipes) do
                Defs.RECIPES[recipe] = { id = node.id }
                Defs.MERGED_NODES[recipe] = node.id
            end
        elseif node.prototyper_tree == nil then
            local recipe = prefab
            if prefab == "kei_generator_nuclear" or prefab == "kei_solar_panel"
                or prefab == "kei_electrobank_discharger_large" then
                recipe = prefab .. "_item"
            end
            node.recipe = recipe
            Defs.RECIPES[recipe] = { id = node.id }
        end
    end
    AddNode(node)
end

for tier, level in ipairs(TECH_LEVELS) do
    local station = { id = level.building, prefab = level.building, tier = math.max(1, tier - 1),
        duration = (tier - 1) * 120, scans = math.max(0, (tier - 1) * 5),
        prerequisites = {}, bootstrap = tier == 1, recipe = level.building .. "_item" }
    if tier > 2 then station.prerequisites = { TECH_LEVELS[tier - 1].building } end
    AddNode(station)
    if tier > 1 then Defs.RECIPES[station.recipe] = { id = station.id } end
    for _, rows in ipairs({ level.left_rows, level.right_rows }) do
        for _, row in ipairs(rows or {}) do
            for _, node in ipairs(row) do
                Register(node, tier)
            end
        end
    end
end
return Defs
