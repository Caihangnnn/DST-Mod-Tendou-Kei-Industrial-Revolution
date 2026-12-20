-- Optional Legion 7.7.2 plantables. Resolve their plant builds only when the
-- input is available. Project only harvested materials, never picker effects.
local Register = require("kei/crops/projection_plants").Register

local function flower(kind, common, secondary, quantity, cuttingchance)
    local bush = kind .. "bush"
    local def = {
        visual = kind,
        products = { ["petals_" .. kind] = 1 },
        cycles = function() return TUNING.BERRYBUSH_CYCLES + math.random(2) end,
        duration = function(n)
            return (6 + math.random()) * TUNING.TOTAL_DAY_TIME + n * TUNING.BERRY_REGROW_INCREASE
        end,
        bonus = function()
            local roll = math.random()
            if roll < .3 then return common, 1 end
            if roll < 1 - cuttingchance then return secondary, quantity end
            return "cutted_" .. bush, 1
        end,
    }
    Register("dug_" .. bush, def)
    Register("cutted_" .. bush, def)
end

flower("rose", "petals", "twigs", 1, .05)
flower("lily", "petals", "petals", 2, .10)
flower("orchid", "petals", "cutgrass", 1, .10)
flower("nightrose", "twigs", "nightmarefuel", 1, .05)
Register("dug_monstrain", {
    visual = "monstrain",
    products = { squamousfruit = 1, monstrain_leaf = 1 },
    duration = function() return TUNING.TOTAL_DAY_TIME * 6 end,
})
