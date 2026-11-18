local Signal = require("kei/signal_system")
local Automation = {}

function Automation.InitIndicator(inst)
    inst._kei_signal_high = net_bool(inst.GUID, "kei.signal_high", "keisignaldirty")
    inst.ApplySignalColour = function(entity, value)
        entity.AnimState:SetMultColour(value and 0.35 or 1, value and 1 or 0.35, 0.35, 1)
    end
    inst:ListenForEvent("keisignaldirty", function(entity)
        entity:ApplySignalColour(entity._kei_signal_high:value())
    end)
    inst:DoTaskInTime(0, function(entity) entity:ApplySignalColour(entity._kei_signal_high:value()) end)
end

function Automation.InitNetwork(inst, kind)
    inst.kei_signal_type = kind
    Automation.InitIndicator(inst)
    if kind ~= "not" then
        inst._kei_signal_settings = net_string(inst.GUID, "kei.signal_settings")
        inst:AddTag("kei_automation_configurable")
    end
end

function Automation.Publish(inst)
    if inst._kei_signal_settings ~= nil then
        inst._kei_signal_settings:set(json.encode(inst.kei_signal_settings or {}))
    end
end

function Automation.Description(inst)
    local settings = inst.kei_signal_settings or {}
    local state = inst.kei_signal_output and "绿（开启）" or "红（关闭）"
    local kind = inst.kei_signal_type
    local rule = kind == "light" and string.format("光照 ≥ %.0f%%", (settings.threshold or 0.2) * 100)
        or kind == "temperature" and string.format("环境温度 ≥ %.0f°C", settings.threshold or 30)
        or kind == "time" and string.format("每天 %.0f%% 至 %.0f%% 时段", (settings.start or 0.5) * 100, (settings.finish or 1) * 100)
        or kind == "battery" and string.format("电量 ≤ %.0f%% 开启，≥ %.0f%% 关闭", (settings.low or 0.1) * 100, (settings.high or 1) * 100)
        or "任一输入为绿则输出红；全部为红或无输入则输出绿"
    return rule .. "\n输出：" .. state .. "\n信号连接：先点发送端，再点接收端。"
end

function Automation.Load(inst, data)
    if data == nil then return end
    local settings = data.signal_settings
    if type(settings) == "table" then
        if inst.kei_signal_type == "battery" then Signal.Configure(inst, settings.low, settings.high)
        elseif inst.kei_signal_type == "time" then Signal.Configure(inst, settings.start, settings.finish)
        else Signal.Configure(inst, settings.threshold) end
    end
    inst.kei_signal_output = data.signal_output == true
    Automation.Publish(inst)
end

return Automation
