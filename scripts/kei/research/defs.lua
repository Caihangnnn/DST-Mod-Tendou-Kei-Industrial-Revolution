-- Shared technology catalogue. UI and server use the same stable IDs.
local Slots = require("kei/protocols/slot_unlocks")
local Alice = require("kei/mini_alice")
local TECH_ICON_ATLAS = "images/inventoryimages/kei_items_ir.xml"
local CHARACTER_UPGRADE_ATLAS = "images/hud/kei_research_upgrades.xml"
local TECH_CHARACTER_UPGRADES = {
    { upgrade = "slots", prefab = "kei_protocol_slot_unlock", name = "插槽解锁", description = "解锁下一个协议槽，并提高经验上限" },
    { upgrade = "alice", prefab = "kei_mini_alice_page_unlock", name = "娇小爱丽丝升级", description = "每页增加14格储物空间，满级解锁永久保鲜。" },
    { upgrade = "armor", prefab = "kei_analysis_armor_upgrade", name = "虚拟护甲升级", description = "提升头部和身体数据化装备的护甲继承率。" },
}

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
            {
                DroneUpgrade("signal", 1, "kei_research_center"),
                DroneUpgrade("mobility", 2, "kei_research_center"),
                DroneUpgrade("battery", 2, "kei_research_center"),
            },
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
                    prefab = "kei_battery_synth", name = "电池合成机", recipe = "kei_battery_synth_item",
                    atlas = "images/inventoryimages/kei_items_ir.xml", image = "kei_battery_synth.tex",
                    description = "消耗 200 W，每通电 30 秒将 1 份硝石和 1 个金块合成为 1 节便携电池。断电保留进度。",
                    requirements = { "kei_research_center" },
                },
                {
                    prefab = "researchlab", name = "科学机器", prototyper_tree = "SCIENCEMACHINE",
                    description = "永久获得科学机器的制作能力，可随身使用一级科学和一级魔法科技。",
                    requirements = { "kei_research_center" },
                },
            },
            {
                {
                    prefab = "kei_generator_wood", name = "木料发电机",
                    atlas = TECH_ICON_ATLAS, image = "kei_generator_wood.tex",
                    description = "接入电网后固定输出 400 W。木头、木炭各提供 30 秒工作时间，木板提供 120 秒，最多 480 秒。",
                    requirements = { "kei_research_center" },
                },
                {
                    prefab = "kei_rabbit_wheel", name = "仓鼠轮发电机",
                    atlas = "images/inventoryimages/kei_items_ir.xml", image = "kei_rabbit_wheel.tex",
                    description = "一只活兔可发电 200 W。接线后开始奔跑，可随时取出喂食。",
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
                    recipe = "kei_data_miner_item",
                    description = "耗电 2000 W，每累计通电 960 秒写出一张数据磁盘。磁盘在专用输出格中无限堆叠，可随时取出。",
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
                    description = "解锁信号线、非门、过滤门和缓冲门。手持信号线，先右键发送端，再右键接收端。",
                    merged_recipes = { "kei_logic_wires_item", "kei_logic_not_item",
                        "kei_logic_filter_item", "kei_logic_buffer_item" },
                },
            },
        },
    },
    {
        building = "kei_research_center2",
        left_rows = {
            {
                DroneUpgrade("signal", 2, "kei_research_center2"),
                DroneUpgrade("mobility", 3, "kei_research_center2"),
                DroneUpgrade("battery", 3, "kei_research_center2"),
            },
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
                    prefab = "researchlab2", name = "炼金引擎", prototyper_tree = "ALCHEMYMACHINE",
                    description = "永久获得炼金引擎的制作能力，可随身使用二级科学和一级魔法科技。",
                    requirements = { "kei_research_center2", "researchlab" },
                },
                {
                    prefab = "kei_utilities_electric_conduct_hiwatt_item",
                    atlas = TECH_ICON_ATLAS, image = "kei_utilities_electric_conduct_hiwatt.tex",
                    requirements = { "kei_research_center2", "kei_utilities_electric_conduct_item" },
                },
                {
                    prefab = "kei_oil_well_item", name = "油井",
                    atlas = TECH_ICON_ATLAS, image = "kei_geyser_oil_cap.tex",
                    description = "架在地下梦魇裂缝上，阻止该处生成绝望石矿苗。耗电 240 W，每通电 120 秒产出 1 份石油。",
                },
                {
                    prefab = "kei_generator_petrol", name = "石油发电机",
                    atlas = TECH_ICON_ATLAS, image = "kei_generator_petrol.tex",
                    description = "解锁石油发电机。将油井产出的石油装进燃料格，接线后可输出 800 W。",
                    requirements = { "kei_research_center2", "kei_oil_well_item" },
                },
            },
            {
                {
                    prefab = "kei_data_recorder", name = "数据记录器", recipe = "kei_data_recorder_item",
                    anim = "idle", bank = "kei_data_recorder",
                    description = "投入初级巨兽协议，召唤对应巨兽。击败后可领取高级协议。",
                    requirements = { "kei_research_center2" },
                },
                {
                    merged_recipes = { "kei_electrobank_charger_small_item", "kei_emptyelectrobank" },
                    description = "同时解锁充电机和空的移动电池。接入电网后逐节充电。",
                    prefab = "kei_electrobank_charger_small_item", name = "移动电池充电机",
                    atlas = "images/inventoryimages/kei_items_ir.xml", image = "kei_electrobank_charger_small.tex",
                    requirements = { "kei_research_center2" },
                },
                {
                    prefab = "kei_electrobank_discharger_large", name = "大型放电器",
                    atlas = "images/inventoryimages/kei_items_ir.xml", image = "kei_electrobank_discharger_large.tex",
                    description = "移动电池用大型放电设备。",
                    requirements = { "kei_research_center2" },
                },
                {
                    prefab = "kei_largebattery_item", name = "大电池",
                    atlas = "images/inventoryimages/kei_items_ir.xml", image = "kei_largebattery.tex",
                    description = "储存 120000 J。电网缺电时自动放电，无信号输出。",
                    requirements = { "kei_research_center2" },
                },
            },
            {
                {
                    prefab = "kei_space_heater_item",
                    atlas = "images/inventoryimages/kei_items_ir.xml", image = "kei_space_heater.tex",
                    requirements = { "kei_research_center2" },
                },
                {
                    prefab = "kei_fanice_item",
                    atlas = "images/inventoryimages/kei_items_ir.xml", image = "kei_fanice.tex",
                    requirements = { "kei_research_center2" },
                },
                {
                    prefab = "kei_sun_lamp_item",
                    atlas = TECH_ICON_ATLAS, image = "kei_sun_lamp.tex",
                    requirements = { "kei_research_center2" },
                },
                {
                    prefab = "kei_salt_lure", name = "全息舔盐器",
                    atlas = "images/inventoryimages/kei_items_ir.xml", image = "kei_salt_lure.tex",
                    description = "50 W。吸引半径 5 块地皮内的牛羊，无需补盐。",
                    requirements = { "kei_research_center2" },
                },
                {
                    prefab = "kei_meat_lure", name = "全息肉饵器",
                    atlas = "images/inventoryimages/kei_items_ir.xml", image = "kei_meat_lure.tex",
                    description = "50 W。吸引半径 5 块地皮内的猎犬、蜘蛛等。",
                    requirements = { "kei_research_center2" },
                },
                {
                    prefab = "kei_meteor_cannon", name = "陨石炮",
                    atlas = "images/inventoryimages/kei_items_ir.xml", image = "kei_meteor_cannon.tex",
                    description = "400 W。在高空拦截半径 8 块地皮内的陨石，保留可拾取的碎片。",
                    requirements = { "kei_research_center2" },
                },
                {
                    prefab = "krr_depot", name = "拾遗充电站",
                    atlas = "images/inventoryimages/krr_depot.xml", image = "krr_depot.tex",
                    description = "派拾遗号归箱、采矿、伐木、清桩和补种。",
                    requirements = { "kei_research_center2" },
                },
            },
        },
    },
    {
        building = "kei_research_space",
        left_rows = {
            {
                DroneUpgrade("mobility", 4, "kei_research_space"),
                DroneUpgrade("battery", 4, "kei_research_space"),
            },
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
                    prefab = "researchlab4", name = "灵子分解器", prototyper_tree = "PRESTIHATITATOR",
                    description = "永久获得灵子分解器的制作能力，可随身使用二级魔法科技。",
                    requirements = { "kei_research_space", "researchlab2" },
                },
                {
                    prefab = "kei_solar_panel", name = "太阳能发电机",
                    atlas = "images/inventoryimages/kei_items_ir.xml", image = "kei_solar_panel.tex",
                    description = "地表白天输出 600 W，黄昏输出 300 W。夜晚和洞穴中停止发电。",
                    requirements = { "kei_research_space" },
                },
                {
                    prefab = "kei_wind_turbine", name = "风力发电机", recipe = "kei_wind_turbine_item",
                    atlas = "images/inventoryimages/kei_items_ir.xml", image = "kei_wind_turbine.tex",
                    description = "昼夜发电。春 400 W，夏 150 W，秋 300 W，冬 500 W。",
                    requirements = { "kei_research_space" },
                },
                {
                    prefab = "kei_turbine_reef", name = "潮汐发电机",
                    atlas = "images/inventoryimages/kei_items_ir.xml", image = "kei_turbine_reef.tex",
                    description = "只能放在海上。白天 100～200 W，黄昏 300～400 W，夜晚 500～600 W。月越圆，发电越多。",
                    requirements = { "kei_research_space" },
                },
                {
                    prefab = "kei_sky_field", name = "天穹力场", recipe = "kei_sky_field_item",
                    atlas = "images/inventoryimages/kei_items_ir.xml", image = "kei_sky_field.tex",
                    description = "600 W，半径 5.5 块地皮。地表挡雨和月雹，防过热和夏季自燃，洞穴防酸雨和落石。",
                    requirements = { "kei_research_space" },
                },
                {
                    prefab = "kei_pulse_tower", name = "脉冲电塔", recipe = "kei_pulse_tower_item",
                    atlas = "images/inventoryimages/kei_items_ir.xml", image = "kei_pulse_tower.tex",
                    description = "600 W，每 5 秒放电。半径 6 块地皮，麻痹野生生物 1 秒。",
                    requirements = { "kei_research_space" },
                },
                {
                    prefab = "kei_plant_projector", name = "植株投影仪",
                    atlas = "images/inventoryimages/kei_items_ir.xml", image = "kei_plant_projector.tex",
                    description = "400 W。冬季照常生长，成熟后自动收获。",
                    requirements = { "kei_research_space" },
                },
                {
                    prefab = "kei_ore_reconstructor", name = "矿石重构",
                    atlas = "images/inventoryimages/kei_items_ir.xml", image = "kei_ore_reconstructor.tex",
                    merged_recipes = { "kei_ore_reconstructor", "kei_ore_scanner" },
                    description = "解锁记录仪和重构台。1600 W，每天一块。",
                    requirements = { "kei_research_space" },
                },
            },
        },
    },
    {
        building = "kei_material_research_centre",
        left_rows = {
        },
        right_rows = {
            {
                {
                    prefab = "researchlab3", name = "暗影操控仪", prototyper_tree = "SHADOWMANIPULATOR",
                    description = "永久获得暗影操控仪的制作能力，可随身使用三级魔法科技。",
                    requirements = { "kei_material_research_centre", "researchlab4" },
                },
                {
                    id = "kei_research_data_decode", prefab = "kei_data_miner", name = "高效磁盘写入",
                    anim = "ui", bank = "kei_data_miner", rank = "II", personal = true,
                    description = "部署或打开挖掘机时永久校准该机。每张磁盘的写入时间缩短到 720 秒。",
                    requirements = { "kei_material_research_centre", "kei_data_miner" },
                },
                {
                    prefab = "kei_disc_press", name = "制碟机", recipe = "kei_disc_press_item",
                    atlas = "images/inventoryimages/kei_items_ir.xml", image = "kei_disc_press.tex",
                    description = "800 W，每 120 秒用 1 张数据磁盘制成随机协议礼盒。",
                    requirements = { "kei_material_research_centre" },
                },
                {
                    prefab = "kei_generator_nuclear", name = "核能发电机",
                    atlas = TECH_ICON_ATLAS, image = "kei_generator_nuclear.tex",
                    description = "装入一枚启迪碎片即可持续向电网提供 2000 W，取出后停止发电。",
                    requirements = { "kei_material_research_centre" },
                },
            },
            {
                {
                    prefab = "kei_star_gate", name = "星环传送阵", recipe = "kei_star_gate_item",
                    atlas = "images/inventoryimages/kei_items_ir.xml", image = "kei_star_gate.tex",
                    description = "200 W，右键选择其他通电阵，阵间传送不消耗宝珠。",
                    requirements = { "kei_material_research_centre" },
                },
                {
                    prefab = "kei_star_forge", name = "星环凝珠机", recipe = "kei_star_forge_item",
                    atlas = "images/inventoryimages/kei_items_ir.xml", image = "kei_star_forge.tex",
                    description = "800 W，每通电 480 秒产 1 颗星环宝珠，满格暂停。",
                    requirements = { "kei_material_research_centre" },
                },
                {
                    prefab = "kei_em_turret", name = "电磁炮塔",
                    atlas = "images/inventoryimages/kei_items_ir.xml", image = "kei_em_turret.tex",
                    description = "5 格内自动迎敌。蓄能 600 W，满蓄 50 W，伤害 100～500。",
                    requirements = { "kei_material_research_centre" },
                },
            },
        },
    },
}

local Defs = { LEVELS = TECH_LEVELS, NODES = {}, ORDERED_NODES = {}, SKILL_NODES = {}, RECIPES = {}, RADIUS = 8 }
Defs.CHARACTER_STAGES = { {}, {}, {}, {} }
Defs.STATIONS = {
    kei_research_center = { tier = 1, power = 400, visual_scale = 2 },
    kei_research_center2 = { tier = 2, power = 800, visual_scale = 2 },
    kei_research_space = { tier = 3, power = 1200, visual_scale = 1.6 },
    kei_material_research_centre = { tier = 4, power = 1600, visual_scale = 1.6 },
}
Defs.BOOTSTRAP = {
    kei_research_center = true, kei_research_center_item = true,
    kei_generator_wood = true, kei_generator_wood_item = true,
    kei_rabbit_wheel = true, kei_rabbit_wheel_item = true,
    kei_utilities_electric_item = true,
}

table.insert(TECH_LEVELS[1].right_rows, {
    {
        prefab = "kei_smartbattery_item", name = "智能电池",
        atlas = "images/inventoryimages/kei_items_ir.xml", image = "kei_smartbattery.tex",
        description = "储存 24000 J。立柱灯带显示红绿信号，底部显示电量。",
    },
    {
        id = "kei_sensors", prefab = "kei_sensor_light_item", name = "传感器",
        requirements = { "kei_logic_wires_item" },
        atlas = "images/inventoryimages/kei_items_ir.xml", image = "kei_sensor_light.tex",
        description = "解锁光敏、时间、温度和周期传感器的制作配方。",
        merged_recipes = { "kei_sensor_light_item", "kei_sensor_time_item", "kei_sensor_temperature_item", "kei_sensor_cycle_item" },
    },
})
local Costs = require("kei/research/costs")
local SKILLS = {
    kei_rotor_skill_resurrection = "resurrection", kei_rotor_skill_heal = "heal",
    kei_rotor_skill_fishing = "fishing",
    kei_rotor_skill_collect_1 = "collect", kei_rotor_skill_collect_2 = "collect_harvest",
    kei_rotor_skill_confinement = "confinement", kei_rotor_skill_friendly_1 = "friendly",
    kei_rotor_skill_nature_1 = "nature",
    kei_rotor_skill_strengthen = "strengthen", kei_rotor_skill_dead = "dead",
    kei_rotor_skill_teleport = "teleport",
}
-- Key by stable research ID, including @tier for repeatable character stages.
local STATION_MATERIALS = {
    kei_research_center2 = { kei_data_disk = 2 },
    kei_research_space = { kei_data_disk = 4 },
    kei_material_research_centre = { kei_data_disk = 8 },
}

local function AddNode(node)
    local cost = Costs[node.id]
    node.materials = cost and cost.materials or STATION_MATERIALS[node.id]
    node.disk_cost = cost and cost.disks
    Defs.NODES[node.id] = node
    table.insert(Defs.ORDERED_NODES, node)
end

local function Register(node, tier)
    node.id = node.id or node.prefab
    node.tier = tier
    node.duration = ({ 60, 120, 180, 240 })[tier]
    node.scans = 0
    node.bootstrap = Defs.BOOTSTRAP[node.id] == true
    node.skill = SKILLS[node.id]
    if node.skill ~= nil then Defs.SKILL_NODES[node.skill] = node end
    node.prerequisites = {}
    for _, id in ipairs(node.requirements or {}) do
        if Defs.STATIONS[id] == nil then table.insert(node.prerequisites, id) end
    end
    local prefab = node.prefab
    if prefab == "kei_rotor_upgrade_power_reduction" then
        node.upgrade, node.cap = "power_reduction", 1
    end
    if not node.personal and not node.bootstrap and not prefab:find("^kei_rotor_") then
        if node.upgrade ~= nil then
            Defs.RECIPES[prefab] = { research_only = true }
        elseif node.merged_recipes ~= nil then
            for _, recipe in ipairs(node.merged_recipes) do
                Defs.RECIPES[recipe] = { id = node.id }
                local direct = recipe:gsub("_item$", "")
                if direct ~= recipe then Defs.RECIPES[direct] = { id = node.id } end
            end
        elseif node.prototyper_tree == nil then
            local recipe = node.recipe or prefab
            if prefab == "kei_generator_petrol" or prefab == "kei_generator_nuclear" or prefab == "kei_solar_panel"
                or prefab == "kei_turbine_reef" or prefab == "kei_electrobank_discharger_large" then
                recipe = prefab .. "_item"
            end
            node.recipe = recipe
            Defs.RECIPES[recipe] = { id = node.id }
            local direct = recipe:gsub("_item$", "")
            if direct ~= recipe then Defs.RECIPES[direct] = { id = node.id } end
        end
    end
    AddNode(node)
end

-- Register the same stage IDs for the server, client, chart, and saved jobs.
local first_tiers, extra_tiers = { 1, 3, 2, 4 }, { 2, 3, 4, 1 }
for _, base in ipairs(TECH_CHARACTER_UPGRADES) do
    local kind = base.upgrade
    local cap = kind == "slots" and Slots.GetInitialSlots() or (kind == "alice" and 1 or 0)
    local maximum = kind == "slots" and Slots.GetMaxSlots() or (kind == "alice" and Alice.GetMaxPages() or 5)
    local counts, previous = { 0, 0, 0, 0 }, nil
    -- Keep the legacy crafting entry gated even if this config offers no upgrades.
    Defs.RECIPES[base.prefab] = { research_only = true }
    for rank = 1, maximum - cap do
        local tier = kind == "armor" and math.min(rank, 4)
            or (rank <= 4 and first_tiers[rank] or extra_tiers[(rank - 5) % 4 + 1])
        counts[tier] = counts[tier] + 1
    end
    for tier, count in ipairs(counts) do
        if count > 0 then
            cap = cap + count
            local stage = { id = base.prefab .. "@" .. tier, prefab = base.prefab,
                name = base.name, description = base.description, upgrade = kind, cap = cap, count = count,
                atlas = CHARACTER_UPGRADE_ATLAS, image = base.prefab .. ".tex",
                requirements = previous and { previous } or {} }
            table.insert(Defs.CHARACTER_STAGES[tier], stage)
            previous = stage.id
        end
    end
end

for tier, level in ipairs(TECH_LEVELS) do
    local station = { id = level.building, prefab = level.building, tier = math.max(1, tier - 1),
        duration = (tier - 1) * 120, scans = (tier - 1) * 20,
        prerequisites = {}, bootstrap = tier == 1, recipe = level.building .. "_item" }
    if tier > 2 then station.prerequisites = { TECH_LEVELS[tier - 1].building } end
    AddNode(station)
    for _, node in ipairs(Defs.CHARACTER_STAGES[tier]) do Register(node, tier) end
    if tier > 1 then
        Defs.RECIPES[station.recipe] = { id = station.id }
        Defs.RECIPES[station.prefab] = { id = station.id }
    end
    for _, rows in ipairs({ level.left_rows, level.right_rows }) do
        for _, row in ipairs(rows or {}) do
            for _, node in ipairs(row) do
                Register(node, tier)
            end
        end
    end
end
return Defs
