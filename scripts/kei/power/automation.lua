local Signal = require("kei/power/signal")
local Automation = {}

local function TintIndicator(inst, high)
    inst.AnimState:SetMultColour(high and 0.35 or 1, high and 1 or 0.35, 0.35, 1)
end

local function ShowSignalState(inst, high)
    local waiting = inst._kei_gate_remaining ~= nil and inst._kei_gate_remaining:value() > 0
    local animation = waiting and "waiting" or high and "on" or "off"
    if not inst.AnimState:IsCurrentAnimation(animation) then inst.AnimState:PlayAnimation(animation, true) end
end

function Automation.InitIndicator(inst, apply)
    inst._kei_signal_high = net_bool(inst.GUID, "kei.signal_high", "keisignaldirty")
    inst.ApplySignalColour = apply or TintIndicator
    inst:ListenForEvent("keisignaldirty", function(entity)
        entity:ApplySignalColour(entity._kei_signal_high:value())
    end)
    inst:DoTaskInTime(0, function(entity) entity:ApplySignalColour(entity._kei_signal_high:value()) end)
end

function Automation.InitNetwork(inst, kind)
    inst.kei_signal_type = kind
    if Signal.IsTimedGate(kind) then
        -- Illuminate the two lenses only, without adding world light.
        inst.AnimState:SetSymbolLightOverride("signal_lamp", 1)
        inst._kei_gate_remaining = net_ushortint(inst.GUID, "kei.gate_remaining", "keisignaldirty")
    end
    inst.kei_uses_signal_animation = Signal.IsTimedGate(kind) or kind == "not" or kind == "light"
        or kind == "time" or kind == "temperature" or kind == "cycle"
    Automation.InitIndicator(inst, inst.kei_uses_signal_animation and ShowSignalState or nil)
    if kind == "temperature" then
        inst._kei_temperature_centi = net_shortint(inst.GUID, "kei.temperature_centi")
    end
    if kind ~= "not" and kind ~= "light" then
        inst._kei_signal_settings = net_string(inst.GUID, "kei.signal_settings")
        inst:AddTag("kei_automation_configurable")
    end
end

function Automation.Publish(inst)
    if inst._kei_signal_settings ~= nil then
        inst._kei_signal_settings:set(json.encode(inst.kei_signal_settings or {}))
    end
end

function Automation.DescribeInput(inst)
    for _, route in pairs(inst.kei_signal_routes or {}) do
        if route.target_endpoint == inst then
            return inst.kei_power_work_signal and "自动化输入：绿色，允许工作" or "自动化输入：红色，暂停工作"
        end
    end
    return "自动化输入：未接信号线"
end

function Automation.Description(inst)
    local settings = inst.kei_signal_settings or {}
    local state = inst.kei_signal_output and "绿（开启）" or "红（关闭）"
    local kind = inst.kei_signal_type
    local rule = kind == "light" and "有光输出绿色，无光输出红色"
        or kind == "filter" and string.format("绿信号持续 %g 秒后放行，转红立即关闭", settings.delay or Signal.GATE_DEFAULT)
        or kind == "buffer" and string.format("绿信号立即放行，转红后保持 %g 秒", settings.delay or Signal.GATE_DEFAULT)
        or kind == "temperature" and string.format("环境温度高于 %.7g °C 输出绿色，否则输出红色", settings.threshold or Signal.TEMPERATURE_DEFAULT)
        or kind == "time" and string.format("每天 %.0f%% 至 %.0f%% 时段", (settings.start or 0.5) * 100, (settings.finish or 1) * 100)
        or kind == "cycle" and string.format("白天%s、黄昏%s、夜晚%s", Signal.CycleOutput(settings, "day") and "绿" or "红",
            Signal.CycleOutput(settings, "dusk") and "绿" or "红", Signal.CycleOutput(settings, "night") and "绿" or "红")
        or kind == "battery" and string.format("电量 ≤ %.8g%% 开启，≥ %.8g%% 关闭",
            (settings.low or Signal.BATTERY_LOW) * 100, (settings.high or Signal.BATTERY_HIGH) * 100)
        or "任一输入为绿则输出红；全部为红或无输入则输出绿"
    if inst._kei_gate_remaining ~= nil and inst._kei_gate_remaining:value() > 0 then
        rule = rule .. string.format("\n剩余 %.1f 秒", inst._kei_gate_remaining:value() / 10)
    end
    return rule .. "\n输出：" .. state .. "\n信号连接：先点发送端，再点接收端。"
end

function Automation.Load(inst, data)
    if data == nil then return end
    local settings = data.signal_settings
    if type(settings) == "table" then
        if inst.kei_signal_type == "battery" then Signal.Configure(inst, settings.low, settings.high)
        elseif inst.kei_signal_type == "cycle" then Signal.Configure(inst, settings.day, settings.dusk, settings.night)
        elseif inst.kei_signal_type == "time" then Signal.Configure(inst, settings.start, settings.finish)
        elseif inst.kei_signal_type == "temperature" then Signal.Configure(inst, settings.threshold)
        elseif Signal.IsTimedGate(inst.kei_signal_type) then Signal.Configure(inst, settings.delay) end
    end
    if Signal.IsTimedGate(inst.kei_signal_type) and type(data.gate_elapsed) == "number"
        and data.gate_elapsed >= 0 and data.gate_elapsed <= Signal.GATE_MAX then
        inst.kei_gate_elapsed = data.gate_elapsed
    end
    inst.kei_signal_output = data.signal_output == true
    Automation.Publish(inst)
end

return Automation
