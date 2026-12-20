-- 动作系统共享辅助函数（供 scripts/kei/actions/* 模块复用）。
local CombatProtocolDefs = require("kei/protocols/combat")

local BatterySlots = require("kei/power/battery_slots")

local M = {}

local function IsCharger(inst)
    return inst ~= nil and inst.prefab == "kei_electrobank_charger_small"
end

local function IsEmptyElectrobank(item)
    return item ~= nil and item.prefab == "kei_emptyelectrobank"
end

local function IsFullElectrobank(item)
    return item ~= nil and item.prefab == "kei_electrobank"
end

local function GetChargerContentsState(charger)
    if charger ~= nil and charger._kei_charger_contents ~= nil then
        return charger._kei_charger_contents:value()
    end

    local container = charger ~= nil and charger.replica ~= nil
        and charger.replica.container or nil
    local input = container and container:GetItemInSlot(1)
    return container and ((input and input.replica.stackable:IsFull() and 1 or 0)
        + (container:GetItemInSlot(2) and 2 or 0)) or 0
end

local function CanDepositElectrobank(charger, item)
    local device = charger and BatterySlots.devices[charger.prefab]
    return device ~= nil and item ~= nil and item.prefab == device.input
        and not item.replica.inventoryitem:IsLockedInSlot()
        and GetChargerContentsState(charger) % 2 == 0
end

local ANALYSIS_BLACKLIST = {
    armorwagpunk = true,
    batnosehat = true,
    wagpunkhat = true,
    kei_rotor_surveyor = true,
    kei_rotor_survey_controller = true,
}

-- 需要兼容其他模组未加载的情况，因此这里只记录 prefab 名称，不主动
-- SpawnPrefab 或查询其他模组的物品定义。
local ANALYSIS_MOD_ITEM_BLACKLIST = {
    tbat_eq_shake_cup = true,
    blank_certificate = true,
    copy_blank_certificate = true,
}

local RECORDER_STATE = {
    idle = 0,
    recording = 1,
    complete = 2,
}

local function GetRecorderState(inst)
    if inst == nil then
        return RECORDER_STATE.idle
    end
    if inst._kei_recorder_state ~= nil then
        return inst._kei_recorder_state:value()
    end
    if inst.kei_state == "recording" then
        return RECORDER_STATE.recording
    elseif inst.kei_state == "complete" then
        return RECORDER_STATE.complete
    end
    return RECORDER_STATE.idle
end

-- 兼容可堆叠物品和单件物品的统一消耗函数。
local function ConsumeOne(item)
    if item == nil or not item:IsValid() then
        return
    end
    if item.components.stackable ~= nil then
        local one = item.components.stackable:Get()
        if one ~= nil then
            one:Remove()
        end
    else
        if item.components.inventoryitem ~= nil and item.components.inventoryitem.owner ~= nil then
            item.components.inventoryitem:RemoveFromOwner(true)
        end
        item:Remove()
    end
end

local function DeepCopyTable(value)
    if type(value) ~= "table" then
        return value
    end

    local result = {}
    for k, v in pairs(value) do
        result[DeepCopyTable(k)] = DeepCopyTable(v)
    end
    return result
end

local function Say(doer, key)
    -- 所有提示都走 Kei 的角色语音表，避免在动作里散落硬编码文本。
    if doer ~= nil and doer.components.talker ~= nil and STRINGS.CHARACTERS.KEI[key] ~= nil then
        doer.components.talker:Say(STRINGS.CHARACTERS.KEI[key])
    end
end

local function IsKei(doer)
    return doer ~= nil and doer:HasTag("kei")
end

local function IsNonInteractiveFx(inst)
    return inst ~= nil
        and (inst:HasTag("FX")
            or inst:HasTag("NOCLICK")
            or inst:HasTag("DECOR"))
end

local function IsDroneGroundStandby(drone)
    if drone == nil or not drone:IsValid() then
        return false
    end
    if drone.IsGroundStandby ~= nil then
        return drone:IsGroundStandby()
    end
    if drone.is_ground_standby ~= nil then
        return drone.is_ground_standby:value()
    end
    if drone.sg ~= nil then
        return drone.sg:HasStateTag("dormant")
    end
    return false
end

local function GetBlankCDBoundTarget(cd)
    if cd == nil then
        return nil
    end
    if cd.kei_bound_target ~= nil and cd.kei_bound_target:IsValid() then
        return cd.kei_bound_target
    end
    if cd.kei_bound_guid ~= nil then
        local target = Ents[cd.kei_bound_guid]
        if target ~= nil and target:IsValid() then
            cd.kei_bound_target = target
            return target
        end
    end
    return nil
end

local function GetCombatProtocolFromItem(item)
    if item == nil then
        return nil
    end

    -- 协议字段只在服务器实体上写入；客户端动作预览用 prefab 反查，保证右键动作能出现。
    if item.kei_combat_protocol ~= nil then
        return item.kei_combat_protocol
    end
    return CombatProtocolDefs.COMBAT_PROTOCOL_PREFABS ~= nil
        and CombatProtocolDefs.COMBAT_PROTOCOL_PREFABS[item.prefab]
        or nil
end

local function IsBlankCDReadyForNewBinding(cd)
    if cd == nil or not cd:HasTag("kei_blank_cd") then
        return false
    end
    if cd.kei_bound_prefab == nil then
        return true
    end

    local target = GetBlankCDBoundTarget(cd)
    local ready = target == nil or not target:IsValid()
    if ready and cd.ClearBoundTarget ~= nil then
        cd:ClearBoundTarget()
    end
    return ready
end

local function IsAnalysisBlacklisted(target)
    local prefab = target ~= nil and target.prefab or nil
    return prefab ~= nil
        and (ANALYSIS_BLACKLIST[prefab] == true or ANALYSIS_MOD_ITEM_BLACKLIST[prefab] == true)
end

local function IsPotentialAnalyzableEquipment(target)
    return target ~= nil
        and not IsAnalysisBlacklisted(target)
        and target.replica ~= nil
        and target.replica.equippable ~= nil
        and target.replica.stackable == nil
end

-- 原版 actions.lua 中的 HIGH_ACTION_PRIORITY / ArriveAnywhere 均为 local，这里显式提供等价定义。
local HIGH_ACTION_PRIORITY = 10
local function ArriveAnywhere()
    return true
end

M.HIGH_ACTION_PRIORITY = HIGH_ACTION_PRIORITY
M.ArriveAnywhere = ArriveAnywhere
M.IsCharger = IsCharger
M.IsEmptyElectrobank = IsEmptyElectrobank
M.IsFullElectrobank = IsFullElectrobank
M.GetChargerContentsState = GetChargerContentsState
M.CanDepositElectrobank = CanDepositElectrobank
M.ChargerCanReceiveEmptyBattery = function(inst, item)
    return IsCharger(inst) and CanDepositElectrobank(inst, item)
end
M.RECORDER_STATE = RECORDER_STATE
M.GetRecorderState = GetRecorderState
M.ConsumeOne = ConsumeOne
M.DeepCopyTable = DeepCopyTable
M.Say = Say
M.IsKei = IsKei
M.IsNonInteractiveFx = IsNonInteractiveFx
M.IsDroneGroundStandby = IsDroneGroundStandby
M.GetBlankCDBoundTarget = GetBlankCDBoundTarget
M.GetCombatProtocolFromItem = GetCombatProtocolFromItem
M.IsBlankCDReadyForNewBinding = IsBlankCDReadyForNewBinding
M.IsAnalysisBlacklisted = IsAnalysisBlacklisted
M.IsPotentialAnalyzableEquipment = IsPotentialAnalyzableEquipment

return M
