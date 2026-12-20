local Mutations = require("kei/crops/mutations")

local function CopyTable(source)
    local result = {}
    for key, value in pairs(source) do
        result[key] = value
    end
    return result
end

local CropMutation = Class(function(self, inst)
    self.inst = inst
    self.mask = 0
    self.identified = false
    inst:ListenForEvent("on_planted", function(_, data)
        local seed = data ~= nil and data.seed or nil
        if seed ~= nil then
            self:SetMutations(Mutations.GetMask(seed), Mutations.IsIdentified(seed))
        end
    end)
    inst:ListenForEvent("loot_prefab_spawned", function(_, data)
        if data ~= nil and data.loot ~= nil then
            self:ProcessLoot(data.loot)
        end
    end)
end)

function CropMutation:Has(trait)
    return Mutations.Has(self.mask, trait)
end

function CropMutation:Sync()
    if self.inst._kei_cropmask ~= nil then
        self.inst._kei_cropmask:set(self.mask)
        self.inst._kei_cropidentified:set(self.identified)
    end
    if self.mask > 0 then
        self.inst:AddTag("kei_mutant_crop")
        -- 防止棱镜、Auto Stack 等绕过 CanStackWith 的自动堆叠把变异种子合并进普通种子。
        if self.inst.components.stackable ~= nil then
            self.inst:AddTag("no_autostack_all")
            if not self.inst.legiontag_goldenloot then
                self.inst.legiontag_goldenloot = true
                self.inst._kei_no_legion_autostack = true
            end
        end
    else
        self.inst:RemoveTag("kei_mutant_crop")
        self.inst:RemoveTag("no_autostack_all")
        if self.inst._kei_no_legion_autostack then
            self.inst.legiontag_goldenloot = nil
            self.inst._kei_no_legion_autostack = nil
        end
    end
    self.inst:PushEvent("kei_cropmutationdirty")
end

function CropMutation:SetMutations(mask, identified, loading)
    local was_leafy = self:Has("leafy")
    self.mask = Mutations.Normalize(mask)
    self.identified = self.mask > 0 and identified == true
    self:Sync()
    self:ApplyPlantEffects()
    local growable = self.inst.components.growable
    if not loading and growable ~= nil and self:IsGrowthStage(growable.stage)
        and was_leafy ~= self:Has("leafy") then
        -- The first germination timer already exists when a seed is planted.
        local remaining = growable.pausedremaining
            or (growable.targettime and math.max(0, growable.targettime - GetTime()))
        if remaining ~= nil then
            growable:ExtendGrowTime(remaining * (self:Has("leafy") and -0.5 or 1))
        end
    end
end

function CropMutation:Identify()
    if self.mask > 0 and not self.identified then
        self.identified = true
        self:Sync()
        return true
    end
    return false
end

function CropMutation:GetMatureStage()
    local definition = Mutations.GetDefinition(self.inst) or {}
    if definition.mature_stage ~= nil then
        return definition.mature_stage
    end
    local stages = self.inst.components.growable.stages or {}
    for index, stage in ipairs(stages) do
        if stage.name == "full" or stage.name == "grown" or stage.name == "mature"
            or stage.inspect_str == "FULL" then
            return index
        end
    end
    local last = stages[#stages]
    return last ~= nil and (last.name == "rotten" or last.inspect_str == "ROTTEN")
        and #stages - 1 or #stages
end

function CropMutation:IsGrowthStage(stage)
    return Mutations.IsPlant(self.inst) and stage < self:GetMatureStage()
end

function CropMutation:IsMature()
    if not Mutations.IsPlant(self.inst) or self.inst:HasTag("farm_plant_killjoy") then
        return false
    end
    if self.harvesting then
        return true
    end
    local definition = Mutations.GetDefinition(self.inst)
    if definition ~= nil and definition.is_mature_fn ~= nil then
        return definition.is_mature_fn(self.inst)
    end
    return self.inst.components.growable.stage == self:GetMatureStage()
        and self.inst.components.pickable ~= nil
        and self.inst.components.pickable:CanBePicked()
end

function CropMutation:ApplyPlantEffects()
    if not Mutations.IsPlant(self.inst) then
        return
    end
    local inst = self.inst
    local growable = inst.components.growable
    if self.original_stages == nil then
        self.original_stages = growable.stages
        growable.stages = {}
        for index, data in ipairs(self.original_stages) do
            local stage_index = index
            local stage = CopyTable(data)
            local timefn = data.time
            if timefn ~= nil then
                stage.time = function(plant, ...)
                    local time = timefn(plant, ...)
                    return time ~= nil and self:Has("leafy") and self:IsGrowthStage(stage_index)
                        and time * 0.5 or time
                end
            end
            growable.stages[index] = stage
        end
    end
    for index, stage in ipairs(growable.stages) do
        stage.night_grow = self.original_stages[index].night_grow
            or (self:Has("vigorous") and self:IsGrowthStage(index))
    end
    if inst.plant_def ~= nil then
        if self.original_plant_def == nil then
            self.original_plant_def = inst.plant_def
            inst.plant_def = CopyTable(inst.plant_def)
        end
        -- An instance-local definition keeps other crops and other mods untouched.
        inst.plant_def.nutrient_consumption = self:Has("wild") and { 0, 0, 0 }
            or self.original_plant_def.nutrient_consumption
        if self:Has("wild") then
            inst.plant_def.nutrient_restoration = nil
        else
            inst.plant_def.nutrient_restoration = self.original_plant_def.nutrient_restoration
        end
    end
    if self:Has("vigorous") and not self.loading
        and (inst.components.burnable == nil or not inst.components.burnable:IsBurning()) then
        growable:Resume()
    end
end

function CropMutation:CancelAutoHarvest()
    if self.autotask ~= nil then
        self.autotask:Cancel()
        self.autotask = nil
    end
end

function CropMutation:OnStageChanged()
    if self.loading then
        return
    end
    if self:IsMature() then
        if self.chances == nil then
            self.chances = Mutations.GetFamilyChances(self.inst)
            local definition = Mutations.GetDefinition(self.inst)
            self.harvest_seed = definition ~= nil and definition.seed or nil
        end
        if self:Has("autoharvest") and self.autotask == nil then
            self.autotask = self.inst:DoTaskInTime(0, function()
                self.autotask = nil
                self:AutoHarvest()
            end)
        end
    else
        self.chances = nil
        self.harvest_seed = nil
        self:CancelAutoHarvest()
    end
end

function CropMutation:ResetCycle()
    local inst = self.inst
    local definition = Mutations.GetDefinition(inst)
    self:CancelAutoHarvest()
    self.chances = nil
    self.harvest_seed = nil
    inst.is_oversized = false
    inst.no_oversized = nil
    inst.force_oversized = nil
    inst._grow_from_rotten = nil
    inst.scale = 1
    if inst._magicgrowthtask ~= nil then
        inst._magicgrowthtask:Cancel()
        inst._magicgrowthtask = nil
    end
    inst:RemoveTag("magicgrowth")
    inst.magic_tending = nil
    if inst.components.farmplantstress ~= nil then
        inst.components.farmplantstress:Reset()
        inst.components.farmplantstress.checkpoint_stress_points = 0
        inst.components.farmplantstress.max_stress_points = 0
    end
    if inst.components.farmsoildrinker ~= nil then
        inst.components.farmsoildrinker:Reset()
    end
    local growable = inst.components.growable
    growable:StopGrowing()
    if definition.reset_fn ~= nil then
        definition.reset_fn(inst)
    else
        growable:SetStage(definition.first_stage or 1)
        growable:StartGrowing()
    end
    local x, y, z = inst.Transform:GetWorldPosition()
    TheWorld.Map:CollapseSoilAtPoint(x, y, z)
    -- Re-evaluate darkness immediately, using the same light test as farm plants.
    if TheWorld.state.isnight and not self:Has("vigorous") then
        local lit = false
        for _, light in ipairs(TheSim:FindEntities(x, 0, z, TUNING.DAYLIGHT_SEARCH_RANGE,
            { "daylight", "lightsource" })) do
            if light.Light ~= nil then
                local radius = light.Light:GetCalculatedRadius() * 0.7
                if light:GetDistanceSqToPoint(x, y, z) < radius * radius then
                    lit = true
                    break
                end
            end
        end
        if not lit then
            growable:Pause()
        end
    end
end

function CropMutation:AutoHarvest()
    self:CancelAutoHarvest()
    if not self:IsMature() or not self:Has("autoharvest") then
        return
    end
    local lootdropper = self.inst.components.lootdropper
    if lootdropper == nil then
        return
    end
    -- Drop the complete harvest, including a giant crop, without a player inventory.
    self.harvesting = true
    lootdropper:DropLoot()
    self.harvesting = nil
    if self:Has("bloom") then
        self:ResetCycle()
    else
        self.inst:Remove()
    end
end

function CropMutation:ProcessLoot(loot)
    if loot == nil or not loot:IsValid() then
        return
    end
    if Mutations.IsPlant(self.inst) and not self:IsMature() then
        return
    end
    local mutation = loot.components.kei_cropmutation
    if mutation == nil then
        return
    end
    local chances = self.chances or Mutations.GetDefaultChances(self.inst)
    local definition = Mutations.GetDefinition(self.inst) or {}
    local harvest_seed = self.harvest_seed or definition.seed
    if loot.prefab == definition.product_oversized or loot:HasTag("oversized_veggie") then
        -- Keep the maturity-time family snapshot until the giant crop is smashed.
        mutation.chances = CopyTable(chances)
        mutation.harvest_seed = harvest_seed
        mutation:SetMutations(self.mask, self.identified)
    elseif loot.prefab == harvest_seed or Mutations.IsSeed(loot) then
        if loot._kei_mutation_rolled then
            return
        end
        loot._kei_mutation_rolled = true
        local stack = loot.components.stackable
        while stack ~= nil and stack:StackSize() > 1 do
            local seed = stack:Get(1)
            seed._kei_mutation_rolled = true
            if seed.components.kei_cropmutation ~= nil then
                seed.components.kei_cropmutation:SetMutations(Mutations.Roll(chances), false)
            end
            if self.inst._kei_collect_loot_sink ~= nil then
                table.insert(self.inst._kei_collect_loot_sink, seed)
            elseif self.inst.components.lootdropper ~= nil and self.inst.components.lootdropper.FlingItem ~= nil then
                self.inst.components.lootdropper:FlingItem(seed)
            else
                seed.Transform:SetPosition(self.inst.Transform:GetWorldPosition())
            end
        end
        mutation:SetMutations(Mutations.Roll(chances), false)
    end
end

function CropMutation:OnSave()
    if self.mask == 0 and self.chances == nil then
        return nil
    end
    return {
        mask = self.mask,
        identified = self.identified,
        chances = self.chances,
        harvest_seed = self.harvest_seed,
    }
end

function CropMutation:OnLoad(data)
    if data ~= nil then
        self:SetMutations(data.mask, data.identified, true)
        self.chances = data.chances
        self.harvest_seed = data.harvest_seed
    end
end

CropMutation.OnRemoveFromEntity = CropMutation.CancelAutoHarvest

return CropMutation
