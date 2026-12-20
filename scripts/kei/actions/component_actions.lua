-- 统一组件动作发现入口（USEITEM / SCENE）。
local Common = require("kei/actions/common")
local CombatProtocolDefs = require("kei/protocols/combat")
local RookGuard = require("kei/protocols/combat/effects/biome/rook")
local GeneratorCharging = require("kei/power/generator_charging")
local PortableGenerator = require("kei/power/portable_generators")
local Power = require("kei/power/system")
local Ore = require("kei/ore/catalog")

local IsKei = Common.IsKei
local IsNonInteractiveFx = Common.IsNonInteractiveFx
local BatterySlots = require("kei/power/battery_slots")
local GetChargerContentsState = Common.GetChargerContentsState
local CanDepositElectrobank = Common.CanDepositElectrobank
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

    if right and inst.prefab == "kei_ore_scanner" and doer and not doer:HasTag("playerghost") then
        if target:HasTag("kei_ore_reconstructor") then
            table.insert(actions, ACTIONS.KEI_ORE_UPLOAD)
        elseif Ore.CanScan(target) then
            table.insert(actions, ACTIONS.KEI_ORE_SCAN)
        end
        return
    end

    if CanDepositElectrobank(target, inst)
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
    -- Boards have no vanilla GIVE action of their own.
    if inst.prefab == "boards" and target.prefab == "kei_generator_wood"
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
        and Power.IsCompatibleEndpoint(target, inst.kei_power_grade, inst.kei_power_wire_kind, Power.GetWireSource(doer) == nil)
    then
        table.insert(actions, ACTIONS.KEI_POWER_CONNECT)
    end
end)

-- SCENE：空手右键记录仪，根据状态显示停止记录或收获数据。
local automation_open_actions = {
    time = "KEI_TIME_SENSOR_OPEN",
    cycle = "KEI_CYCLE_SENSOR_OPEN",
    temperature = "KEI_TEMPERATURE_SENSOR_OPEN",
    battery = "KEI_BATTERY_OPEN",
    filter = "KEI_FILTER_OPEN",
    buffer = "KEI_BUFFER_OPEN",
}

local function HasMutatedWargProtocol(doer)
    if doer.components ~= nil and doer.components.kei_protocolslots ~= nil then
        return doer.components.kei_protocolslots:HasCombatProtocol("mutatedwarg")
    end
    return doer._kei_mutatedwarg_protocol_active ~= nil
        and doer._kei_mutatedwarg_protocol_active:value() == true
end

AddComponentAction("SCENE", "inspectable", function(inst, doer, actions, right)
    if right and inst.prefab == "kei_star_gate"
        and doer ~= nil
        and not doer:HasTag("playerghost")
        and doer.replica ~= nil
        and doer.replica.inventory ~= nil
        and doer.replica.inventory:GetActiveItem() == nil
        and ACTIONS.KEI_STAR_GATE ~= nil
    then
        table.insert(actions, ACTIONS.KEI_STAR_GATE)
        return
    end

    if right and inst:HasTag("kei_automation_configurable") then
        table.insert(actions, ACTIONS.KEI_AUTOMATION_CONFIG)
    elseif not right and automation_open_actions[inst.kei_signal_type] and doer.replica.inventory ~= nil
        and doer.replica.inventory:GetActiveItem() == nil then
        table.insert(actions, ACTIONS[automation_open_actions[inst.kei_signal_type]])
    end
    if right and BatterySlots.devices[inst.prefab]
        and doer ~= nil
        and doer.replica ~= nil
        and doer.replica.inventory ~= nil
        and doer.replica.inventory:GetActiveItem() == nil
        and GetChargerContentsState(inst) >= 2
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
        if ACTIONS.KEI_MUTATEDWARG_FLAMETHROWER ~= nil
            and doer.kei_mutatedwarg_channelcasting == nil
            and HasMutatedWargProtocol(doer)
        then
            table.insert(actions, ACTIONS.KEI_MUTATEDWARG_FLAMETHROWER)
        end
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
