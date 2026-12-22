local Mutations = require("kei/crops/mutations")
local containers = require("containers")

-- Nonstandard crops can register their seed, fruit and growth-stage mapping here.
TENDOU_KEI_API.CropMutations = Mutations
TENDOU_KEI_API.RegisterProjectionPlant = require("kei/crops/projection_plants").Register
modimport("scripts/kei/integrations/legion_plants.lua")

containers.params.kei_genetic_analysis_station = {
    widget = require("kei/machine_container_widgets").kei_genetic_analysis_station,
    usespecificslotsforitems = true,
    type = "chest",
    openlimit = 1,
}

function containers.params.kei_genetic_analysis_station.itemtestfn(container, item, slot)
    if not Mutations.IsSeed(item) or Mutations.GetMask(item) == 0 then return false end
    if slot and slot > 4 then
        return slot <= 8 and container.kei_storing_output == true and Mutations.IsIdentified(item)
    end
    if Mutations.IsIdentified(item) then return false end
    if not slot then return true end
    -- Quick transfer selects the first slot whose test passes, even when occupied.
    local current = container:GetItemInSlot(slot)
    if not current or current == item then return true end
    local stack = current.replica.stackable
    return stack ~= nil and not stack:IsFull() and stack:CanStackWith(item)
end

local function InstallPlant(inst)
    local mutation = inst.components.kei_cropmutation
    mutation:ApplyPlantEffects()
    local growable = inst.components.growable
    local old_SetStage = growable.SetStage
    function growable:SetStage(stage, ...)
        local result = old_SetStage(self, stage, ...)
        mutation:OnStageChanged()
        return result
    end
    local old_DoGrowth = growable.DoGrowth
    function growable:DoGrowth(...)
        local result = old_DoGrowth(self, ...)
        if inst:IsValid() and mutation:IsMature() and mutation:Has("autoharvest") then
            -- Stop catch-up at maturity, but let magic-growth callers see a ripe
            -- plant before the queued harvest resets or removes it.
            self:StopGrowing()
        elseif inst.grew_into ~= nil and inst.grew_into.components.kei_cropmutation ~= nil then
            inst.grew_into.components.kei_cropmutation:SetMutations(mutation.mask, mutation.identified)
        end
        return result
    end
    local stress = inst.components.farmplantstress
    if stress ~= nil then
        local old_MakeCheckpoint = stress.MakeCheckpoint
        function stress:MakeCheckpoint(...)
            local growing = mutation:IsGrowthStage(growable.stage)
            local result = old_MakeCheckpoint(self, ...)
            if growing and mutation:Has("fertile") then
                self.stress_points = math.max(0, self.stress_points - 1)
                self.checkpoint_stress_points = math.max(0, (self.checkpoint_stress_points or 0) - 1)
            end
            return result
        end
        local old_SetStressed = stress.SetStressed
        function stress:SetStressed(name, stressed, ...)
            if name == "nutrients" and mutation:Has("wild") then
                stressed = false
            end
            return old_SetStressed(self, name, stressed, ...)
        end
        local test = stress.stressors_testfns.nutrients
        if test ~= nil then
            stress.stressors_testfns.nutrients = function(...)
                if mutation:Has("wild") then
                    return false
                end
                return test(...)
            end
        end
    end
    inst:DoTaskInTime(0, function()
        mutation:OnStageChanged()
    end)
end

AddPrefabPostInitAny(function(inst)
    if not Mutations.IsCandidate(inst) or inst._kei_cropmask ~= nil then
        return
    end
    -- Allocate identical netvars on both peers, before checking master simulation.
    inst._kei_cropmask = net_byte(inst.GUID, "kei_cropmutation.mask", "kei_cropmutationdirty")
    inst._kei_cropidentified = net_bool(inst.GUID, "kei_cropmutation.identified", "kei_cropmutationdirty")
    local old_displaynamefn = inst.displaynamefn
    inst.displaynamefn = function(plant)
        local name = old_displaynamefn ~= nil and old_displaynamefn(plant) or nil
        return Mutations.DecorateName(plant, name)
    end
    local old_CanStackWith = inst.stackable_CanStackWithFn
    inst.stackable_CanStackWithFn = function(a, b)
        return Mutations.CanStack(a, b) and (old_CanStackWith == nil or old_CanStackWith(a, b))
    end
    if not TheWorld.ismastersim then
        return
    end
    inst:AddComponent("kei_cropmutation")
    local mutation = inst.components.kei_cropmutation
    if Mutations.IsPlant(inst) then
        InstallPlant(inst)
    end
    local stack = inst.components.stackable
    if stack ~= nil then
        local old_ondestack = stack.ondestack
        stack.ondestack = function(split, original)
            if old_ondestack ~= nil then
                old_ondestack(split, original)
            end
            if split.components.kei_cropmutation ~= nil then
                split.components.kei_cropmutation:SetMutations(mutation.mask, mutation.identified)
            end
        end
    end
    local old_OnPreLoad = inst.OnPreLoad
    inst.OnPreLoad = function(plant, data, ...)
        mutation.loading = true
        if data ~= nil and data.kei_cropmutation ~= nil then
            mutation:OnLoad(data.kei_cropmutation)
        end
        if old_OnPreLoad ~= nil then
            return old_OnPreLoad(plant, data, ...)
        end
    end
    local old_OnLoad = inst.OnLoad
    inst.OnLoad = function(plant, ...)
        if old_OnLoad ~= nil then
            old_OnLoad(plant, ...)
        end
        mutation.loading = nil
        -- Entity positions and all component save data are now restored.
        if Mutations.IsPlant(plant) then
            mutation:ApplyPlantEffects()
            mutation:OnStageChanged()
        end
    end
end)

AddComponentPostInit("lootdropper", function(self)
    local old_GenerateLoot = self.GenerateLoot
    function self:GenerateLoot(...)
        local loot = old_GenerateLoot(self, ...)
        local mutation = self.inst.components.kei_cropmutation
        if mutation ~= nil and mutation.harvesting and mutation:IsMature()
            and mutation:Has("specialized") and not self.inst.is_oversized then
            local definition = Mutations.GetDefinition(self.inst)
            if definition ~= nil and definition.product ~= nil then
                loot[#loot + 1] = definition.product
            end
        end
        return loot
    end
end)

AddComponentPostInit("pickable", function(self)
    local old_Pick = self.Pick
    function self:Pick(picker, ...)
        local mutation = self.inst.components.kei_cropmutation
        if mutation == nil or not mutation:IsMature() or not self.caninteractwith or self.stuck then
            return old_Pick(self, picker, ...)
        end
        local bloom = mutation:Has("bloom")
        local remove_when_picked = self.remove_when_picked
        local count = self.numtoharvest
        if bloom then
            self.remove_when_picked = false
        end
        if mutation:Has("specialized") and not self.inst.is_oversized
            and not self.use_lootdropper_for_product then
            self.numtoharvest = (count or 1) + 1
        end
        mutation.harvesting = true
        local success, loot = old_Pick(self, picker, ...)
        mutation.harvesting = nil
        self.remove_when_picked = remove_when_picked
        self.numtoharvest = count
        if success and bloom and self.inst:IsValid() then
            mutation:ResetCycle()
        end
        return success, loot
    end
end)
