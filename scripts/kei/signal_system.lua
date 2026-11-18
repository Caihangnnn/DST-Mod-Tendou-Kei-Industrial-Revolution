-- Signals are directed: first click is the sender, second click is the receiver.
-- Junctions OR their inputs; NOT inverts them. Feedback is rejected on connection.
local Signal = {}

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

local function Sample(node, input)
    local kind = node.kei_signal_type
    local settings = node.kei_signal_settings or {}
    if kind == "not" then
        return not input
    elseif kind == "light" then
        local x, y, z = node.Transform:GetWorldPosition()
        local value = TheSim:GetLightAtPoint(x, y, z)
        local threshold = settings.threshold or 0.2
        -- Hysteresis avoids rapid switching at the threshold.
        return value >= threshold + (node.kei_signal_output and -0.02 or 0.02)
    elseif kind == "temperature" then
        local x, _, z = node.Transform:GetWorldPosition()
        local temperature = node.components ~= nil and node.components.temperature
        local value = temperature ~= nil and temperature:GetCurrent() or GetTemperatureAtXZ(x, z)
        return value >= (settings.threshold or 30) + (node.kei_signal_output and -1 or 1)
    elseif kind == "time" then
        local time = TheWorld.state.time or 0
        local first, last = settings.start or 0.5, settings.finish or 1
        if first < last then return time >= first and time < last end
        return time >= first or time < last
    elseif kind == "battery" then
        local level = node.kei_power_battery_level or 0
        local capacity = node.kei_power_battery_capacity or 1
        if level <= capacity * (settings.low or 0.1) then return true end
        if level >= capacity * (settings.high or 1) then return false end
        return node.kei_signal_output == true
    end
    return input
end

function Signal.Refresh(devices)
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
        local value = Sample(node, state.input)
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
    -- Corrupt or legacy feedback cannot leave machinery enabled by stale state.
    for node, state in pairs(nodes) do
        if not state.visited then
            node.kei_power_work_signal = false
            node.kei_signal_output = false
            SetVisual(node, false)
        end
    end
end

function Signal.RegisterJunction(inst)
    local world = TheWorld
    world._kei_signal_junctions = world._kei_signal_junctions or {}
    world._kei_signal_junctions[inst] = true
    inst:ListenForEvent("onremove", function() world._kei_signal_junctions[inst] = nil end)
end

function Signal.Configure(inst, a, b)
    if type(a) ~= "number" or a ~= a or a == math.huge or a == -math.huge then return false end
    local kind = inst.kei_signal_type
    if kind == "light" and a >= 0.02 and a <= 0.98 then
        inst.kei_signal_settings = { threshold = a }
    elseif kind == "temperature" and a >= -50 and a <= 100 then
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
