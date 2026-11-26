local Defs = require("kei/research/defs")
local Skills = require("kei/drone/skills")
local Upgrades = require("kei/drone/upgrades")
local Slots = require("kei/protocols/slot_unlocks")
local Alice = require("kei/mini_alice")
local Armor = require("kei/protocols/analysis/armor_upgrade")
local Research = { Defs = Defs, SCAN_REQUIRED = "扫描的不同生物种类不足。" }

function Research.GetState(inst)
    if inst == nil then return {} end
    local component = inst.components ~= nil and inst.components.kei_research
    if component ~= nil then return component:GetState() end
    local raw = inst._kei_research_data ~= nil and inst._kei_research_data:value() or ""
    local unlocks = inst._kei_research_unlocks ~= nil and inst._kei_research_unlocks:value() or ""
    if inst._kei_research_cache_raw ~= raw or inst._kei_research_cache_unlocks ~= unlocks then
        local state = raw ~= "" and json.decode(raw) or {}
        state.completed = {}
        for id in unlocks:gmatch("[^,]+") do state.completed[id] = true end
        inst._kei_research_cache_raw = raw
        inst._kei_research_cache_unlocks = unlocks
        inst._kei_research_cache = state
    end
    return inst._kei_research_cache or {}
end

function Research.GetUpgradeLevel(inst, kind)
    if kind == "slots" then return Slots.GetUnlockedSlots(inst) end
    if kind == "alice" then return Alice.GetUnlockedPages(inst) end
    if kind == "armor" then return Armor.GetLevel(inst) end
    return Upgrades.GetLevel(inst, kind)
end

function Research.GetCap(def)
    if def.upgrade == "slots" then return math.min(def.cap, Slots.GetMaxSlots()) end
    if def.upgrade == "alice" then return math.min(def.cap, Alice.GetMaxPages()) end
    return def.cap
end

function Research.IsComplete(inst, id, state)
    local def = Defs.NODES[id]
    if def == nil then return false end
    if def.bootstrap then return true end
    if def.skill ~= nil then return Skills.HasSkill(inst, def.skill) end
    if def.upgrade ~= nil then return Research.GetUpgradeLevel(inst, def.upgrade) >= Research.GetCap(def) end
    state = state or Research.GetState(inst)
    return state.completed ~= nil and state.completed[id] == true
end

function Research.CanResearch(inst, id, state)
    local def = Defs.NODES[id]
    if def == nil then return false, "未知研究项目。" end
    if def.planned then return false, "规划内容：待流体、间歇泉或数据资源系统接入。" end
    state = state or Research.GetState(inst)
    if Research.IsComplete(inst, id, state) then return false, def.upgrade and "本阶段升级已满。" or "已解锁。" end
    for _, prerequisite in ipairs(def.prerequisites or {}) do
        if not Research.IsComplete(inst, prerequisite, state) then
            return false, "前置研究尚未完成。"
        end
    end
    if (state.scans or 0) < def.scans then return false, Research.SCAN_REQUIRED end
    return true
end

function Research.CanBuild(inst, recipe)
    local rule = Defs.RECIPES[recipe]
    if rule == nil or inst == nil or not inst:HasTag("kei") then return true end
    if rule.research_only then return false, "KEI_RESEARCH_REQUIRED" end
    if not Research.IsComplete(inst, rule.id) then return false, "KEI_RESEARCH_REQUIRED" end
    return true
end

function Research.Apply(inst, def)
    if def.skill ~= nil then
        local skills = inst.components["drone/skills"]
        return skills ~= nil and (skills:HasSkill(def.skill) or skills:UnlockSkill(def.skill))
    end
    local slots = inst.components.kei_protocolslots
    if def.upgrade == "slots" then return slots ~= nil and slots:UnlockNextSlot() end
    if def.upgrade == "alice" then return slots ~= nil and slots:UnlockMiniAlicePage() end
    if def.upgrade == "armor" then return slots ~= nil and slots:UpgradeAnalysisArmor() end
    if def.upgrade ~= nil then
        local upgrades = inst.components["drone/upgrades"]
        return upgrades ~= nil and upgrades:Upgrade(def.upgrade)
    end
    return true
end

function Research.GetStations()
    if TheWorld._kei_research_stations == nil then TheWorld._kei_research_stations = {} end
    return TheWorld._kei_research_stations
end

return Research
