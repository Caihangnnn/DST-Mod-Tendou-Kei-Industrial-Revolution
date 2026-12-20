local Recovery = require("kei/stats/recovery")

local Power = {}

-- 基础电量最大值（饱食度）
function Power.GetBaseMax()
    return TUNING.KEI_MAX_POWER or 120
end

-- 槽位属性加成（饱食度）
local function GetSlotBonus(unlocked_slots, initial_slots)
    local extra_slots = math.max(0, (unlocked_slots or initial_slots or 1) - (initial_slots or TUNING.KEI_PROTOCOL_SLOT_INITIAL or 1))
    return extra_slots * (TUNING.KEI_PROTOCOL_STAT_BONUS_PER_SLOT or TUNING.KEI_PROTOCOL_STAT_BONUS or 10)
end

-- 计算最大电量（饱食度）
function Power.GetMaxForSlots(unlocked_slots, initial_slots)
    return Power.GetBaseMax() + GetSlotBonus(unlocked_slots, initial_slots)
end

-- 配置电量（饱食度）
function Power.Configure(inst)
    local hunger = inst.components.hunger
    if hunger ~= nil then
        if hunger.SetPenalty2hm ~= nil then
            hunger.disable_penalty = true
            -- 为爽而虐在角色形态切换时直接复制惩罚值，绕过了禁用开关。
            inst:ListenForEvent("ms_playerseamlessswaped", function()
                hunger.penalty2hm = 0
            end)
        end
        hunger:SetMax(Power.GetBaseMax())
    end
end

-- 计算便携电池应回复的电量，参数为目标的最大电量。
function Power.GetBatteryRestoreAmount(max_power)
    local percent = math.max(0, tonumber(TUNING.KEI_BATTERY_RESTORE_PERCENT) or 0.33)
    return math.max(0, tonumber(max_power) or Power.GetBaseMax()) * percent
end

-- 食用电池回复电量（饱食度）
function Power.ApplyBattery(inst)
    if inst.components.hunger ~= nil then
        Recovery.ApplyHungerDelta(
            inst,
            Power.GetBatteryRestoreAmount(inst.components.hunger.max)
        )
    end
end

-- 薇诺娜电路每半秒供电一次。负载只连接选定的发电机。
function Power.MakeGeneratorLoad(onpower)
    local node = CreateEntity()
    node.entity:SetCanSleep(false)
    node.entity:AddTransform()
    node.persists = false
    node:AddTag("CLASSIFIED")
    node:AddTag("NOCLICK")
    node:AddComponent("circuitnode")
    node.components.circuitnode.connectsacrossplatforms = false
    node.components.circuitnode:ConnectTo(nil)
    node:AddComponent("powerload")
    node.components.powerload:SetLoad(3)
    node.AddBatteryPower = onpower
    return node
end

-- 返回是否充满以及实际用于回电的秒数，供便携机按用量扣除宝石余电。
function Power.ApplyGeneratorPower(inst, multiplier, duration)
    local hunger = inst.components.hunger
    local rate = TUNING.KEI_DORMANT_BATTERY_CHARGE_RATE * multiplier
    local amount = math.min(hunger.max - hunger.current, rate * (duration or .5))
    if amount > 0 then
        Recovery.ApplyHungerDelta(inst, amount, nil, true)
    end
    return hunger.current >= hunger.max, amount > 0 and amount / rate or 0
end

function Power.UpdateNoPowerState(inst, has_power_override)
    if inst.components.health == nil or inst.components.hunger == nil or inst.components.locomotor == nil then
        return
    end

    if inst.components.hunger.current <= 0 and not has_power_override then
        inst.components.locomotor:SetExternalSpeedMultiplier(inst, "kei_no_power", 0.1)
        if inst.sg ~= nil and inst.sg:HasStateTag("moving") then
            local damage = (TUNING.KEI_LOW_POWER_DAMAGE or 3) * (TUNING.KEI_SELF_REPAIR_PERIOD or 3)
            inst.components.health:DoDelta(-damage, true, "kei_no_power")
        end
    else
        inst.components.locomotor:RemoveExternalSpeedMultiplier(inst, "kei_no_power")
    end
end

return Power
