-- Signals are directed: first click is the sender, second click is the receiver.
-- Junctions OR their inputs; NOT inverts them. Feedback is rejected on connection.
local Signal = {}
Signal.BATTERY_LOW = 0.1
Signal.BATTERY_HIGH = 1
Signal.TEMPERATURE_MIN = -50
Signal.TEMPERATURE_MAX = 100
Signal.TEMPERATURE_DEFAULT = 30
Signal.GATE_MIN = 0.1
Signal.GATE_MAX = 200
Signal.GATE_DEFAULT = 5

local function Valid(inst)
    return inst ~= nil and inst:IsValid()
end

function Signal.CanConnect(source, target)
    local seen, queue, head = {}, { target }, 1
    while queue[head] ~= nil do
        local node = queue[head]
        head = head + 1
        if node == source then return false end
        if Valid(node) and not seen[node] then
            seen[node] = true
            for _, route in pairs(node.kei_signal_routes or {}) do
                if route.source == node then
                    table.insert(queue, route.target_endpoint)
                end
            end
        end
    end
    return true
end

local function SetVisual(inst, value)
    if inst._kei_signal_high ~= nil and inst._kei_signal_high:value() ~= value then
        inst._kei_signal_high:set(value)
        inst:ApplySignalColour(value)
    end
end

function Signal.IsTimeActive(time, first, last)
    if first < last then return time >= first and time < last end
    return time >= first or time < last
end

function Signal.CurrentCyclePhase()
    -- The cave clock advances cavephase while ambient phase stays at night.
    return TheWorld:HasTag("cave") and TheWorld.state.cavephase or TheWorld.state.phase
end

function Signal.CycleOutput(settings, phase)
    if type(settings[phase]) == "boolean" then return settings[phase] end
    return phase == "day"
end

function Signal.IsTimedGate(kind)
    return kind == "filter" or kind == "buffer"
end

function Signal.ValidDelay(seconds)
    return type(seconds) == "number" and seconds >= Signal.GATE_MIN and seconds <= Signal.GATE_MAX
        and seconds * 10 == math.floor(seconds * 10)
end

local function GateDelay(node)
    return node.kei_signal_settings and node.kei_signal_settings.delay or Signal.GATE_DEFAULT
end

-- Delay only one edge. Returning to the current output cancels a pending change.
-- During LoadPostPass the input graph is incomplete until the last wire is restored.
local function SampleGate(node, input, offset)
    local output = node.kei_signal_output == true
    if POPULATING then return output end
    local delayed_level = node.kei_signal_type == "filter"
    if input == output or input ~= delayed_level then
        node.kei_gate_elapsed = nil
        return input
    end
    -- The first partial tick also includes time before this edge was observed.
    node.kei_gate_elapsed = node.kei_gate_elapsed or -offset
    local remaining = GateDelay(node) - node.kei_gate_elapsed
    if remaining <= 1e-8 then
        node.kei_gate_elapsed = nil
        return input
    end
    return output, remaining
end

-- Advance only the portion of the grid step actually consumed. A zero-time
-- refresh may change the input or settings but never spends any of the delay.
function Signal.AdvanceGate(node, dt)
    local tenths = 0
    if node.kei_gate_elapsed ~= nil then
        node.kei_gate_elapsed = node.kei_gate_elapsed + dt
        local remaining = GateDelay(node) - math.max(0, node.kei_gate_elapsed)
        tenths = math.max(0, math.ceil(remaining * 10 - 1e-7))
    end
    local previous = node._kei_gate_remaining:value()
    if previous ~= tenths then
        node._kei_gate_remaining:set(tenths)
        if previous == 0 or tenths == 0 then node:ApplySignalColour(node.kei_signal_output) end
    end
end

local function Sample(node, input, offset)
    local kind = node.kei_signal_type
    local settings = node.kei_signal_settings or {}
    if kind == "not" then
        return not input
    elseif Signal.IsTimedGate(kind) then
        return SampleGate(node, input, offset)
    elseif kind == "light" then
        local x, y, z = node.Transform:GetWorldPosition()
        return TheSim:GetLightAtPoint(x, y, z) > 0
    elseif kind == "temperature" then
        local x, _, z = node.Transform:GetWorldPosition()
        local temperature = node.components ~= nil and node.components.temperature
        local value = temperature ~= nil and temperature:GetCurrent() or GetTemperatureAtXZ(x, z)
        -- The display is replicated to hundredths. Compare the original measurement.
        local reading = math.floor(value * 100 + .5)
        if node._kei_temperature_centi:value() ~= reading then
            node._kei_temperature_centi:set(reading)
        end
        return value > (settings.threshold or Signal.TEMPERATURE_DEFAULT)
    elseif kind == "cycle" then
        return Signal.CycleOutput(settings, Signal.CurrentCyclePhase())
    elseif kind == "time" then
        local time = TheWorld.state.time or 0
        local first, last = settings.start or 0.5, settings.finish or 1
        return Signal.IsTimeActive(time, first, last)
    elseif kind == "battery" then
        local level = node.kei_power_battery_level or 0
        local capacity = node.kei_power_battery_capacity or 1
        local charge = level / capacity
        local low, high = settings.low or Signal.BATTERY_LOW, settings.high or Signal.BATTERY_HIGH
        -- Fractional power ticks can leave an exact threshold a few floating-point steps away.
        local epsilon = math.min(1e-12, (high - low) / 4)
        if charge <= low + epsilon then return true end
        if charge >= high - epsilon then return false end
        return node.kei_signal_output == true
    end
    return input
end

function Signal.Refresh(devices, offset)
    local next_change = math.huge
    local nodes, queue, head = {}, {}, 1
    for _, device in pairs(devices) do
        if Valid(device) then table.insert(queue, device) end
    end
    -- A branch left behind after its transmitter is removed must turn red too.
    for node in pairs(TheWorld ~= nil and TheWorld._kei_signal_junctions or {}) do
        if Valid(node) then table.insert(queue, node) end
    end
    while queue[head] ~= nil do
        local node = queue[head]
        head = head + 1
        if Valid(node) and nodes[node] == nil then
            nodes[node] = { count = 0, input = false }
            for _, target in pairs(node.kei_signal_links or {}) do
                table.insert(queue, target)
            end
        end
    end
    for node, state in pairs(nodes) do
        for _, route in pairs(node.kei_signal_routes or {}) do
            if route.target_endpoint == node and nodes[route.source] ~= nil then
                state.count = state.count + 1
            end
        end
        state.connected = state.count > 0
    end
    queue, head = {}, 1
    for node, state in pairs(nodes) do
        if state.count == 0 then table.insert(queue, node) end
    end
    while queue[head] ~= nil do
        local node = queue[head]
        head = head + 1
        local state = nodes[node]
        state.visited = true
        local value, remaining = Sample(node, state.input, offset or 0)
        if remaining ~= nil then next_change = math.min(next_change, remaining) end
        node.kei_signal_output = value
        -- An unwired receiver is enabled. A wired receiver with no high input is off.
        node.kei_power_work_signal = not state.connected or state.input
        SetVisual(node, value)
        for _, route in pairs(node.kei_signal_routes or {}) do
            if route.source == node then
                if route.signal_colour ~= value then
                    for _, piece in ipairs(route.pieces or {}) do
                        if Valid(piece) then SetVisual(piece, value) end
                    end
                    route.signal_colour = value
                end
                local nextstate = nodes[route.target_endpoint]
                if nextstate ~= nil then
                    nextstate.input = nextstate.input or value
                    nextstate.count = nextstate.count - 1
                    if nextstate.count == 0 then table.insert(queue, route.target_endpoint) end
                end
            end
        end
    end
    -- A feedback loop has no valid input order. Disable its outputs.
    for node, state in pairs(nodes) do
        if not state.visited then
            node.kei_power_work_signal = false
            node.kei_signal_output = false
            node.kei_gate_elapsed = nil
            SetVisual(node, false)
        end
    end
    return next_change
end

function Signal.RegisterJunction(inst)
    local world = TheWorld
    world._kei_signal_junctions = world._kei_signal_junctions or {}
    world._kei_signal_junctions[inst] = true
    inst:ListenForEvent("onremove", function() world._kei_signal_junctions[inst] = nil end)
end

function Signal.Configure(inst, a, b, c)
    local kind = inst.kei_signal_type
    if kind == "cycle" then
        if type(a) ~= "boolean" or type(b) ~= "boolean" or type(c) ~= "boolean" then return false end
        inst.kei_signal_settings = { day = a, dusk = b, night = c }
        return true
    end
    if type(a) ~= "number" or a ~= a or a == math.huge or a == -math.huge then return false end
    if Signal.IsTimedGate(kind) then
        if not Signal.ValidDelay(a) then return false end
        inst.kei_signal_settings = { delay = a }
    elseif kind == "temperature" and a >= Signal.TEMPERATURE_MIN and a <= Signal.TEMPERATURE_MAX then
        inst.kei_signal_settings = { threshold = a }
    elseif type(b) == "number" and b == b and a >= 0 and b <= 1 then
        if kind == "time" and a < 1 and b >= 0 and a ~= b then
            inst.kei_signal_settings = { start = a, finish = b }
        elseif kind == "battery" and a < b then
            inst.kei_signal_settings = { low = a, high = b }
        else
            return false
        end
    else
        return false
    end
    return true
end

return Signal
