-- 统一组件动作发现入口（USEITEM / SCENE）。
local Common = require("kei/actions/common")
local CombatProtocolDefs = require("kei/protocols/combat")
local RookGuard = require("kei/protocols/combat/effects/biome/rook")
local GeneratorCharging = require("kei/power/generator_charging")
local PortableGenerator = require("kei/power/portable_generators")
local Power = require("kei/power/system")

local IsKei = Common.IsKei
local IsNonInteractiveFx = Common.IsNonInteractiveFx
local IsCharger = Common.IsCharger
local GetChargerContentsState = Common.GetChargerContentsState
local ChargerCanReceiveEmptyBattery = Common.ChargerCanReceiveEmptyBattery
local RECORDER_STATE = Common.RECORDER_STATE
local GetRecorderState = Common.GetRecorderState
local IsDroneGroundStandby = Common.IsDroneGroundStandby
local GetCombatProtocolFromItem = Common.GetCombatProtocolFromItem
local IsBlankCDReadyForNewBinding = Common.IsBlankCDReadyForNewBinding
local IsPotentialAnalyzableEquipment = Common.IsPotentialAnalyzableEquipment

-- USEITEM：拿着某个物品点另一个目标时添加动作，例如 CD -> 记录仪、解析工具 -> 装备。
AddComponentAction("USEITEM", "inventoryitem", function(inst, doer, target, actions, right)
    if target == nil then
        return
    end

    -- The charger keeps an internal one-slot container for server-side
    -- storage, but its widget is intentionally closed.  Add this action to
    -- the same callback as the other USEITEM actions: AddComponentAction
    -- replaces callbacks by component name instead of composing them.
    if ChargerCanReceiveEmptyBattery(target, inst)
        and ACTIONS.KEI_CHARGER_INSERT ~= nil
    then
        table.insert(actions, ACTIONS.KEI_CHARGER_INSERT)
    end
    if GeneratorCharging.IsGenerator(target) then
        table.removearrayvalue(actions, ACTIONS.GIVE)
        if PortableGenerator.CanInsert(target, inst) and (doer.replica.rider == nil or not doer.replica.rider:IsRiding()) then
            table.insert(actions, ACTIONS.GIVE)
        end
    end
    -- Boards and portable cells have no vanilla GIVE action of their own.
    if ((inst.prefab == "boards" and target.prefab == "kei_generator_wood")
            or (inst.prefab == "kei_electrobank" and target.prefab == "kei_electrobank_discharger_large"))
        and (doer.replica.rider == nil or not doer.replica.rider:IsRiding()) then
        table.insert(actions, ACTIONS.GIVE)
    end

    if not right or not IsKei(doer) then
        return
    end
    if inst:HasTag("kei_battery")
        and target:HasTag("kei_rotor_survey_controller")
    then
        table.insert(actions, ACTIONS.KEI_RECHARGE_ROTOR)
    elseif target:HasTag("kei_data_recorder")
        and CombatProtocolDefs.GetRecorderChallenge(GetCombatProtocolFromItem(inst)) ~= nil
    then
        table.insert(actions, ACTIONS.KEI_SUBMIT_CD)
    elseif TUNING.KEI_ALLOW_DATA_COPY ~= false
        and inst:HasTag("kei_blank_cd")
        and IsBlankCDReadyForNewBinding(inst)
        and target:HasTag("kei_combat_protocol")
    then
        table.insert(actions, ACTIONS.KEI_COPY_DATA_CD)
    elseif TUNING.KEI_ALLOW_DATA_COPY ~= false
        and inst:HasTag("kei_analysis_tool")
        and target:HasTag("kei_analysis_protocol")
    then
        table.insert(actions, ACTIONS.KEI_COPY_DATA_CD)
    elseif inst:HasTag("kei_analysis_tool") and IsPotentialAnalyzableEquipment(target) then
        table.insert(actions, ACTIONS.KEI_ANALYZE_EQUIP)
    elseif Power.IsWireItem(inst)
        and Power.IsCompatibleEndpoint(target, inst.kei_power_grade, inst.kei_power_wire_kind)
    then
        table.insert(actions, ACTIONS.KEI_POWER_CONNECT)
    end
end)

-- SCENE：空手右键记录仪，根据状态显示停止记录或收获数据。
AddComponentAction("SCENE", "inspectable", function(inst, doer, actions, right)
    -- The charger keeps its storage container closed, so expose harvesting
    -- through the normal scene/inspectable path as well.  Only an empty hand
    -- may harvest; holding either kind of battery must not produce a charger
    -- action that cannot be completed.
    if right and inst:HasTag("kei_automation_configurable") then
        table.insert(actions, ACTIONS.KEI_AUTOMATION_CONFIG)
    end
    if IsCharger(inst)
        and doer ~= nil
        and doer.replica ~= nil
        and doer.replica.inventory ~= nil
        and doer.replica.inventory:GetActiveItem() == nil
        and GetChargerContentsState(inst) == 2
        and ACTIONS.KEI_CHARGER_HARVEST ~= nil
    then
        table.insert(actions, ACTIONS.KEI_CHARGER_HARVEST)
    end

    if right and inst:HasTag("kei_rotor_surveyor") and not IsNonInteractiveFx(inst) then
        local activeitem = doer ~= nil
            and doer.replica ~= nil
            and doer.replica.inventory ~= nil
            and doer.replica.inventory:GetActiveItem()
            or nil
        if activeitem == nil
            and IsDroneGroundStandby(inst)
            and doer ~= nil
            and not doer:HasTag("playerghost")
            and TUNING.KEI_ROTOR_ALLOW_GROUND_RECALL ~= false
        then
            table.insert(actions, ACTIONS.KEI_RECALL_ROTOR_DRONE)
        end
        return
    end

    if not right or not IsKei(doer) or IsNonInteractiveFx(inst) then
        return
    end

    if inst == doer and not doer:HasTag("playerghost") then
        local activeitem = doer.replica.inventory ~= nil and doer.replica.inventory:GetActiveItem() or nil
        if activeitem == nil then
            if ACTIONS.KEI_ROOK_GUARD ~= nil
                and not doer:HasTag("kei_dormant")
                and RookGuard.HasProtocol(doer)
                and RookGuard.IsReady(doer)
            then
                table.insert(actions, ACTIONS.KEI_ROOK_GUARD)
            end
            table.insert(actions, doer:HasTag("kei_dormant") and ACTIONS.KEI_WAKE or ACTIONS.KEI_DORMANT)
        end
        return
    end

    if not inst:HasTag("kei_data_recorder") then
        return
    end

    local state = GetRecorderState(inst)
    if state == RECORDER_STATE.recording then
        table.insert(actions, ACTIONS.KEI_STOP_RECORD)
    elseif state == RECORDER_STATE.complete then
        table.insert(actions, ACTIONS.KEI_HARVEST_RECORD)
    elseif state == RECORDER_STATE.idle then
        local activeitem = doer.replica.inventory ~= nil and doer.replica.inventory:GetActiveItem() or nil
        if activeitem == nil and not inst:HasTag("NOCLICK") then
            table.insert(actions, ACTIONS.KEI_PACKUP_RECORDER)
        end
    end
end)

-- 空手时让解析协议继承的工具标签参与原版工作动作发现，支持空格自动捕捉等行为。
AddComponentAction("SCENE", "workable", function(inst, doer, actions, right)
    if not IsKei(doer) then
        return
    end

    if doer.replica.inventory ~= nil and doer.replica.inventory:GetEquippedItem(EQUIPSLOTS.HANDS) ~= nil then
        return
    end

    for action_id in pairs(TOOLACTIONS) do
        local action = ACTIONS[action_id]
        if action ~= nil
            and doer:HasTag(action.id .. "_tool")
            and inst:IsActionValid(action, right)
            and (not right or action.rmb or not inst:HasTag("smolder"))
        then
            table.insert(actions, action)
            return
        end
    end
end)

AddComponentAction("SCENE", "portablestructure", function(inst, doer, actions, right)
    if not right then
        if GeneratorCharging.CanStart(inst, doer) and doer.replica.inventory:GetActiveItem() == nil then
            table.insert(actions, ACTIONS.STARTCHANNELING)
        end
        return
    end
    if PortableGenerator.CanPackUp(inst, doer) then
        table.removearrayvalue(actions, ACTIONS.DISMANTLE)
        local controller = doer.components.playercontroller
        table.insert(actions, PortableGenerator.CanRemoveCore(inst, doer) and controller ~= nil
            and controller:IsControlPressed(CONTROL_FORCE_STACK) and ACTIONS.KEI_REMOVE_GENERATOR_CORE or ACTIONS.KEI_PACKUP_GENERATOR)
        return
    end
    if not IsKei(doer)
        or not inst:HasTag("engineering")
        or inst:HasTag("engineeringbattery")
        or inst:HasAnyTag("burnt", "NOCLICK")
        or (inst:HasTag("fire") and not inst:HasTag("campfire"))
    then
        return
    end

    if inst.candismantle ~= nil and not inst:candismantle(doer) then
        return
    end

    local container = inst.replica ~= nil and inst.replica.container or nil
    if container ~= nil and (not container:CanBeOpened() or container:IsOpenedBy(doer)) then
        return
    end

    table.insert(actions, ACTIONS.DISMANTLE)
end)