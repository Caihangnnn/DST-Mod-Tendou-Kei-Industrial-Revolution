local M = {}

M.TRAITS = {
    { id = "bloom", bit = 1 },
    { id = "autoharvest", bit = 2 },
    { id = "leafy", bit = 4 },
    { id = "fertile", bit = 8 },
    { id = "vigorous", bit = 16 },
    { id = "specialized", bit = 32 },
    { id = "wild", bit = 64 },
}
M.BITS = {}
for _, trait in ipairs(M.TRAITS) do
    M.BITS[trait.id] = trait.bit
end

local crops = {}
local items = {}

function M.RegisterCrop(prefab, definition)
    assert(type(prefab) == "string" and type(definition) == "table", "Expected crop prefab and definition")
    crops[prefab] = definition
    for _, key in ipairs({ "seed", "product_oversized" }) do
        if definition[key] ~= nil then
            items[definition[key]] = key
        end
    end
end

function M.GetDefinition(inst)
    if inst == nil then
        return nil
    end
    if crops[inst.prefab] ~= nil then
        return crops[inst.prefab]
    end
    if inst.plant_def ~= nil then
        return inst.plant_def
    end
    local ok, defs = pcall(require, "prefabs/farm_plant_defs")
    local plant_defs = ok and defs and defs.PLANT_DEFS or nil
    if plant_defs ~= nil then
        if inst._base_name ~= nil and plant_defs[inst._base_name] ~= nil then
            return plant_defs[inst._base_name]
        end
        if plant_defs[inst.prefab] ~= nil then
            return plant_defs[inst.prefab]
        end
        local base = string.gsub(inst.prefab, "_oversized$", "")
        if plant_defs[base] ~= nil then
            return plant_defs[base]
        end
    end
    return nil
end

function M.IsCandidate(inst)
    return inst:HasTag("farm_plant") or inst:HasTag("deployedfarmplant")
        or inst:HasTag("oversized_veggie")
        or inst:HasTag("edible_SEEDS") or crops[inst.prefab] ~= nil or items[inst.prefab] ~= nil
end

function M.IsPlant(inst)
    return M.GetDefinition(inst) ~= nil and inst.components.growable ~= nil
        and (inst:HasTag("farm_plant") or crops[inst.prefab] ~= nil)
end

function M.IsSeed(inst)
    if inst == nil or not inst:IsValid() then
        return false
    end
    return inst:HasTag("deployedfarmplant") or inst.components.farmplantable ~= nil
        or items[inst.prefab] == "seed" or string.find(inst.prefab, "_seeds$") ~= nil
end

function M.Normalize(mask)
    return math.max(0, math.min(127, math.floor(tonumber(mask) or 0)))
end

function M.Has(mask, trait)
    local bit = M.BITS[trait]
    return bit ~= nil and math.floor((mask or 0) / bit) % 2 == 1
end

function M.GetMask(inst)
    local mutation = inst.components.kei_cropmutation
    return mutation ~= nil and mutation.mask
        or (inst._kei_cropmask ~= nil and inst._kei_cropmask:value()) or 0
end

function M.IsIdentified(inst)
    local mutation = inst.components.kei_cropmutation
    if mutation ~= nil then
        return mutation.identified
    end
    return inst._kei_cropidentified ~= nil and inst._kei_cropidentified:value()
end

function M.CanStack(a, b)
    return M.GetMask(a) == M.GetMask(b) and M.IsIdentified(a) == M.IsIdentified(b)
end

function M.GetDefaultChances(inst)
    local mask = inst ~= nil and M.GetMask(inst) or 0
    local chances = {}
    for _, trait in ipairs(M.TRAITS) do
        local is_own = mask > 0 and M.Has(mask, trait.id)
        local base = is_own
            and (TUNING.KEI_CROP_MUTATION_INHERIT_CHANCE or 0.33)
            or ((TUNING.KEI_CROP_MUTATION_CHANCES or {})[trait.id] or 0.01)
        chances[trait.id] = math.max(0, math.min(1, base))
    end
    return chances
end

function M.Roll(chances, random)
    chances = chances or M.GetDefaultChances()
    local mask = 0
    random = random or math.random
    for _, trait in ipairs(M.TRAITS) do
        if random() < (chances[trait.id] or 0) then
            mask = mask + trait.bit
        end
    end
    return mask
end

function M.GetFamilyChances(inst)
    local definition = M.GetDefinition(inst) or {}
    local x, y, z = inst.Transform:GetWorldPosition()
    local radius = definition.family_check_dist or TUNING.FARM_PLANT_SAME_FAMILY_RADIUS or 4
    local tag = definition.plant_type_tag
    local neighbors = TheSim:FindEntities(x, y, z, radius, tag and { tag } or nil,
        { "farm_plant_killjoy", "INLIMBO" })
    local family = {}
    for _, plant in ipairs(neighbors) do
        if M.IsPlant(plant) and (tag ~= nil or plant.prefab == inst.prefab) then
            family[#family + 1] = plant
        end
    end
    local minimum = definition.family_min_count or TUNING.FARM_PLANT_SAME_FAMILY_MIN or 4
    local own_mask = M.GetMask(inst)
    local chances = {}
    for _, trait in ipairs(M.TRAITS) do
        local is_own = own_mask > 0 and M.Has(own_mask, trait.id)
        local base_chance = is_own
            and (TUNING.KEI_CROP_MUTATION_INHERIT_CHANCE or 0.33)
            or ((TUNING.KEI_CROP_MUTATION_CHANCES or {})[trait.id] or 0.01)
        local chance = base_chance
        if #family >= minimum then
            for _, plant in ipairs(family) do
                if M.Has(M.GetMask(plant), trait.id) then
                    chance = chance + (TUNING.KEI_CROP_MUTATION_FAMILY_BONUS or 0.01)
                end
            end
        end
        chances[trait.id] = math.max(0, math.min(1, chance))
    end
    return chances
end

function M.DecorateName(inst, name)
    local mask = M.GetMask(inst)
    if mask == 0 then
        return name
    end
    local strings = STRINGS.KEI_CROP_MUTATIONS
    name = name or (inst.nameoverride and STRINGS.NAMES[string.upper(inst.nameoverride)])
        or inst.name or STRINGS.NAMES[string.upper(inst.prefab)] or inst.prefab
    if not M.IsIdentified(inst) then
        return string.format(strings.UNKNOWN, name)
    end
    local names = {}
    for _, trait in ipairs(M.TRAITS) do
        if M.Has(mask, trait.id) then
            names[#names + 1] = strings.NAMES[trait.id]
        end
    end
    return string.format(strings.IDENTIFIED, table.concat(names, strings.SEPARATOR), name)
end

return M
