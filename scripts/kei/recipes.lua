local KEI_ROTOR_FILTER = "KEI_ROTOR"
local KEI_PROTOCOL_FILTER = "KEI_PROTOCOL"
local KEI_POWER_FILTER = "KEI_POWER"
local CombatProtocolDefs = require("kei/protocols/combat")
local LifeProtocolDefs = require("kei/protocols/life")
local GrowthRecipes = require("kei/growth_recipes")
local ROTOR_ICON = "kei_drone_zap_remote_close.tex"
local ROTOR_ATLAS = "images/inventoryimages/kei_items.xml"

AddRecipeFilter({
    name = KEI_ROTOR_FILTER,
    atlas = ROTOR_ATLAS,
    image = ROTOR_ICON,
    image_size = 64,
})
STRINGS.UI.CRAFTING_FILTERS[KEI_ROTOR_FILTER] = "无人机"

local PROTOCOL_ICON = "kei_blank_cd.tex"
local PROTOCOL_ATLAS = "images/inventoryimages/kei_items.xml"

local function GetRecipeImage(image_name)
    if image_name == nil then
        return PROTOCOL_ICON
    end
    return image_name:match("%.tex$") ~= nil
        and image_name
        or image_name .. ".tex"
end

AddRecipeFilter({
    name = KEI_PROTOCOL_FILTER,
    atlas = PROTOCOL_ATLAS,
    image = PROTOCOL_ICON,
    image_size = 64,
})
STRINGS.UI.CRAFTING_FILTERS[KEI_PROTOCOL_FILTER] = "协议"

local POWER_ICON = "kei_dev_generator.tex"
local POWER_ATLAS = "images/inventoryimages/kei_items_ir.xml"

AddRecipeFilter({
    name = KEI_POWER_FILTER,
    atlas = POWER_ATLAS,
    image = POWER_ICON,
    image_size = 64,
})
STRINGS.UI.CRAFTING_FILTERS[KEI_POWER_FILTER] = "电力"

local function image(tex)
    -- AddRecipe2 需要 atlas + image 成对传入。
    return {
        atlas = GetInventoryItemAtlas(tex),
        image = tex,
    }
end

local function kei_config(tex, extra)
    -- 未显式指定图标的配方仍回退到通用 Kei 分类图标。
    local cfg
    if type(tex) == "table" then
        -- 如果第一个参数是 table，说明传入了完整的配置
        cfg = tex
    else
        -- 否则，使用传统的 tex + extra 方式
        cfg = image(tex or "wagstaff_item_2.tex")
        if extra ~= nil then
            for k, v in pairs(extra) do
                cfg[k] = v
            end
        end
    end

    -- AddCharacterRecipe 的配置经常只包含 product/nameoverride，必须给
    -- 没有专用图标的配方补充合法的原版金块图标。
    if cfg.atlas == nil or cfg.image == nil then
        cfg.atlas = cfg.atlas or GetInventoryItemAtlas("goldnugget.tex") or "images/inventoryimages1.xml"
        cfg.image = cfg.image or "goldnugget.tex"
    end
    cfg.builder_tag = "kei"
    return cfg
end

local function experience_ingredient(recname)
    -- The private marker supplies dynamic experience costs for this recipe.
    local ingredient = Ingredient(
        CHARACTER_INGREDIENT.KEI_EXPERIENCE,
        5,
        "images/inventoryimages/kei_exp.xml",
        nil,
        "kei_exp.tex"
    )
    ingredient.kei_growth_recipe = recname
    return ingredient
end

local function fixed_experience_ingredient(amount)
    -- The marker stores the fixed cost while the ingredient remains a
    -- dedicated character-resource type.
    local ingredient = Ingredient(
        CHARACTER_INGREDIENT.KEI_EXPERIENCE,
        5,
        "images/inventoryimages/kei_exp.xml",
        nil,
        "kei_exp.tex"
    )
    ingredient.kei_experience_cost = amount
    return ingredient
end

-- 普通 Kei 配方归入冒险家（角色）栏；无人机配方只归入无人机栏。
local filters = { "CHARACTER" }
local rotor_filters = { KEI_ROTOR_FILTER }
local protocol_filters = { KEI_PROTOCOL_FILTER }
local power_filters = { KEI_POWER_FILTER }

local function AddPowerRecipe(name, ingredients, image_name, atlas)
    AddRecipe2(
        name,
        ingredients,
        TECH.NONE,
        kei_config({
            atlas = atlas or "images/inventoryimages/kei_items_ir.xml",
            image = image_name .. ".tex",
            product = name,
            nounlock = true,
        }),
        power_filters
    )
end

local Power = require("kei/power/system")
local OilWell = require("kei/power/oil_well")
local Tide = require("kei/power/tidal")

local function CanBuildDeviceAt(pt)
    if pt == nil then return false end
    local center = Power.GetDeviceTileCenter(pt)
    if center == nil or Power.IsDeviceTileOccupied(center) then return false end
    return TheWorld.Map:CanDeployAtPoint(center)
end

local function AddBuildingRecipe(prefab, ingredients, image_name, atlas, opts)
    opts = opts or {}
    local cfg = {
        atlas = atlas or "images/inventoryimages/kei_items_ir.xml",
        image = image_name .. ".tex",
        product = prefab,
        placer = prefab .. "_placer",
        nounlock = true,
    }
    if opts.wall_grid then
        cfg.build_mode = BUILDMODE.WALL
    elseif opts.water then
        cfg.build_mode = BUILDMODE.WATER
        cfg.overridecandeployrecipeatpointfn = opts.can_build
        cfg.canbuild = function(_, _, pt) return pt ~= nil and opts.can_build(pt) end
        cfg.extra_deploy_distance = TILE_SCALE
    else
        local check = opts.can_build or CanBuildDeviceAt
        cfg.overridecandeployrecipeatpointfn = check
        cfg.canbuild = function(_, _, pt) return pt ~= nil and check(pt) end
    end
    AddRecipe2(prefab, ingredients, TECH.NONE, kei_config(cfg), power_filters)
end

-- The infinite developer generator remains console-only.
AddBuildingRecipe("kei_generator_wood", { Ingredient("boards", 4), Ingredient("cutstone", 2), Ingredient("transistor", 2) }, "kei_generator_wood")
AddBuildingRecipe("kei_rabbit_wheel", { Ingredient("twigs", 4), Ingredient("log", 4), Ingredient("goldnugget", 2) },
    "kei_rabbit_wheel", "images/inventoryimages/kei_rabbit_wheel.xml")
AddBuildingRecipe("kei_oil_well", { Ingredient("cutstone", 2), Ingredient("gears", 1), Ingredient("transistor", 2) }, "kei_geyser_oil_cap", nil, {
    can_build = function(pt) return pt ~= nil and OilWell.FindSite(pt) ~= nil end,
})
AddBuildingRecipe("kei_data_miner", { Ingredient("cutstone", 3), Ingredient("gears", 2), Ingredient("transistor", 3) }, "kei_data_miner", "images/inventoryimages/kei_data_miner.xml")
AddBuildingRecipe("kei_battery_synth", { Ingredient("cutstone", 2), Ingredient("transistor", 2), Ingredient("goldnugget", 2) },
    "kei_battery_synth", "images/inventoryimages/kei_battery_synth.xml")
AddBuildingRecipe("kei_disc_press", { Ingredient("gears", 2), Ingredient("transistor", 4), Ingredient("moonglass", 4) },
    "kei_disc_press", "images/inventoryimages/kei_disc_press.xml")
AddPowerRecipe("kei_electrobank", { Ingredient("goldnugget", 2), Ingredient("transistor", 1) }, "kei_electrobank")
AddBuildingRecipe("kei_electrobank_charger_small", { Ingredient("goldnugget", 2), Ingredient("transistor", 2) }, "kei_electrobank_charger_small", "images/inventoryimages/kei_electrobank_charger_small.xml")
AddBuildingRecipe("kei_research_center", { Ingredient("boards", 4), Ingredient("cutstone", 4), Ingredient("goldnugget", 2) }, "kei_research_center")
AddBuildingRecipe("kei_research_center2", { Ingredient("boards", 6), Ingredient("cutstone", 4), Ingredient("transistor", 3) }, "kei_research_center2")
AddBuildingRecipe("kei_material_research_centre", { Ingredient("cutstone", 8), Ingredient("transistor", 6), Ingredient("thulecite", 4) }, "kei_material_research_centre")
AddPowerRecipe("kei_utilities_electric_item", { Ingredient("twigs", 2), Ingredient("transistor", 1) }, "kei_utilities_electric")
AddPowerRecipe("kei_utilities_electric_conduct_item", { Ingredient("goldnugget", 1), Ingredient("transistor", 1) }, "kei_utilities_electric_conduct")
AddPowerRecipe("kei_utilities_electric_conduct_hiwatt_item", { Ingredient("goldnugget", 2), Ingredient("transistor", 2) }, "kei_utilities_electric_conduct_hiwatt")
AddPowerRecipe("kei_logic_wires_item", { Ingredient("twigs", 2), Ingredient("transistor", 1) }, "kei_logic_wires")
AddBuildingRecipe("kei_research_space", { Ingredient("boards", 6), Ingredient("transistor", 4), Ingredient("moonrocknugget", 4) }, "kei_research_space")
AddBuildingRecipe("kei_smartbattery", { Ingredient("goldnugget", 4), Ingredient("transistor", 2) },
    "kei_smartbattery", "images/inventoryimages/kei_smartbattery.xml")
AddBuildingRecipe("kei_largebattery", { Ingredient("goldnugget", 8), Ingredient("transistor", 4), Ingredient("cutstone", 4) },
    "kei_largebattery", "images/inventoryimages/kei_largebattery.xml")
AddBuildingRecipe("kei_solar_panel", { Ingredient("goldnugget", 4), Ingredient("transistor", 4), Ingredient("moonglass", 6) }, "kei_solar_panel", "images/inventoryimages/kei_solar_panel.xml")
AddBuildingRecipe("kei_star_gate", { Ingredient("cutstone", 4), Ingredient("transistor", 4), Ingredient("moonrocknugget", 6) },
    "kei_star_gate", "images/inventoryimages/kei_star_gate.xml")
AddBuildingRecipe("kei_star_forge", { Ingredient("gears", 2), Ingredient("transistor", 5), Ingredient("moonglass", 6) },
    "kei_star_forge", "images/inventoryimages/kei_star_forge.xml")
AddBuildingRecipe("kei_sky_field", { Ingredient("cutstone", 4), Ingredient("transistor", 4), Ingredient("moonglass", 6) },
    "kei_sky_field", "images/inventoryimages/kei_sky_field.xml")
AddBuildingRecipe("kei_pulse_tower", { Ingredient("cutstone", 4), Ingredient("goldnugget", 4), Ingredient("transistor", 3) },
    "kei_pulse_tower", "images/inventoryimages/kei_pulse_tower.xml")
AddBuildingRecipe("kei_wind_turbine", { Ingredient("cutstone", 4), Ingredient("gears", 2), Ingredient("transistor", 3) },
    "kei_wind_turbine", "images/inventoryimages/kei_wind_turbine.xml")
AddBuildingRecipe("kei_turbine_reef", { Ingredient("driftwood_log", 4), Ingredient("gears", 2), Ingredient("transistor", 3) }, "kei_turbine_reef", "images/inventoryimages/kei_turbine_reef.xml", {
    water = true,
    can_build = function(pt) return pt ~= nil and Tide.FindSite(pt) ~= nil end,
})
AddBuildingRecipe("kei_generator_petrol", { Ingredient("cutstone", 4), Ingredient("gears", 2), Ingredient("transistor", 2) }, "kei_generator_petrol")
AddBuildingRecipe("kei_generator_nuclear", { Ingredient("cutstone", 8), Ingredient("transistor", 6), Ingredient("moonrocknugget", 8) }, "kei_generator_nuclear")
AddBuildingRecipe("kei_electrobank_discharger_large", { Ingredient("cutstone", 4), Ingredient("transistor", 3) }, "kei_electrobank_discharger_large", "images/inventoryimages/kei_electrobank_discharger_large.xml")
AddBuildingRecipe("kei_logic_not", { Ingredient("transistor", 1), Ingredient("goldnugget", 1) },
    "kei_logic_not", "images/inventoryimages/kei_logic_not.xml", { wall_grid = true })
AddBuildingRecipe("kei_logic_filter", { Ingredient("transistor", 1), Ingredient("goldnugget", 1) },
    "kei_logic_filter", "images/inventoryimages/kei_logic_filter.xml", { wall_grid = true })
AddBuildingRecipe("kei_logic_buffer", { Ingredient("transistor", 1), Ingredient("goldnugget", 1) },
    "kei_logic_buffer", "images/inventoryimages/kei_logic_buffer.xml", { wall_grid = true })
local sensor_atlas = "images/inventoryimages/kei_sensors.xml"
AddBuildingRecipe("kei_sensor_light", { Ingredient("transistor", 1), Ingredient("lightbulb", 2) }, "kei_sensor_light", sensor_atlas, { wall_grid = true })
AddBuildingRecipe("kei_sensor_time", { Ingredient("transistor", 1), Ingredient("gears", 1) }, "kei_sensor_time", sensor_atlas, { wall_grid = true })
AddBuildingRecipe("kei_sensor_cycle", { Ingredient("transistor", 1), Ingredient("goldnugget", 1), Ingredient("lightbulb", 1) }, "kei_sensor_cycle", "images/inventoryimages/kei_sensor_cycle.xml", { wall_grid = true })
AddBuildingRecipe("kei_sensor_temperature", { Ingredient("transistor", 1), Ingredient("redgem", 1) }, "kei_sensor_temperature", sensor_atlas, { wall_grid = true })

RegisterInventoryItemAtlas("images/inventoryimages/kei_items_ir.xml", "kei_floorlamp_bristle_blossom.tex")
AddBuildingRecipe("kei_floorlamp_bristle_blossom", { Ingredient("twigs", 2), Ingredient("transistor", 1), Ingredient("lightbulb", 1) }, "kei_floorlamp_bristle_blossom", nil, { wall_grid = true })
RegisterInventoryItemAtlas("images/inventoryimages/kei_space_heater.xml", "kei_space_heater.tex")
AddBuildingRecipe("kei_space_heater", { Ingredient("cutstone", 2), Ingredient("transistor", 2), Ingredient("charcoal", 2) }, "kei_space_heater", "images/inventoryimages/kei_space_heater.xml")
RegisterInventoryItemAtlas("images/inventoryimages/kei_fanice.xml", "kei_fanice.tex")
AddBuildingRecipe("kei_fanice", { Ingredient("cutstone", 2), Ingredient("transistor", 2), Ingredient("ice", 4) }, "kei_fanice", "images/inventoryimages/kei_fanice.xml")
RegisterInventoryItemAtlas("images/inventoryimages/kei_items_ir.xml", "kei_sun_lamp.tex")
AddBuildingRecipe("kei_sun_lamp", { Ingredient("cutstone", 2), Ingredient("transistor", 2), Ingredient("lightbulb", 4) }, "kei_sun_lamp")
RegisterInventoryItemAtlas("images/inventoryimages/kei_items_ir.xml", "kei_genetic_analysis_station.tex")
AddRecipe2(
    "kei_genetic_analysis_station",
    { Ingredient("boards", 4), Ingredient("cutstone", 2), Ingredient("transistor", 2) },
    TECH.NONE,
    kei_config({
        placer = "kei_genetic_analysis_station_placer",
        atlas = "images/inventoryimages/kei_items_ir.xml",
        image = "kei_genetic_analysis_station.tex",
        nounlock = true,
    }),
    power_filters
)

local projector_atlas = "images/inventoryimages/kei_plant_projector.xml"
RegisterInventoryItemAtlas(projector_atlas, "kei_plant_projector.tex")
AddRecipe2("kei_plant_projector",
    { Ingredient("boards", 3), Ingredient("transistor", 2), Ingredient("purplegem", 1) },
    TECH.NONE, kei_config({
        placer = "kei_plant_projector_placer", atlas = projector_atlas,
        image = "kei_plant_projector.tex", nounlock = true,
    }), power_filters)

local function AddLureRecipe(prefab, material)
    local atlas = "images/inventoryimages/kei_holo_lures.xml"
    RegisterInventoryItemAtlas(atlas, prefab .. ".tex")
    AddRecipe2(prefab,
        { Ingredient("cutstone", 2), Ingredient("transistor", 1), Ingredient(material, 2) },
        TECH.NONE, kei_config({
            placer = prefab .. "_placer", min_spacing = 2, nounlock = true,
            atlas = atlas, image = prefab .. ".tex",
        }), power_filters)
end
AddLureRecipe("kei_salt_lure", "nitre")
AddLureRecipe("kei_meat_lure", "houndstooth")

local turret_atlas = "images/inventoryimages/kei_em_turret.xml"
RegisterInventoryItemAtlas(turret_atlas, "kei_em_turret.tex")
AddRecipe2("kei_em_turret",
    { Ingredient("cutstone", 4), Ingredient("transistor", 3), Ingredient("gears", 2) },
    TECH.NONE, kei_config({
        placer = "kei_em_turret_placer", min_spacing = 3, nounlock = true,
        atlas = turret_atlas, image = "kei_em_turret.tex",
    }), power_filters)

local meteor_atlas = "images/inventoryimages/kei_meteor_cannon.xml"
RegisterInventoryItemAtlas(meteor_atlas, "kei_meteor_cannon.tex")
AddRecipe2("kei_meteor_cannon",
    { Ingredient("cutstone", 4), Ingredient("transistor", 3), Ingredient("gears", 2), Ingredient("moonrocknugget", 4) },
    TECH.NONE, kei_config({
        placer = "kei_meteor_cannon_placer", min_spacing = 3, nounlock = true,
        atlas = meteor_atlas, image = "kei_meteor_cannon.tex",
    }), power_filters)

local OreSite = require("kei/ore/site")
local ore_atlas = "images/inventoryimages/kei_ores.xml"
RegisterInventoryItemAtlas(ore_atlas, "kei_ore_reconstructor.tex")
RegisterInventoryItemAtlas(ore_atlas, "kei_ore_scanner.tex")
RegisterInventoryItemAtlas(ore_atlas, "kei_ore_scanner_loaded.tex")
AddRecipe2("kei_ore_reconstructor",
    { Ingredient("cutstone", 3), Ingredient("transistor", 2), Ingredient("purplegem", 1) },
    TECH.NONE, kei_config({
        placer = "kei_ore_reconstructor_placer", atlas = ore_atlas,
        min_spacing = OreSite.RADIUS * 2,
        overridecandeployrecipeatpointfn = OreSite.CanBuild,
        -- Check the whole pad again after the walk to the build site.
        canbuild = function(_, _, pt) return pt ~= nil and OreSite.CanBuild(pt) end,
        image = "kei_ore_reconstructor.tex", nounlock = true,
    }), power_filters)
AddRecipe2("kei_ore_scanner",
    { Ingredient("flint", 2), Ingredient("goldnugget", 1), Ingredient("transistor", 1) },
    TECH.NONE, kei_config({
        atlas = ore_atlas, image = "kei_ore_scanner.tex", nounlock = true,
    }), power_filters)

-- 空白 CD 和可直接制作的协议 CD 统一放在协议栏。
AddRecipe2(
    "kei_blank_cd",
    { fixed_experience_ingredient(1000) },
    TECH.NONE,
    kei_config({
        atlas = "images/inventoryimages/kei_items.xml",
        image = "kei_blank_cd.tex",
    }),
    protocol_filters
)

local function IsDirectlyCraftableProtocol(def)
    return def ~= nil
        and def.prefab ~= nil
        and def.category == "beast"
        and def.tier == "basic"
end

-- 初级巨兽协议使用对应战利品和 1 个空白 CD 制作。
-- 材料以协议 ID 维护，避免把配方名和材料名耦合在一起。
local BASIC_BEAST_PROTOCOL_INGREDIENTS = {
    deerclops_basic = {
        { prefab = "deerclops_eyeball", amount = 1 },
    },
    bearger_basic = {
        { prefab = "bearger_fur", amount = 1 },
    },
    moose_basic = {
        { prefab = "goose_feather", amount = 6 },
    },
    antlion_basic = {
        { prefab = "townportaltalisman", amount = 10 },
    },
    eyeofterror_basic = {
        { prefab = "eyemaskhat", amount = 1 },
    },
    daywalker_basic = {
        { prefab = "dreadstonehat", amount = 1 },
        { prefab = "armordreadstone", amount = 1 },
    },
    daywalker2_basic = {
        { prefab = "wagpunkbits_kit", amount = 1 },
        { prefab = "scraphat", amount = 1 },
    },
    lordfruitfly_basic = {
        { prefab = "fruitflyfruit", amount = 1 },
    },
    minotaur_basic = {
        { prefab = "minotaurhorn", amount = 1 },
    },
    vault_pillar_guard_basic = {
        { prefab = "vault_pillar_guard_piece_1", amount = 1 },
        { prefab = "vault_pillar_guard_piece_2", amount = 1 },
        { prefab = "vault_pillar_guard_piece_3", amount = 1 },
    },
    dragonfly_basic = {
        { prefab = "dragon_scales", amount = 2 },
    },
    malbatross_basic = {
        { prefab = "malbatross_beak", amount = 1 },
    },
    klaus_basic = {
        { prefab = "klaussackkey", amount = 1 },
    },
    toadstool_basic = {
        { prefab = "shroom_skin", amount = 3 },
    },
    beequeen_basic = {
        { prefab = "hivehat", amount = 1 },
        { prefab = "royal_jelly", amount = 2 },
    },
    stalker_atrium_basic = {
        { prefab = "skeletonhat", amount = 1 },
        { prefab = "armorskeleton", amount = 1 },
    },
    alterguardian_basic = {
        { prefab = "alterguardianhat", amount = 1 },
    },
}

local function GetProtocolIngredients(def)
    local ingredients = BASIC_BEAST_PROTOCOL_INGREDIENTS[def.protocol]
    if def.category == "beast" and def.tier == "basic" then
        assert(ingredients ~= nil, "Missing ingredients for basic beast protocol: " .. tostring(def.protocol))
    end
    if ingredients == nil then
        return { Ingredient("goldnugget", 1) }
    end

    local recipe_ingredients = {
        Ingredient("kei_blank_cd", 1, PROTOCOL_ATLAS, nil, PROTOCOL_ICON),
    }
    for _, ingredient in ipairs(ingredients) do
        table.insert(recipe_ingredients, Ingredient(ingredient.prefab, ingredient.amount))
    end
    return recipe_ingredients
end

-- 使用协议定义自动生成初级巨兽配方，新增初级巨兽协议时无需重复维护配方列表。
for _, def in ipairs(CombatProtocolDefs.COMBAT_PROTOCOL_LIST) do
    if IsDirectlyCraftableProtocol(def) then
        local recipe_name = def.prefab
        local visual = CombatProtocolDefs.GetProtocolVisual(def.protocol)
        STRINGS.RECIPE_DESC[string.upper(recipe_name)] = "使用指定材料和 1 个空白 CD 制作该协议 CD。"
        AddRecipe2(
            recipe_name,
            GetProtocolIngredients(def),
            TECH.NONE,
            kei_config({
                atlas = visual ~= nil and visual.atlas or PROTOCOL_ATLAS,
                image = GetRecipeImage(visual ~= nil and visual.image or nil),
                product = def.prefab,
            }),
            protocol_filters
        )
    end
end

-- 数据记录仪部署包：部署后创建场景中的记录仪结构，并支持收回。
AddRecipe2(
    "kei_data_recorder_item",
    { Ingredient("transistor", 2), Ingredient("gears", 1) },
    TECH.NONE,
    kei_config({
        atlas = "images/inventoryimages/kei_items.xml",
        image = "kei_data_recorder_item.tex",
    }),
    filters
)

-- 修理工具：恢复机体完整度，一次配方给多份便于测试。
AddRecipe2(
    "kei_repair_tool",
    { Ingredient("gears", 1), Ingredient("transistor", 1), Ingredient("butter", 1) },
    TECH.NONE,
    kei_config({
        atlas = "images/inventoryimages/kei_items.xml",
        image = "kei_repair_tool.tex",
        numtogive = 3,
    }),
    filters
)

-- 装备解析工具：把装备属性转换为解析协议 CD。
AddRecipe2(
    "kei_analysis_tool",
    { fixed_experience_ingredient(1000) },
    TECH.NONE,
    kei_config({
        atlas = "images/inventoryimages/kei_items.xml",
        image = "kei_analysis_tool.tex",
    }),
    filters
)

-- Life protocol CDs unlocked by Hermit Crab friendship.
AddRecipe2(
    "kei_life_cd_durability_restore",
    {
        Ingredient("sewing_kit", 1),
        Ingredient("silk", 6),
        Ingredient("greenamulet", 1),
    },
    TECH.NONE,
    kei_config({
        atlas = LifeProtocolDefs.ICON_ATLAS,
        image = "kei_life_cd_durability_restore.tex",
        product = "kei_life_cd_durability_restore",
        nounlock = true,
    }),
    filters
)

AddRecipe2(
    "kei_life_cd_map_teleport",
    {
        Ingredient("telestaff", 1),
        Ingredient("orangestaff", 1),
    },
    TECH.NONE,
    kei_config({
        atlas = LifeProtocolDefs.ICON_ATLAS,
        image = "kei_life_cd_map_teleport.tex",
        product = "kei_life_cd_map_teleport",
        nounlock = true,
    }),
    filters
)

-- Rotor surveyor controller recipe.
AddRecipe2(
    "kei_rotor_surveyor",
    { fixed_experience_ingredient(100) },
    TECH.NONE,
    kei_config({
        atlas = ROTOR_ATLAS,
        image = ROTOR_ICON,
        product = "kei_rotor_survey_controller",
        nameoverride = "kei_rotor_survey_controller",
    }),
    rotor_filters
)

-- 协议预设盒：保存一组协议 CD，并可与当前已解锁协议槽一键交换。
AddRecipe2(
    "kei_protocol_binder",
    { Ingredient("boards", 2), Ingredient("transistor", 2) },
    TECH.NONE,
    kei_config({
        atlas = "images/inventoryimages/kei_protocol_binder.xml",
        image = "kei_protocol_binder.tex",
    }),
    filters
)

-- Installing a life protocol exposes its spell under the same name and cover.
local function AddLifeSpellRecipe(protocol, cost)
    local def = LifeProtocolDefs.LIFE_PROTOCOLS[protocol]
    AddRecipe2(
        def.spell_recipe,
        { fixed_experience_ingredient(cost) },
        TECH.LOST,
        kei_config({
            atlas = LifeProtocolDefs.ICON_ATLAS,
            image = def.prefab .. ".tex",
            product = def.spell_recipe,
            nounlock = true,
        }),
        filters
    )
end

AddLifeSpellRecipe("fish_call", TUNING.KEI_LIFE_FISH_CALL_EXPERIENCE_COST or 50)
AddLifeSpellRecipe("fullmoon_recipe", TUNING.KEI_LIFE_FULLMOON_EXPERIENCE_COST or 100)
AddLifeSpellRecipe("newmoon_recipe", TUNING.KEI_LIFE_NEWMOON_EXPERIENCE_COST or 100)
AddLifeSpellRecipe("ripen", TUNING.KEI_LIFE_RIPEN_EXPERIENCE_COST or 50)
AddLifeSpellRecipe("weather", TUNING.KEI_LIFE_WEATHER_EXPERIENCE_COST or 50)
-- 凯伊单独制作便携发电机。
AddCharacterRecipe(
    "kei_portable_generator",
    { Ingredient("rope", 2), Ingredient("boards", 2), Ingredient("transistor", 2) },
    TECH.NONE,
    kei_config({
        atlas = "images/inventoryimages/kei_portable_generators.xml",
        image = "kei_portable_generator.tex",
        product = "kei_portable_generator_item",
    }),
    filters
)

-- Growth recipes consume the current full experience value.
AddRecipe2(
    GrowthRecipes.SLOT_UNLOCK_RECIPE,
    { experience_ingredient(GrowthRecipes.SLOT_UNLOCK_RECIPE) },
    TECH.NONE,
    kei_config({
        atlas = "images/inventoryimages/kei_protocol_slot_states.xml",
        image = "kei_protocol_slot_openable.tex",
        product = GrowthRecipes.SLOT_UNLOCK_RECIPE,
        nounlock = true,
        canbuild = GrowthRecipes.CanBuildSlotUnlock,
    }),
    filters
)

AddRecipe2(
    GrowthRecipes.DEEP_IMPLANT_RECIPE,
    { experience_ingredient(GrowthRecipes.DEEP_IMPLANT_RECIPE) },
    TECH.NONE,
    kei_config({
        atlas = "images/inventoryimages/kei_implant.xml",
        image = "kei_implant.tex",
        product = GrowthRecipes.DEEP_IMPLANT_RECIPE,
        nounlock = true,
        canbuild = GrowthRecipes.CanBuildDeepImplant,
    }),
    filters
)

AddRecipe2(
    GrowthRecipes.POTENTIAL_RECIPE,
    { experience_ingredient(GrowthRecipes.POTENTIAL_RECIPE) },
    TECH.NONE,
    kei_config({
        atlas = "images/inventoryimages/kei_potential.xml",
        image = "kei_potential.tex",
        product = GrowthRecipes.POTENTIAL_RECIPE,
        nounlock = true,
        canbuild = GrowthRecipes.CanBuildPotential,
    }),
    filters
)

AddRecipe2(
    GrowthRecipes.MINI_ALICE_PAGE_RECIPE,
    { experience_ingredient(GrowthRecipes.MINI_ALICE_PAGE_RECIPE) },
    TECH.NONE,
    kei_config({
        atlas = "images/inventoryimages/kei_alice_slot.xml",
        image = "kei_alice_slot.tex",
        product = GrowthRecipes.MINI_ALICE_PAGE_RECIPE,
        nounlock = true,
        canbuild = GrowthRecipes.CanBuildMiniAlicePage,
        getlimitedrecipecount = GrowthRecipes.GetMiniAlicePageRecipeCount,
    }),
    filters
)

AddRecipe2(
    GrowthRecipes.ANALYSIS_ARMOR_UPGRADE_RECIPE,
    { experience_ingredient(GrowthRecipes.ANALYSIS_ARMOR_UPGRADE_RECIPE) },
    TECH.NONE,
    kei_config({
        atlas = "images/inventoryimages/kei_items.xml",
        image = "kei_analysis_cd.tex",
        product = GrowthRecipes.ANALYSIS_ARMOR_UPGRADE_RECIPE,
        nounlock = true,
        canbuild = GrowthRecipes.CanBuildAnalysisArmorUpgrade,
        getlimitedrecipecount = GrowthRecipes.GetAnalysisArmorUpgradeRecipeCount,
    }),
    filters
)

-- 无用 CD 回收：不消耗经验或其他材料，直接回收第一格协议槽中的
-- 支持类型 CD，并按协议类别返还当前经验。
AddRecipe2(
    GrowthRecipes.PROTOCOL_CD_RECYCLE_RECIPE,
    { fixed_experience_ingredient(0) },
    TECH.NONE,
    kei_config({
        atlas = PROTOCOL_ATLAS,
        image = PROTOCOL_ICON,
        product = GrowthRecipes.PROTOCOL_CD_RECYCLE_RECIPE,
        nounlock = true,
        canbuild = GrowthRecipes.CanBuildProtocolCDRecycle,
    }),
    filters
)
