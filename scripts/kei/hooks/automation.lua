local Signal = require("kei/power/signal")
local Automation = require("kei/power/automation")
local Power = require("kei/power/system")

local function CanConfigure(player, target)
    return player ~= nil and type(target) == "table" and target.IsValid ~= nil and target:IsValid()
        and target:HasTag("kei_automation_configurable") and not player:HasTag("playerghost")
        and not player:HasTag("kei_dormant") and player:GetDistanceSqToInst(target) <= 8 * 8
end

local control_screens = {
    time = "screens/kei_time_sensor_screen",
    cycle = "screens/kei_cycle_sensor_screen",
    temperature = "screens/kei_temperature_sensor_screen",
    battery = "screens/kei_automation_screen",
    filter = "screens/kei_logic_gate_screen",
    buffer = "screens/kei_logic_gate_screen",
}

AddClientModRPCHandler("TendouKei", "OpenAutomation", function(target)
    if target ~= nil and target:IsValid() and ThePlayer ~= nil then
        local screen = TheFrontEnd:GetActiveScreen()
        if screen ~= nil and screen.target == target then return end
        local path = control_screens[target.kei_signal_type]
        if path then TheFrontEnd:PushScreen(require(path)(ThePlayer, target)) end
    end
end)

local function IsSignalBit(value)
    return value == 0 or value == 1
end

AddModRPCHandler("TendouKei", "ConfigureAutomation", function(player, target, a, b, c)
    if not CanConfigure(player, target) then return end
    if target.kei_signal_type == "cycle" then
        -- DST delivers false RPC arguments as nil. Numeric bits preserve all three choices.
        if not (IsSignalBit(a) and IsSignalBit(b) and IsSignalBit(c)) then return end
        a, b, c = a == 1, b == 1, c == 1
    end
    -- Decimal text preserves exact thresholds and tenths of a second across RPCs.
    if (target.kei_signal_type == "temperature" or Signal.IsTimedGate(target.kei_signal_type))
        and type(a) == "string" then a = tonumber(a) end
    if target.kei_signal_type == "battery" and type(a) == "string" and type(b) == "string" then
        -- Send displayed percentages as text so RPC float rounding cannot shift a threshold.
        a, b = tonumber(a), tonumber(b)
        if a == nil or b == nil then return end
        a, b = a / 100, b / 100
    end
    if Signal.Configure(target, a, b, c) then
        Automation.Publish(target)
        Power.RefreshAll(0)
        if player.components.talker ~= nil then player.components.talker:Say("控制条件已更新。") end
    end
end)

local function OpenAutomation(act)
    if not CanConfigure(act.doer, act.target) then return false end
    SendModRPCToClient(CLIENT_MOD_RPC.TendouKei.OpenAutomation, act.doer.userid, act.target)
    return true
end
local action = AddAction("KEI_AUTOMATION_CONFIG", "设置控制条件", OpenAutomation)
action.rmb = true
action.priority = 2
AddStategraphActionHandler("wilson", ActionHandler(action, "doshortaction"))
AddStategraphActionHandler("wilson_client", ActionHandler(action, "doshortaction"))

local function AddSensorAction(id, label, kind)
    local open = AddAction(id, label, function(act)
        return act.target ~= nil and act.target.kei_signal_type == kind and OpenAutomation(act)
    end)
    open.priority = 2
    AddStategraphActionHandler("wilson", ActionHandler(open, "doshortaction"))
    AddStategraphActionHandler("wilson_client", ActionHandler(open, "doshortaction"))
end
AddSensorAction("KEI_CYCLE_SENSOR_OPEN", "设置周期", "cycle")
AddSensorAction("KEI_TIME_SENSOR_OPEN", "设置时段", "time")
AddSensorAction("KEI_TEMPERATURE_SENSOR_OPEN", "设置温度", "temperature")
AddSensorAction("KEI_BATTERY_OPEN", "设置电量阈值", "battery")
AddSensorAction("KEI_FILTER_OPEN", "设置过滤时间", "filter")
AddSensorAction("KEI_BUFFER_OPEN", "设置缓冲时间", "buffer")
