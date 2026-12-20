-- 便携电池充电机（kei_electrobank_charger_small）的充能进度、动画同步与供电状态逻辑。
local Power = require("kei/power/system")
local BatterySlots = require("kei/power/battery_slots")
local Cell = require("kei/power/cell_visual")

local ELECTROBANK_CHARGE_TIME = 60
local ELECTROBANK_METER_LEVELS = Cell.CHARGE_LEVELS
local ELECTROBANK_STOP_ANIMATION = "stop"
-- Completing a charge uses the post-working animation before entering the
-- charged idle state. Removing a battery goes directly to `off`.
local ELECTROBANK_COMPLETE_ANIMATION = "working_pst"

local function HasOutput(inst)
    return inst.components.container:GetItemInSlot(2) ~= nil
end

-- The small tolerance keeps exact 1/15 boundaries stable on net_float.
local function MeterLevel(progress)
    if progress >= 1 then return ELECTROBANK_METER_LEVELS end
    return math.min(ELECTROBANK_METER_LEVELS - 1, math.floor(progress * ELECTROBANK_METER_LEVELS + 1e-6))
end

local function SetChargerMeter(inst, progress)
    progress = math.max(0, math.min(1, progress or 0))
    inst.kei_electrobank_charge_progress = progress
    if inst._kei_charger_progress ~= nil
        and TheWorld ~= nil and TheWorld.ismastersim
    then
        inst._kei_charger_progress:set(progress)
    end

    if inst == nil or inst.AnimState == nil then
        return
    end

    -- The new dial lights individual segments of one shared sprite.
    local level = MeterLevel(progress)
    if TheNet:IsDedicated() or level == inst._kei_meter_level then return end
    Cell.ShowCharge(inst, level)
end

local function RefreshChargerMeter(inst)
    if inst == nil or inst._kei_charger_progress == nil then
        return
    end
    SetChargerMeter(inst, inst._kei_charger_progress:value())
end

local function StopChargerPostTask(inst)
    if inst.kei_electrobank_post_task ~= nil then
        inst.kei_electrobank_post_task:Cancel()
        inst.kei_electrobank_post_task = nil
    end
end

local function SetChargerAnimation(inst, animation)
    inst.kei_electrobank_animation = animation
    Cell.Play(inst, animation)
    if animation == "on" then
        SetChargerMeter(inst, 1)
    end
end

local function StopChargerAnimation(inst)
    if inst == nil or inst.AnimState == nil then
        return
    end

    SetChargerAnimation(inst, ELECTROBANK_STOP_ANIMATION)
end

local function PlayChargerCompleteAnimation(inst)
    if inst == nil or not inst:IsValid() then
        return
    end

    StopChargerPostTask(inst)
    SetChargerAnimation(inst, ELECTROBANK_COMPLETE_ANIMATION)
    inst.kei_electrobank_post_task = inst:DoTaskInTime(
        math.max(FRAMES, inst.AnimState:GetCurrentAnimationLength()),
        function(entity)
            entity.kei_electrobank_post_task = nil
            if not entity:IsValid() then
                return
            end

            if HasOutput(entity) then
                SetChargerAnimation(entity, "on")
            end
        end
    )
end

local RefreshChargerContents

local function StoreChargedBattery(inst)
    local stored = BatterySlots.ConvertOne(inst)
    if stored then
        RefreshChargerContents(inst, 0, true)
    end
    return stored
end

local function ChargeTick(inst, dt)
    -- Count only the intervals paid for by the circuit, including short green pulses.
    local progress = inst.kei_electrobank_charge_progress + dt / ELECTROBANK_CHARGE_TIME
    while progress >= 1 - 1e-8 do
        if not StoreChargedBattery(inst) or inst.kei_power_consumption <= 0 then return end
        progress = math.max(0, progress - 1)
    end
    if MeterLevel(progress) ~= MeterLevel(inst.kei_electrobank_charge_progress) then
        SetChargerMeter(inst, progress)
    else
        inst.kei_electrobank_charge_progress = progress
    end
end

local function ReevaluateChargerWorkState(inst)
    if inst.kei_power_consumption <= 0 then return end
    if inst.kei_electrobank_powered then
        SetChargerAnimation(inst, "working_loop")
    else
        if inst.kei_electrobank_animation ~= ELECTROBANK_STOP_ANIMATION then
            StopChargerAnimation(inst)
        end
    end
end

RefreshChargerContents = function(inst, progress, completed)
    local container = inst.components.container
    local input, output = container:GetItemInSlot(1), container:GetItemInSlot(2)
    -- Direct deposit and harvest need these two flags even when the container is closed.
    BatterySlots.UpdateState(inst)
    Cell.UpdateContents(inst)
    local was_charging = inst.kei_power_consumption > 0
    local can_charge = input ~= nil and (output == nil or not output.components.stackable:IsFull())
    inst.kei_power_consumption = can_charge and inst.kei_electrobank_power or 0
    if can_charge then
        StopChargerPostTask(inst)
        SetChargerMeter(inst, progress or (was_charging and inst.kei_electrobank_charge_progress) or 0)
    elseif output then
        SetChargerMeter(inst, 1)
        if completed then
            PlayChargerCompleteAnimation(inst)
        elseif inst.kei_electrobank_post_task == nil then
            SetChargerAnimation(inst, "on")
        end
    else
        StopChargerPostTask(inst)
        SetChargerMeter(inst, 0)
        SetChargerAnimation(inst, "off")
    end
    Power.RefreshAll(0)
    ReevaluateChargerWorkState(inst)
end

local function SetUpChargerContainer(inst)
    inst.OnPowerTick = ChargeTick
    BatterySlots.SetUp(inst, "kei_electrobank_charger_small", RefreshChargerContents)
    local container = inst.components.container
    container.onopenfn = function(entity) entity:PushEvent("kei_charger_opened") end
    container.onclosefn = function(entity) entity:PushEvent("kei_charger_closed") end
end

local function OnChargerPreLoad(inst, data)
    inst.kei_electrobank_loading = true
    local items = data and data.container and data.container.items
    if items and items[1] and items[1].prefab == "kei_electrobank" and not items[2] then
        items[2], items[1] = items[1], nil
    end
end

local function SetChargerPowered(inst, powered)
    powered = powered == true
    if inst.kei_electrobank_powered == powered then return end
    inst.kei_electrobank_powered = powered
    ReevaluateChargerWorkState(inst)
end

return {
    SetUpChargerContainer = SetUpChargerContainer,
    OnChargerPreLoad = OnChargerPreLoad,
    RefreshChargerContents = RefreshChargerContents,
    SetChargerMeter = SetChargerMeter,
    RefreshChargerMeter = RefreshChargerMeter,
    StopChargerPostTask = StopChargerPostTask,
    SetChargerPowered = SetChargerPowered,
}
