-- Shared rotor survey skill definitions and lookup helpers.

local RotorSurveySkills = {
    SKILLS = {
        enable_drone = 1,
        pilot = 2,
        follow = 256,
        teleport = 512,
        resurrection = 4,
        heal = 8,
        strengthen = 16,
        confinement = 32,
        dead = 64,
        survey = 128,
        collect = 1024,
        -- 采集二级使用独立的持久标志。
        collect_harvest = nil,
        friendly = 2048,
        fishing = 16384,
        nature = 32768,
        pending_5 = 4096,
        pending_6 = 8192,
    },
    DEFAULT_MASK = 1 + 2 + 128 + 256,
}

local DEFAULT_SKILLS = {
    enable_drone = true,
    target_lock = true,
    pilot = true,
    survey = true,
    follow = true,
}

RotorSurveySkills.DEFAULT_SKILLS = DEFAULT_SKILLS

local function GetNetMask(inst)
    return inst ~= nil
        and inst._kei_rotor_skill_mask ~= nil
        and inst._kei_rotor_skill_mask:value()
        or RotorSurveySkills.DEFAULT_MASK
end

function RotorSurveySkills.GetMask(inst)
    if inst ~= nil and inst.components ~= nil and inst.components["drone/skills"] ~= nil then
        return inst.components["drone/skills"].mask
    end
    return GetNetMask(inst)
end

function RotorSurveySkills.HasSkill(inst, skill)
    if DEFAULT_SKILLS[skill] then
        return true
    end
    if skill == "collect_harvest" then
        local skills = inst ~= nil and inst.components ~= nil and inst.components["drone/skills"] or nil
        if skills ~= nil then
            return skills.collect_harvest_unlocked == true
        end
        return inst ~= nil
            and inst._kei_rotor_collect_harvest ~= nil
            and inst._kei_rotor_collect_harvest:value()
    end
    local bit = RotorSurveySkills.SKILLS[skill]
    return bit ~= nil and (RotorSurveySkills.GetMask(inst) % (bit * 2)) >= bit
end

function RotorSurveySkills.GetSkillLevel(inst, skill)
    if (skill == "friendly" or skill == "nature") and RotorSurveySkills.HasSkill(inst, skill)
        and require("kei/research/manager").IsComplete(inst, "kei_rotor_skill_" .. skill .. "_2") then
        return 2
    end
    if skill == "collect" then
        if RotorSurveySkills.HasSkill(inst, "collect_harvest") then
            return 2
        end
        return RotorSurveySkills.HasSkill(inst, "collect") and 1 or 0
    end
    return RotorSurveySkills.HasSkill(inst, skill) and 1 or 0
end

return RotorSurveySkills
