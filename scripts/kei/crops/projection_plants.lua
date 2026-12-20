-- Plant definitions are shared by the container replica and the server. Resolve
-- prefab availability at use time, after all mods have registered their prefabs.
local Plants = {}
local definitions = {}
-- A planted cutting may use a different bank from the item in the slot.
-- Keep the public visual names usable as presets for other mods.
local visuals = {
    grass = { bank = "grass", build = "grass1" },
    sapling = { bank = "sapling", anim = "sway" },
    moon = { bank = "sapling_moon", anim = "sway" },
    berry = { bank = "berrybush", berries = true },
    berry2 = { bank = "berrybush2", berries = true },
    juicy = { bank = "berrybush_juicy", berries = true },
    thorn = { bank = "marsh_bush" },
    reeds = { bank = "grass", build = "reeds_monkeytails" },
    banana = { bank = "bananabush", anim = { "idle_small", "idle_medium", "idle_big" } },
    stone = { bank = "rock_avocado", build = "rock_avocado_build", anim = { "idle1", "idle2", "idle3" } },
    monstrain = { bank = "monstrain", fruit = "fruit", scale = 1.4 },
}
visuals.sprout = visuals.sapling
for _, kind in ipairs({ "rose", "lily", "orchid", "nightrose" }) do
    visuals[kind] = { bank = "berrybush2", build = kind .. "bush", berries = true, twofaced = true }
end
local automatic = {}

local function positive(n)
    return type(n) == "number" and n > 0 and n < math.huge
end

function Plants.Register(input, def)
    assert(type(input) == "string" and input ~= "" and type(def) == "table", "Invalid projection plant")
    assert(type(def.products) == "table" and next(def.products), "Missing projection products")
    for name, amount in pairs(def.products) do
        assert(type(name) == "string" and positive(amount) and amount == math.floor(amount), "Invalid projection yield")
    end
    assert(positive(def.duration) or type(def.duration) == "function", "Missing projection duration")
    assert(def.visual == nil or visuals[def.visual] or type(def.visual) == "table", "Unknown projection visual")
    if type(def.visual) == "table" then
        local v = def.visual
        assert(v.bank == nil or type(v.bank) == "string", "Invalid projection bank")
        assert(v.build == nil or type(v.build) == "string", "Invalid projection build")
        assert(v.scale == nil or positive(v.scale), "Invalid projection scale")
        assert(v.fruit == nil or type(v.fruit) == "string", "Invalid projection fruit")
        assert(v.anim == nil or type(v.anim) == "string" or (type(v.anim) == "table" and
            type(v.anim[1]) == "string" and type(v.anim[2]) == "string" and type(v.anim[3]) == "string"),
            "Invalid projection animation")
    end
    assert(def.spacing == nil or positive(def.spacing), "Invalid projection spacing")
    assert(def.cycles == nil or type(def.cycles) == "function", "Invalid cycle counter")
    assert(def.bonus == nil or type(def.bonus) == "function", "Invalid bonus callback")
    definitions[input] = def
end

function Plants.Get(input)
    local def = definitions[input]
    if def and Prefabs[input] then
        for name in pairs(def.products) do
            if not Prefabs[name] then return end
        end
        return def
    end
end

function Plants.Visual(input)
    local def = definitions[input]
    local visual = def and def.visual
    return visuals[visual] or visual or automatic
end

function Plants.Spacing(item, def)
    local deployable = item.components.deployable
    local radius = deployable and deployable:DeploySpacingRadius()
    return positive(radius) and radius or def.spacing or DEPLOYSPACING_RADIUS[DEPLOYSPACING.DEFAULT]
end

function Plants.Duration(def, harvests)
    local seconds = def.duration
    if type(seconds) == "function" then seconds = seconds(harvests) end
    if not positive(seconds) then return end
    return math.max(3 * FRAMES, def.spring == false and seconds or SpringGrowthMod(seconds))
end

function Plants.Harvest(def, count)
    local result = {}
    for name, amount in pairs(def.products) do result[name] = amount * count end
    if def.bonus then
        for i = 1, count do
            local name, amount = def.bonus()
            amount = amount or 1
            if name and Prefabs[name] and positive(amount) and amount == math.floor(amount) then
                result[name] = (result[name] or 0) + amount
            end
        end
    end
    return result
end

local function simple(input, visual, product, tuning)
    Plants.Register(input, {
        visual = visual, products = { [product] = 1 },
        duration = function() return TUNING[tuning] end,
    })
end

simple("dug_grass", "grass", "cutgrass", "GRASS_REGROW_TIME")
simple("dug_sapling", "sapling", "twigs", "SAPLING_REGROW_TIME")
simple("dug_sapling_moon", "moon", "twigs", "SAPLING_REGROW_TIME")
simple("dug_marsh_bush", "thorn", "twigs", "MARSHBUSH_REGROW_TIME")
simple("dug_monkeytail", "reeds", "cutreeds", "REEDS_REGROW_TIME")

-- A projected bush starts a fresh set of picking cycles instead of going barren.
local function berry(input, visual, juicy)
    local prefix = juicy and "BERRY_JUICY_" or "BERRY_"
    Plants.Register(input, {
        visual = visual, products = juicy and { berries_juicy = 3 } or { berries = 1 },
        cycles = function()
            return (juicy and TUNING.BERRYBUSH_JUICY_CYCLES or TUNING.BERRYBUSH_CYCLES) + math.random(2)
        end,
        duration = function(n)
            return TUNING[prefix .. "REGROW_TIME"] + n * TUNING[prefix .. "REGROW_INCREASE"]
                + math.random() * TUNING[prefix .. "REGROW_VARIANCE"]
        end,
    })
end
berry("dug_berrybush", "berry")
berry("dug_berrybush2", "berry2")
berry("dug_berrybush_juicy", "juicy", true)

Plants.Register("dug_bananabush", {
    visual = "banana", products = { cave_banana = 1 },
    duration = function() return 3 * TUNING.TOTAL_DAY_TIME end,
})
Plants.Register("dug_rock_avocado_bush", {
    visual = "stone", products = { rock_avocado_fruit = 3 },
    duration = function()
        local regrow = TUNING.ROCK_FRUIT_REGROW
        return GetRandomWithVariance(regrow.EMPTY.BASE, regrow.EMPTY.VAR)
            + GetRandomWithVariance(regrow.PREPICK.BASE, regrow.PREPICK.VAR)
    end,
})

return Plants
