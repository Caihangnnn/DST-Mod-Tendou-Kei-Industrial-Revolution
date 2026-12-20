-- 旋翼控制器、便携发电机、充能与基础维护动作。
local Common = require("kei/actions/common")
local PowerStat = require("kei/stats/power")
local GeneratorCharging = require("kei/power/generator_charging")
local PortableGenerator = require("kei/power/portable_generators")
local IntegrityStat = require("kei/stats/integrity")

local IsKei = Common.IsKei
local ConsumeOne = Common.ConsumeOne
local Say = Common.Say
local IsDroneGroundStandby = Common.IsDroneGroundStandby

local function AddKeiActionHandler(action, state)
    AddStategraphActionHandler("wilson", ActionHandler(action, state))
    AddStategraphActionHandler("wilson_client", ActionHandler(action, state))
end

local function GetSpellbookActionObject(act)
    return act ~= nil and (act.invobject or act.target) or nil
end

-- 为旋翼调查仪控制器使用专用的打开/关闭文本，不影响其他 spellbook。
local usespellbook_strfn = ACTIONS.USESPELLBOOK.strfn
ACTIONS.USESPELLBOOK.strfn = function(act)
    local object = GetSpellbookActionObject(act)
    if object ~= nil and object:HasTag("kei_rotor_survey_controller") then
        return "KEI_ROTOR_SURVEY_CONTROLLER"
    end
    return usespellbook_strfn ~= nil and usespellbook_strfn(act) or nil
end

local closespellbook_strfn = ACTIONS.CLOSESPELLBOOK.strfn
ACTIONS.CLOSESPELLBOOK.strfn = function(act)
    local object = GetSpellbookActionObject(act)
    if object ~= nil and object:HasTag("kei_rotor_survey_controller") then
        return "KEI_ROTOR_SURVEY_CONTROLLER"
    end
    return closespellbook_strfn ~= nil and closespellbook_strfn(act) or nil
end

local function CastRotorControllerSpell(act)
    local controller = act.invobject or act.target
    if controller == nil
        or not controller:HasTag("kei_rotor_survey_controller")
        or controller.components.spellbook == nil
    then
        return false
    end

    local book = controller.components.spellbook
    return book:CanBeUsedBy(act.doer) and book:CastSpell(act.doer)
end

local rotor_control_action = AddAction("KEI_ROTOR_CONTROL", "控制", CastRotorControllerSpell)
rotor_control_action.instant = true
rotor_control_action.mount_valid = true
rotor_control_action.invalid_hold_action = true

local rotor_pilot_action = AddAction("KEI_ROTOR_PILOT", "驾驶", CastRotorControllerSpell)
rotor_pilot_action.mount_valid = true
rotor_pilot_action.invalid_hold_action = true

local rotor_beam_action = AddAction("KEI_ROTOR_BEAM", "光束", CastRotorControllerSpell)
rotor_beam_action.instant = true
rotor_beam_action.mount_valid = true
rotor_beam_action.invalid_hold_action = true

local rotor_rift_action = AddAction("KEI_ROTOR_RIFT_TRAVEL", "传送至无人机", function(act)
    local controller = act.doer.components.inventory:GetEquippedItem(EQUIPSLOTS.HANDS)
    local beam = controller ~= nil and controller.components["drone/beam"] or nil
    return beam ~= nil and beam:TransportPilot(act.doer, act.target)
end)
rotor_rift_action.instant = true
rotor_rift_action.mount_valid = true
rotor_rift_action.priority = ACTIONS.JUMPIN.priority + 1

AddComponentAction("SCENE", "teleporter", function(inst, doer, actions, right)
    if not right and inst.prefab == "pocketwatch_portal_entrance" and doer:HasTag("using_drone_remote") then
        local controller = doer.replica.inventory:GetEquippedItem(EQUIPSLOTS.HANDS)
        if controller ~= nil and controller._kei_teleport_portal ~= nil
            and controller._kei_pilot_active_net:value() and controller._kei_teleport_portal:value() == inst then
            table.insert(actions, rotor_rift_action)
        end
    end
end)


local rotor_recall_action = AddAction("KEI_RECALL_ROTOR_DRONE", "收回", function(act)
    local drone = act ~= nil and act.target or nil
    local doer = act ~= nil and act.doer or nil
    if drone == nil or not drone:IsValid() or doer == nil or not doer:IsValid() then
        return false
    end

    if not IsDroneGroundStandby(drone) then
        return false
    end

    local is_owner = false
    if drone._kei_drone_owner == doer then
        is_owner = true
    elseif doer.userid ~= nil and doer.userid ~= "" then
        if drone._kei_drone_owner_userid == doer.userid then
            is_owner = true
        elseif drone._kei_drone_owner_userid_net ~= nil
            and drone._kei_drone_owner_userid_net:value() == doer.userid
        then
            is_owner = true
        end
    end

    if is_owner then
        if drone.RecallForOwner ~= nil then
            return drone:RecallForOwner(doer)
        end
        return false
    else
        if doer.components.talker ~= nil then
            local fail_str = (STRINGS.CHARACTERS.KEI.ACTIONFAIL
                and STRINGS.CHARACTERS.KEI.ACTIONFAIL.KEI_RECALL_ROTOR_DRONE
                and STRINGS.CHARACTERS.KEI.ACTIONFAIL.KEI_RECALL_ROTOR_DRONE.NOT_MINE)
                or "这不是我的无人机"
            doer.components.talker:Say(fail_str)
        end
        return false, "NOT_MINE"
    end
end)
rotor_recall_action.mount_valid = true
rotor_recall_action.rmb = true
rotor_recall_action.invalid_hold_action = true
AddKeiActionHandler(ACTIONS.KEI_RECALL_ROTOR_DRONE, "doshortaction")

-- Kei 用便携电池补充能量，对应 hunger 组件。
local charge_action = AddAction("KEI_CHARGE", "充电", function(act)
    if not IsKei(act.doer) or act.invobject == nil then
        return false
    end
    if act.doer.components.hunger ~= nil then
        PowerStat.ApplyBattery(act.doer)
    end
    ConsumeOne(act.invobject)
    Say(act.doer, "ANNOUNCE_KEI_CHARGED")
    return true
end)
charge_action.mount_valid = true
charge_action.rmb = true
charge_action.priority = 2
charge_action.invalid_hold_action = true
AddKeiActionHandler(ACTIONS.KEI_CHARGE, "doshortaction")

local rotor_recharge_action = AddAction("KEI_RECHARGE_ROTOR", "充电", function(act)
    local controller = act.target
    if not IsKei(act.doer)
        or act.invobject == nil
        or controller == nil
        or not controller:HasTag("kei_rotor_survey_controller")
        or controller.components == nil
        or controller.components["drone/power"] == nil
    then
        return false
    end

    local power = controller.components["drone/power"]
    power:Recharge(PowerStat.GetBatteryRestoreAmount(power:GetMaxPower()))
    ConsumeOne(act.invobject)
    Say(act.doer, "ANNOUNCE_KEI_ROTOR_CHARGED")
    return true
end)
rotor_recharge_action.mount_valid = true
rotor_recharge_action.rmb = true
rotor_recharge_action.priority = 2
rotor_recharge_action.invalid_hold_action = true
AddKeiActionHandler(ACTIONS.KEI_RECHARGE_ROTOR, "give")

local startchanneling_strfn = ACTIONS.STARTCHANNELING.strfn
ACTIONS.STARTCHANNELING.strfn = function(act)
    if GeneratorCharging.IsGenerator(act.target) then
        return "KEI_GENERATOR"
    end
    return startchanneling_strfn ~= nil and startchanneling_strfn(act) or nil
end

local pack_generator = AddAction("KEI_PACKUP_GENERATOR", "收回", function(act)
    if not PortableGenerator.CanPackUp(act.target, act.doer) then return false end
    return ACTIONS.DISMANTLE.fn(act)
end)
pack_generator.rmb = true
pack_generator.priority = ACTIONS.DISMANTLE.priority + 1
pack_generator.invalid_hold_action = true
AddKeiActionHandler(pack_generator, "doshortaction")

local remove_core = AddAction("KEI_REMOVE_GENERATOR_CORE", "取出核心", function(act)
    return PortableGenerator.RemoveCore(act.target, act.doer)
end)
remove_core.rmb = true
remove_core.priority = pack_generator.priority + 1
remove_core.invalid_hold_action = true
AddKeiActionHandler(remove_core, "doshortaction")

-- Kei 用修复工具恢复生命，对应 health 组件。
local repair_action = AddAction("KEI_REPAIR", "修复", function(act)
    if not IsKei(act.doer) or act.invobject == nil then
        return false
    end
    if act.doer.components.health ~= nil and not act.doer.components.health:IsDead() then
        act.doer.components.health:DoDelta(IntegrityStat.GetRepairAmount(act.doer), nil, "kei_repair_tool")
    end
    ConsumeOne(act.invobject)
    Say(act.doer, "ANNOUNCE_KEI_REPAIRED")
    return true
end)
repair_action.mount_valid = true
repair_action.rmb = true
repair_action.priority = 2
repair_action.invalid_hold_action = true
AddKeiActionHandler(ACTIONS.KEI_REPAIR, "doshortaction")
