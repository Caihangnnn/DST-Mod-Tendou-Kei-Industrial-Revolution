local function HasKeiAntlionStormImmunity(inst)
    local sources = inst ~= nil and inst._kei_antlion_storm_immunity_sources or nil
    if sources == nil then
        return false
    end
    for _ in pairs(sources) do
        return true
    end
    return false
end

local function HasForcedRecorderAntlionStorm(inst)
    local sources = inst ~= nil and inst._kei_recorder_antlion_sandstorm_sources or nil
    if sources == nil then
        return false
    end
    for _ in pairs(sources) do
        return true
    end
    return false
end

local function ClearKeiStormSlow(inst)
    if inst.components ~= nil and inst.components.locomotor ~= nil then
        inst.components.locomotor:RemoveExternalSpeedMultiplier(inst, "sandstorm")
        inst.components.locomotor:RemoveExternalSpeedMultiplier(inst, "moonstorm")
        inst.components.locomotor:RemoveExternalSpeedMultiplier(inst, "spacetimestorm")
    end
end

local function PushKeiStormImmunityEvents(inst)
    inst:PushEvent("sandstormlevel", { level = 0 })
    inst:PushEvent("moonstormlevel", { level = 0 })
    inst:PushEvent("spacetimestormlevel", { level = 0 })
end

local function ApplyKeiAntlionStormImmunity(stormwatcher)
    stormwatcher.stormlevel = 0
    ClearKeiStormSlow(stormwatcher.inst)
    PushKeiStormImmunityEvents(stormwatcher.inst)
    stormwatcher.laststorm = stormwatcher.currentstorm
end

AddComponentPostInit("stormwatcher", function(self)
    local old_UpdateStormLevel = self.UpdateStormLevel
    function self:UpdateStormLevel(...)
        if HasKeiAntlionStormImmunity(self.inst) then
            ApplyKeiAntlionStormImmunity(self)
            return
        end
        if HasForcedRecorderAntlionStorm(self.inst) then
            self.currentstorm = STORM_TYPES.SANDSTORM
            self.stormlevel = 1
            if self.inst.components.sandstormwatcher ~= nil then
                self.inst.components.sandstormwatcher:UpdateSandstormLevel()
            else
                self.inst:PushEvent("sandstormlevel", { level = 1 })
            end
            self.laststorm = self.currentstorm
            return
        end
        return old_UpdateStormLevel(self, ...)
    end
end)

-- 能力勋章（priority = -10001）等低优先级模组的 ComponentPostInit("stormwatcher")
-- 会包在凯伊外层并在 oldUpdateStormLevel 返回后重算时空风暴等级。
-- 在角色 PrefabPostInit 及下一帧把蚁狮风暴免疫补到最外层，避免被外层风暴覆写。
local function GuardOuterStormImmunity(inst)
    local stormwatcher = inst ~= nil and inst.components ~= nil and inst.components.stormwatcher or nil
    if stormwatcher == nil or stormwatcher._kei_outer_storm_guard == stormwatcher.UpdateStormLevel then
        return
    end

    local old_UpdateStormLevel = stormwatcher.UpdateStormLevel
    if old_UpdateStormLevel == nil then
        return
    end

    local function OuterUpdateStormLevel(self, ...)
        if HasKeiAntlionStormImmunity(self.inst) then
            ApplyKeiAntlionStormImmunity(self)
            return
        end
        return old_UpdateStormLevel(self, ...)
    end

    stormwatcher.UpdateStormLevel = OuterUpdateStormLevel
    stormwatcher._kei_outer_storm_guard = OuterUpdateStormLevel
end

AddPrefabPostInit("kei", function(inst)
    if not TheWorld.ismastersim then
        return
    end
    GuardOuterStormImmunity(inst)
    inst:DoTaskInTime(0, GuardOuterStormImmunity)
end)
