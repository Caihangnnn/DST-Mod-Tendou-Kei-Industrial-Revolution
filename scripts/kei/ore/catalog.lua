-- A sample is a catalogue key, never an entity save record or a loot table.
-- Only registered, mineable world objects may be used as a source.
local Ore = { POWER = 1600 }
local samples, sources = {}, {}

local function Define(id, prefab, name, bank, build, anim)
    local def = { id = id, prefab = prefab, name = name, bank = bank, build = build or bank, anim = anim or "full" }
    samples[id] = def
    return def
end

function Ore.Register(prefab, data)
    assert(type(prefab) == "string" and prefab:match("^[%w_]+$") and type(data) == "table", "Invalid ore registration")
    for _, key in ipairs({ "name", "bank", "build", "anim" }) do
        assert((data[key] == nil and key ~= "name") or (type(data[key]) == "string" and data[key] ~= ""), "Invalid ore " .. key)
    end
    assert(not samples[prefab] and not sources[prefab], "Ore already registered: " .. prefab)
    sources[prefab] = Define(prefab, prefab, data.name, data.bank or prefab, data.build, data.anim)
end

function Ore.Get(id)
    local def = samples[id]
    if def and Prefabs[def.prefab] then return def end
end

function Ore.CanScan(inst)
    return inst and inst:IsValid() and sources[inst.prefab] ~= nil
        and inst:HasTag("MINE_workable") and not inst:HasTag("INLIMBO") and not inst:HasTag("NOCLICK")
end

function Ore.Mineable(inst)
    local work = inst and inst:IsValid() and inst.components.workable
    return work and work:GetWorkAction() == ACTIONS.MINE and work:CanBeWorked()
end

function Ore.Sample(inst)
    if not Ore.CanScan(inst) or not Ore.Mineable(inst) then return end
    local source = sources[inst.prefab]
    return type(source) == "table" and source or source(inst)
end

Ore.Register("rock1", { name = "硝石岩", bank = "rock" })
Ore.Register("rock2", { name = "含金岩" })
Ore.Register("rock_moon", { name = "月岩", bank = "rock5", build = "rock7" })
Ore.Register("marblepillar", { name = "大理石柱", bank = "marble_pillar" })
Ore.Register("rock_ice", { name = "迷你冰川", bank = "ice_boulder" })

-- Preserve the original deposit size and its own drops, even when a
-- partly mined large rock currently happens to be showing its low frame.
local function Sized(suffix, anim, label)
    Ore.Register("rock_flintless" .. suffix, { name = label .. "纯石岩", bank = "rock_flintless", anim = anim })
    Ore.Register("rubble" .. suffix, { name = label .. "遗迹碎石", bank = "rubble", build = "ruins_rubble", anim = anim })
    Ore.Register("stalagmite" .. suffix, { name = label .. "石笋", bank = "rock_stalagmite", anim = anim })
    local prefab = "stalagmite_tall" .. suffix
    local shapes = {}
    for i = 1, 2 do
        local def = Define(prefab .. ":" .. i, prefab, label .. "高石笋", "rock_stalagmite_tall", nil, anim .. "_" .. i)
        def.side = "_" .. i
        shapes[def.side] = def
    end
    sources[prefab] = function(inst) return shapes[inst.type] or shapes._1 end
end
Sized("", "full", "")
Sized("_med", "med", "中型")
Sized("_low", "low", "小型")
sources.stalagmite_full = sources.stalagmite
sources.stalagmite_tall_full = sources.stalagmite_tall

local glass, marble, stone, shrub = {}, {}, {}, {}
for i = 1, 4 do
    local bank = "moonglass_rock" .. (i == 1 and "" or tostring(i))
    glass[i] = Define("moonglass_rock:" .. i, "moonglass_rock", "月亮玻璃", bank)
    glass[i].glass = i
    local tree = "marbletree_" .. i
    marble[i] = Define(tree, tree, "大理石树", "marble_trees", nil, "full_" .. i)
    sources[tree] = marble[i]
end
sources.moonglass_rock = function(inst) return glass[inst.rock_type] or glass[1] end
sources.marbletree = function(inst) return marble[inst.animnumber] or marble[1] end
for i, suffix in ipairs({ "short", "med", "tall", "old" }) do
    local name = "rock_petrified_tree_" .. suffix
    local bank = i == 2 and "petrified_tree" or "petrified_tree_" .. suffix
    stone[i] = Define(name, name, "石化树", bank)
    sources[name] = stone[i]
end
sources.rock_petrified_tree = function(inst) return stone[inst.treeSize] or stone[2] end

for stage, size in ipairs({ "short", "normal", "tall" }) do
    local prefab = "marbleshrub_" .. size
    shrub[stage] = {}
    for i = 1, 3 do
        local def = Define(prefab .. ":" .. i, prefab, "大理石灌木", "marbleshrub", nil, "idle_" .. size)
        def.shape = i
        shrub[stage][i] = def
    end
end
sources.marbleshrub = function(inst)
    local row = shrub[inst.components.growable.stage] or shrub[1]
    return row[inst.shapenumber] or row[1]
end
for _, size in ipairs({ "short", "normal", "tall" }) do
    sources["marbleshrub_" .. size] = sources.marbleshrub
end

-- The statues are the mineable prefabs, never their ruin respawners.
-- Each gem uses the vanilla symbol name and is restored by the statue itself.
local GEM_NAMES = {
    greengem = "绿", redgem = "红", bluegem = "蓝",
    yellowgem = "黄", orangegem = "橙", purplegem = "紫",
}
local function RuinsStatue(prefab, name, bank)
    Ore.Register(prefab .. "_nogem", { name = name .. "（无宝石）", bank = bank, anim = "idle_full" })
    local gems = {}
    for gem, colour in pairs(GEM_NAMES) do
        local def = Define(prefab .. ":" .. gem, prefab, name .. "（" .. colour .. "宝石）", bank, nil, "idle_full")
        def.gem = gem
        gems[gem] = def
    end
    sources[prefab] = function(inst) return gems[inst.gemmed] end
end
RuinsStatue("ruins_statue_head", "远古头像", "statue_ruins_small")
RuinsStatue("ruins_statue_mage", "远古法师像", "statue_ruins")

local archive = {}
for i = 1, 4 do
    archive[i] = Define("archive_moon_statue:" .. i, "archive_moon_statue", "档案馆月亮雕像 " .. i,
        "archive_moon_statue", nil, "idle_full_" .. i)
    archive[i].statue = i
end
sources.archive_moon_statue = function(inst) return archive[inst.anim] end

-- A sample can travel between caves and the surface in the scanner.
function Ore.Dependencies()
    local prefabs, seen = { "collapse_small", "kei_ore_scan_fx" }, {}
    for _, def in pairs(samples) do
        if not seen[def.prefab] then
            seen[def.prefab] = true
            table.insert(prefabs, def.prefab)
        end
    end
    table.sort(prefabs)
    return prefabs
end

-- Native prefabs own mining, pickaxe wear, chance loot and other mods' hooks.
function Ore.Create(def, pt)
    local rock = SpawnPrefab(def.prefab)
    if not rock then return end
    rock.Transform:SetPosition(pt:Get())
    if def.gem then
        rock:OnLoad({ gem = def.gem })
    elseif def.statue then
        rock:OnLoadPostPass({}, { anim = def.statue })
    elseif def.glass then
        rock:OnLoad({ rock_type = def.glass })
    elseif def.side then
        rock.type = def.side
        rock.AnimState:PlayAnimation(def.anim)
    elseif def.shape then
        rock:OnLoad({ shapenumber = def.shape })
    elseif def.prefab == "rock_ice" then
        -- Set the initial stage before the vanilla season check on the next tick.
        rock:OnLoad({ stage = "tall", remove_on_dryup = true })
    end
    if Ore.Mineable(rock) then return rock end
    rock:Remove()
end

return Ore
