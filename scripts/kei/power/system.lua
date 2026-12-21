-- Shared circuit and wire routing model for the industrial power system.
--
-- Nodes use their actual world positions. A connection is represented by one
-- or two orthogonal logical segments. Long logical segments are rendered as
-- several repeated visual pieces, each placed at its own midpoint, following
-- the same geometric principle as the vanilla electric fence field.

local Power = {}
local Signal = require("kei/power/signal")

local function Links(inst, kind)
    return inst[kind == "signal" and "kei_signal_links" or "kei_power_links"] or {}
end

local function Routes(inst, kind)
    return inst[kind == "signal" and "kei_signal_routes" or "kei_power_routes"] or {}
end
local EPSILON = 0.001
local POWER_TICK_INTERVAL = 0.2
-- Connections are limited by the wall-grid distance on either axis.  A
-- diagonal route is still allowed, but neither its horizontal nor vertical
-- span may exceed this many wall cells.
Power.MAX_CONNECTION_GRID_DISTANCE = 32
Power.PETROL_GENERATOR_VISUAL_SCALE = 1.2
Power.GROUND_DEVICE_SCALES = {
    kei_logic_not = 0.5,
    kei_logic_filter = 0.5,
    kei_logic_buffer = 0.5,
}

-- Upright sensors still snap to the wall grid. The 252-unit base at 0.41
-- scale spans 0.69 world units. Keep the circle just inside its metal rim.
local sensor_base = { scale = 0.41, radius = 0.34, shadow = { 1.82, 0.85 } }
Power.SENSOR_BASES = {
    kei_sensor_light = sensor_base,
    kei_sensor_time = sensor_base,
    kei_sensor_cycle = sensor_base,
    kei_sensor_temperature = sensor_base,
}

-- Circular footprints in world units. Fit the base or feet, excluding
-- overhangs, moving arms and effects. Spacing for wire placement is separate.
local DEVICE_RADII = {
    kei_data_miner = 1.45,
    kei_disc_press = 1.24,
    kei_battery_synth = 1.2,
    kei_oil_well = 1.35,
    kei_generator_wood = 1.25,
    kei_solar_panel = 1.45,
    kei_sky_field = 1.02,
    kei_pulse_tower = 1.06,
    kei_em_turret = 1,
    kei_meteor_cannon = 1.04,
    kei_star_forge = 1.21,
    kei_wind_turbine = 0.65,
    kei_generator_petrol = 0.90,
    kei_generator_nuclear = 1.35,
    kei_electrobank_discharger_large = 1.30,
    kei_smartbattery = 0.75,
    kei_largebattery = 0.87,
    kei_dev_generator = 0.60,
    kei_batterysm = 0.65,
    kei_research_center = 1.20,
    kei_research_center2 = 1.45,
    kei_research_space = 1.50,
    kei_material_research_centre = 1.60,
    kei_electrobank_charger_small = 1.35,
    kei_floorlamp_bristle_blossom = 0.40,
    kei_space_heater = 0.65,
    kei_fanice = 1.20,
    kei_sun_lamp = 1.05,
    kei_rabbit_wheel = 1.35,
    kei_genetic_analysis_station = 1.40,
    kei_plant_projector = 0.90,
    kei_salt_lure = 0.65,
    kei_meat_lure = 0.65,
    kei_portable_generator = 1.05,
    kei_data_recorder = 0.65,
}

function Power.MakeDevicePhysics(inst, prefab)
    local sensor = Power.SENSOR_BASES[prefab]
    local radius = sensor and sensor.radius or assert(DEVICE_RADII[prefab], "Missing device radius for " .. prefab)
    inst:SetPhysicsRadiusOverride(radius)
    MakeObstaclePhysics(inst, radius)
    inst.Physics:SetDontRemoveOnSleep(true)
end

function Power.SetGroundDeviceVisual(inst)
    inst.Transform:SetFourFaced()
    inst.AnimState:SetOrientation(ANIM_ORIENTATION.OnGround)
    inst.AnimState:SetLayer(LAYER_BACKGROUND)
    -- Cover the wire ends and bends beneath the faceplate.
    inst.AnimState:SetSortOrder(2)
end

-- Prototype electrical quantities.  Energy is measured in watt-seconds, so a
-- 480W consumer removes 480 energy units per second from its circuit.
Power.DEFAULT_BATTERY_CAPACITY = 10000
Power.TEST_GENERATOR_POWER = 1000000
Power.ELECTROBANK_CHARGER_POWER = 480
-- Nodes and bends supply half a cell per arm. Artwork bleeds slightly
-- past each cell boundary to keep seams closed when zoomed out.
local HALF_CELL = 0.5

local function IsValid(inst)
    return inst ~= nil and inst.IsValid ~= nil and inst:IsValid()
end

local function GetTileCenter(pt)
    if pt == nil or TheWorld == nil or TheWorld.Map == nil then
        return nil
    end
    local x, y, z = TheWorld.Map:GetTileCenterPoint(pt.x, 0, pt.z)
    return Vector3(x, y or 0, z)
end

local function CopyPoint(x, z)
    return { x = x, z = z }
end

local function DistanceSquared(a, b)
    local dx = b.x - a.x
    local dz = b.z - a.z
    return dx * dx + dz * dz
end

local function GetDirection(from, to)
    local dx = to.x - from.x
    local dz = to.z - from.z
    if math.abs(dx) > EPSILON then
        return dx < 0 and "L" or "R"
    end
    return dz < 0 and "U" or "D"
end

local GetPoint

-- The atlas uses a canonical L/R/U/D order for every combination.
local function NodeShape(directions)
    local name = (directions.L and "L" or "") .. (directions.R and "R" or "")
        .. (directions.U and "U" or "") .. (directions.D and "D" or "")
    return name ~= "" and name or "None"
end

local function GetNodeAnimation(inst)
    if not IsValid(inst) or not inst.kei_power_is_node
        or inst.kei_power_node_type == "device"
    then
        return nil
    end

    local point = GetPoint(inst)
    if point == nil then
        return "None"
    end

    local directions = {}
    for _, target in pairs(Links(inst, inst.kei_power_wire_kind)) do
        if IsValid(target) then
            local direction
            local route = Routes(inst, inst.kei_power_wire_kind)[target.GUID]
            if route ~= nil and route.segments ~= nil
                and #route.segments > 0
            then
                -- Use the actual orthogonal route rather than the direct
                -- vector between endpoints.  A diagonal connection may turn
                -- first, so its node must show the same one-direction
                -- connector as the first/last straight wire piece.
                local is_route_source = route.source == inst
                if route.source == nil and route.start ~= nil then
                    is_route_source = math.abs(point.x - route.start.x) <= EPSILON
                        and math.abs(point.z - route.start.z) <= EPSILON
                end
                if is_route_source then
                    local first = route.segments[1]
                    direction = GetDirection(first.start, first.target)
                else
                    local last = route.segments[#route.segments]
                    direction = GetDirection(last.target, last.start)
                end
            else
                local target_point = GetPoint(target)
                if target_point ~= nil then
                    direction = GetDirection(point, target_point)
                end
            end
            if direction ~= nil then
                directions[direction] = true
            end
        end
    end

    return NodeShape(directions)
end

local function PreviewNodeShape(node, direction)
    local directions = { [direction] = true }
    local current = node.kei_power_wire_animation
    if type(current) == "string" then
        for arm in current:gmatch("[LRUD]") do
            directions[arm] = true
        end
    end
    return NodeShape(directions)
end

local function UpdateNodeAnimation(inst)
    local animation = GetNodeAnimation(inst)
    if animation == nil or inst.SetWireGeometry == nil then
        return
    end
    inst:SetWireGeometry(animation, 1, 0)
end

local function GetLineAnimation(from, to)
    return math.abs(to.x - from.x) > EPSILON and "LR" or "UD"
end

local function GetCornerAnimation(corner, start, target)
    return NodeShape({
        [GetDirection(corner, start)] = true,
        [GetDirection(corner, target)] = true,
    })
end

GetPoint = function(inst)
    if not IsValid(inst) then
        return nil
    end
    local x, _, z = inst.Transform:GetWorldPosition()
    return CopyPoint(x, z)
end

Power.GetGridPoint = GetPoint
Power.GetPoint = GetPoint

function Power.GetGridKey(x, z)
    return string.format("%.4f:%.4f", x, z)
end

function Power.IsDeviceTileOccupied(pt)
    local center = GetTileCenter(pt)
    if center == nil then
        return true
    end
    -- Multi-tile devices sit on the intersection rather than one tile centre.
    local entities = TheSim:FindEntities(center.x, 0, center.z, TILE_SCALE,
        { "kei_power_device" }, { "INLIMBO" })
    for _, entity in ipairs(entities) do
        if IsValid(entity) and entity:GetDistanceSqToPoint(center) < (entity.kei_power_tile_radius or .75) ^ 2 then
            return true
        end
    end
    return false
end

function Power.CanDeployDevice(item, pt, mouseover, deployer, rot)
    local center = GetTileCenter(pt)
    if center == nil or Power.IsDeviceTileOccupied(center) then
        return false
    end
    return TheWorld.Map:CanDeployAtPoint(center, item, mouseover)
end

function Power.GetDeviceTileCenter(pt)
    return GetTileCenter(pt)
end

local function FindPowerEndpointAtPoint(x, z, radius)
    local entities = TheSim:FindEntities(x, 0, z, radius or 0.7, { "kei_power_node" }, { "INLIMBO" })
    for _, entity in ipairs(entities) do
        if IsValid(entity) then
            return entity
        end
    end
end

Power.FindPowerEndpointAtPoint = FindPowerEndpointAtPoint

function Power.FindNodeAtPoint(x, z, radius)
    return FindPowerEndpointAtPoint(x, z, radius)
end

function Power.IsWireItem(inst)
    return IsValid(inst) and inst:HasTag("kei_power_wire_item")
end

function Power.GetWireSource(player)
    local classified = player and player.player_classified
    return classified and classified._kei_wire_source and classified._kei_wire_source:value()
end

local function IsCompatibleEndpoint(node, grade, wire_kind, as_source)
    if not IsValid(node) or not node:HasTag("kei_power_node") then
        return false
    end
    -- Bulk storage can receive a control signal, but cannot originate or relay it.
    if as_source and wire_kind == "signal" and node.prefab == "kei_largebattery" then
        return false
    end
    if node:HasTag("kei_signal_device") then
        return wire_kind == "signal"
    end
    if node:HasTag("kei_power_device") or node.kei_power_node_type == "device" then
        return true
    end

    local expected_type = wire_kind == "signal"
        and "signal"
        or (grade or "kei_utilities_electric")
    return node.kei_power_node_type == expected_type
end

Power.IsCompatibleEndpoint = IsCompatibleEndpoint

function Power.CanConnectNodes(source, target, grade, wire_kind)
    if not IsValid(source) or not IsValid(target) or source == target then
        return false
    end
    local source_point = GetPoint(source)
    local target_point = GetPoint(target)
    if source_point == nil or target_point == nil
        or math.abs(target_point.x - source_point.x)
            > Power.MAX_CONNECTION_GRID_DISTANCE + EPSILON
        or math.abs(target_point.z - source_point.z)
            > Power.MAX_CONNECTION_GRID_DISTANCE + EPSILON
    then
        return false
    end
    return IsCompatibleEndpoint(source, grade, wire_kind, true)
        and IsCompatibleEndpoint(target, grade, wire_kind)
end

function Power.SnapWallPoint(pt)
    if pt == nil then
        return nil
    end
    return Vector3(math.floor(pt.x) + 0.5, 0, math.floor(pt.z) + 0.5)
end

function Power.PositionAtWallPoint(inst, pt)
    if inst.Physics ~= nil then
        inst.Physics:SetCollides(false)
        inst.Physics:Teleport(pt.x, 0, pt.z)
        inst.Physics:SetCollides(true)
    else
        inst.Transform:SetPosition(pt.x, 0, pt.z)
    end
end

-- Place a node at the canonical wall-grid point selected by the player.  The
-- geometry of a connection is calculated from these two world-space
-- endpoints later, so this must match the point used by the placer/action.
function Power.PlaceNode(item, pt, grade, wire_kind)
    if not Power.IsWireItem(item) or pt == nil or TheWorld == nil or not TheWorld.ismastersim then
        return false
    end

    -- DEPLOYMODE.WALL makes the vanilla placer show a half-tile wall point,
    -- but this action is a custom RMB action and receives the raw mouse point.
    -- Snap again on the server so placement and saved connection geometry use
    -- exactly the same coordinates as vanilla walls.
    local snapped = Power.SnapWallPoint(pt)
    local x, z = snapped.x, snapped.z

    if FindPowerEndpointAtPoint(x, z, 0.7) ~= nil then
        return false
    end

    local is_signal = wire_kind == "signal"
    local node_prefab = item.kei_power_node_prefab
        or (is_signal and "kei_logic_wire_node" or "kei_power_wire_node")
    local node = SpawnPrefab(node_prefab)
    if node == nil then
        return false
    end

    -- Match vanilla wall/fence deployment.  Teleporting the active physics
    -- body keeps the visual transform and the collision body's world point
    -- in the same simulation position.
    Power.PositionAtWallPoint(node, snapped)
    node.kei_power_grade = grade or item.kei_power_grade or "kei_utilities_electric"
    node.kei_power_wire_kind = wire_kind or item.kei_power_wire_kind or "power"
    if node.SetPowerGrade ~= nil then
        node:SetPowerGrade(node.kei_power_grade)
    end
    node:PushEvent("onbuilt", { builder = nil, pos = Vector3(x, 0, z), deployable = item })

    if item.components ~= nil and item.components.stackable ~= nil then
        local one = item.components.stackable:Get()
        if one ~= nil then
            one:Remove()
        end
    else
        item:Remove()
    end
    return true
end

-- World coordinates are fixed even when the camera rotates. A tile-centred
-- machine owns both diagonals. Wall-grid sensors and gates stay single-pin.
function Power.GetDevicePorts(inst, kind, point)
    if not IsValid(inst) or not inst:HasTag("kei_power_device") then
        return nil
    end
    if inst:HasTag("kei_signal_device") and kind ~= "signal" then
        return nil
    end
    point = point or GetPoint(inst)
    local x, z = math.floor(point.x + HALF_CELL), math.floor(point.z + HALF_CELL)
    if math.abs(point.x - x) > EPSILON or math.abs(point.z - z) > EPSILON then
        return nil
    end
    local dz = kind == "signal" and -HALF_CELL or HALF_CELL
    return {
        CopyPoint(x - HALF_CELL, z - dz),
        CopyPoint(x + HALF_CELL, z + dz),
    }
end

local function SelectPorts(from, to, kind)
    local a, b = GetPoint(from), GetPoint(to)
    local starts = Power.GetDevicePorts(from, kind, a)
    local ends = Power.GetDevicePorts(to, kind, b)
    if not starts and not ends then
        return a, b, false, false
    end

    -- Prefer straight runs, then the shortest Manhattan distance. On ties,
    -- use opposite lanes for parallel power and signal runs between machines.
    local along_x = math.abs(b.x - a.x) >= math.abs(b.z - a.z)
    local best_start, best_end, best_turns, best_length, best_lane
    local targets = ends or { b }
    for _, start in ipairs(starts or { a }) do
        for _, target in ipairs(targets) do
            local dx, dz = math.abs(target.x - start.x), math.abs(target.z - start.z)
            if dx <= Power.MAX_CONNECTION_GRID_DISTANCE + EPSILON
                and dz <= Power.MAX_CONNECTION_GRID_DISTANCE + EPSILON then
                local turns = dx > EPSILON and dz > EPSILON and 1 or 0
                local length = dx + dz
                local lane = along_x and start.z + target.z or start.x + target.x
                if kind == "signal" then lane = -lane end
                if not best_start or turns < best_turns
                    or (turns == best_turns and (length < best_length
                        or (length == best_length and lane < best_lane))) then
                    best_start, best_end = start, target
                    best_turns, best_length, best_lane = turns, length, lane
                end
            end
        end
    end
    return best_start, best_end, starts ~= nil, ends ~= nil
end

-- A hollow machine can take its leads underground at the rim. A junction
-- placed inside the rim still needs a visible, removable connection.
local function WireCover(device, other)
    local radius = device.kei_wire_cover_radius
    if radius and device:GetDistanceSqToInst(other) > radius * radius then
        local center = GetPoint(device)
        center.radius_sq = radius * radius
        return center
    end
end

local function InsideCover(cover, pt)
    return cover and DistanceSquared(cover, pt) < cover.radius_sq
end

-- Keep the real entities as graph endpoints. Only the visual path uses pins.
function Power.BuildPath(from, to, wire_kind)
    if not IsValid(from) or not IsValid(to) or from == to then
        return nil
    end
    local kind = wire_kind or from.kei_power_wire_kind or to.kei_power_wire_kind or "power"
    local start, target, start_port, end_port = SelectPorts(from, to, kind)
    if not start or not target then return nil end

    local dx = target.x - start.x
    local dz = target.z - start.z
    local route = {
        start = start,
        target = target,
        source = from,
        target_endpoint = to,
        wire_kind = kind,
        start_port = start_port,
        end_port = end_port,
        start_cover = WireCover(from, to),
        end_cover = WireCover(to, from),
        segments = {},
    }

    if math.abs(dx) <= EPSILON and math.abs(dz) <= EPSILON then
        return route
    end
    if math.abs(dx) <= EPSILON or math.abs(dz) <= EPSILON then
        table.insert(route.segments, {
            start = CopyPoint(start.x, start.z),
            target = CopyPoint(target.x, target.z),
            animation = GetLineAnimation(start, target),
            rotation = 0,
        })
        return route
    end

    local horizontal_first = math.abs(dx) >= math.abs(dz)
    -- Prefer the bend that follows the longer axis.  Both candidates are
    -- valid Manhattan paths; this one minimizes the visually dominant run
    -- changing direction and remains deterministic on equal lengths.
    local corner = horizontal_first
        and CopyPoint(target.x, start.z)
        or CopyPoint(start.x, target.z)
    if not InsideCover(route.start_cover, corner) and not InsideCover(route.end_cover, corner) then
        route.corner = corner
        route.corner_animation = GetCornerAnimation(corner, start, target)
    end

    table.insert(route.segments, {
        start = CopyPoint(start.x, start.z),
        target = CopyPoint(corner.x, corner.z),
        animation = GetLineAnimation(start, corner),
        rotation = 0,
    })
    table.insert(route.segments, {
        start = CopyPoint(corner.x, corner.z),
        target = CopyPoint(target.x, target.z),
        animation = GetLineAnimation(corner, target),
        rotation = 0,
    })
    return route
end

local function SegmentLength(segment)
    return math.sqrt(DistanceSquared(segment.start, segment.target))
end

local function AddWirePiece(pieces, point, animation, scale)
    table.insert(pieces, {
        start = CopyPoint(point.x, point.z),
        target = CopyPoint(point.x, point.z),
        animation = animation,
        rotation = 0,
        scale = scale or 1,
    })
end

-- A short lead sits behind the pin and runs under the device footprint.
-- Its diagonal is local to the machine and does not form a crossing.
local function AddDeviceLead(pieces, device, port)
    local center = GetPoint(device)
    local dx, dz = port.x - center.x, port.z - center.z
    table.insert(pieces, {
        start = center, target = port, animation = "LR",
        rotation = dx * dz > 0 and -45 or 45,
        scale = math.sqrt(dx * dx + dz * dz),
    })
end

-- Distance along an axis-aligned run from a covered pin or bend to the rim.
-- If the entire leg is hidden, the cut extends beyond the end of the leg.
local function CoveredLength(cover, a, b)
    if not InsideCover(cover, a) then return end
    local dx, dz = cover.x - a.x, cover.z - a.z
    if math.abs(b.x - a.x) > EPSILON then
        return math.sqrt(cover.radius_sq - dz * dz) + (b.x > a.x and dx or -dx)
    end
    return math.sqrt(cover.radius_sq - dx * dx) + (b.z > a.z and dz or -dz)
end

-- Real nodes draw their own arms. Virtual ports use a route-owned terminal
-- so the first and last pieces also sit on wall cells, including one-cell runs.
function Power.GetVisualSegments(route, grade, wire_kind, preview)
    local pieces = {}
    if route == nil or route.segments == nil then return pieces end
    local start_pin = route.start_port and not route.start_cover
    local end_pin = route.end_port and not route.end_cover
    if start_pin then AddDeviceLead(pieces, route.source, route.start) end
    if end_pin then AddDeviceLead(pieces, route.target_endpoint, route.target) end
    if #route.segments == 0 then return pieces end
    local first, last = route.segments[1], route.segments[#route.segments]
    local start_node = route.source and route.source.kei_power_is_node
    local end_node = route.target_endpoint and route.target_endpoint.kei_power_is_node
    if start_pin then
        AddWirePiece(pieces, route.start, GetDirection(first.start, first.target), 1)
    elseif preview and start_node then
        local arm = GetDirection(first.start, first.target)
        AddWirePiece(pieces, route.start, PreviewNodeShape(route.source, arm), 1)
    end
    if end_pin then
        AddWirePiece(pieces, route.target, GetDirection(last.target, last.start), 1)
    elseif preview and end_node then
        local arm = GetDirection(last.target, last.start)
        AddWirePiece(pieces, route.target, PreviewNodeShape(route.target_endpoint, arm), 1)
    end
    for _, segment in ipairs(route.segments) do
        local length = SegmentLength(segment)
        local head = (segment ~= first or start_node or route.start_port) and HALF_CELL or 0
        local tail = (segment ~= last or end_node or route.end_port) and HALF_CELL or 0
        local left = CoveredLength(route.start_cover, segment.start, segment.target) or head
        local right = length - (CoveredLength(route.end_cover, segment.target, segment.start) or tail)
        local span = length - head - tail
        if span > EPSILON and right - left > EPSILON then
            -- Off-grid devices can leave a fractional cell. Divide the exposed
            -- span evenly so both ends meet without stretching the bend.
            local count = math.max(1, math.floor(span + 0.5))
            local scale = span / count
            for i = 1, count do
                -- Crop only the boundary pieces so crossings keep their wall cells.
                local lo = i == 1 and left or math.max(left, head + (i - 1) * scale)
                local hi = i == count and right or math.min(right, head + i * scale)
                if hi - lo > EPSILON then
                    local t = (lo + hi) * .5 / length
                    AddWirePiece(pieces, {
                        x = segment.start.x + (segment.target.x - segment.start.x) * t,
                        z = segment.start.z + (segment.target.z - segment.start.z) * t,
                    }, segment.animation, hi - lo)
                end
            end
        end
    end
    return pieces
end

-- Independent straight runs in the same cell stay electrically separate.
-- Lift the horizontal run until the last vertical run is removed.
local crossings = {}

local function RefreshCrossing(cell)
    local bridge = false
    for _, axis in pairs(cell) do
        if axis == "UD" then
            bridge = true
            break
        end
    end
    local animation = bridge and "LR_UD_Bridge" or "LR"
    for piece, axis in pairs(cell) do
        if axis == "LR" and IsValid(piece) and piece.kei_power_wire_animation ~= animation then
            piece:SetWireGeometry(animation, piece.kei_power_wire_length, 0)
        end
    end
end

local function UntrackCrossing(piece)
    local key = piece.kei_wire_cell
    local cell = crossings[key]
    cell[piece] = nil
    if next(cell) then
        RefreshCrossing(cell)
    else
        crossings[key] = nil
    end
end

local function TrackCrossing(piece, segment)
    local axis = segment.animation
    if (segment.rotation or 0) ~= 0 or (axis ~= "LR" and axis ~= "UD") then return end
    local key = Power.GetGridKey(segment.start.x, segment.start.z)
    local cell = crossings[key]
    if cell == nil then
        crossings[key] = { [piece] = axis }
    else
        cell[piece] = axis
        RefreshCrossing(cell)
    end
    piece.kei_wire_cell = key
    piece:ListenForEvent("onremove", UntrackCrossing)
end

local function SpawnWirePiece(segment, grade, route, wire_kind)
    local piece = SpawnPrefab(wire_kind == "signal"
        and "kei_logic_wire_segment"
        or "kei_power_wire_segment")
    if piece == nil then
        return nil
    end

    piece.Transform:SetPosition(
        (segment.start.x + segment.target.x) * 0.5,
        0,
        (segment.start.z + segment.target.z) * 0.5
    )
    piece.kei_power_grade = grade or "kei_utilities_electric"
    piece.kei_power_wire_kind = wire_kind or "power"
    -- All visual pieces keep a reference to their logical route.  The
    -- reference lets hammering any repeated straight piece remove the whole
    -- connection instead of only the clicked sprite.
    piece.kei_power_route = route
    if piece.SetPowerGrade ~= nil then
        piece:SetPowerGrade(piece.kei_power_grade)
    end
    if piece.SetWireKind ~= nil then
        piece:SetWireKind(piece.kei_power_wire_kind)
    end
    if piece.SetWireGeometry ~= nil then
        piece:SetWireGeometry(segment.animation, segment.scale or 1, segment.rotation or 0)
    else
        piece.AnimState:PlayAnimation(segment.animation, true)
    end
    TrackCrossing(piece, segment)
    return piece
end

local function SetDevicePowered(inst, powered)
    if IsValid(inst) and inst.SetPowerState ~= nil then
        inst:SetPowerState(powered == true)
    end
end

local function GetConnectedComponent(start)
    local component = {}
    local queue = { start }
    local seen = {}
    local head = 1
    while queue[head] ~= nil do
        local endpoint = queue[head]
        head = head + 1
        if IsValid(endpoint) and not seen[endpoint.GUID] then
            seen[endpoint.GUID] = true
            table.insert(component, endpoint)
            for _, target in pairs(endpoint.kei_power_links or {}) do
                if IsValid(target) and not seen[target.GUID] then
                    table.insert(queue, target)
                end
            end
        end
    end
    return component
end

local function GetGeneratorRunTime(generator)
    if generator.RefillDischarger then generator:RefillDischarger() end
    local fueled = generator.components.fueled
    if fueled == nil then
        return math.huge
    end
    local available = fueled.currentfuel
    if generator.kei_power_slot_fuel ~= nil then
        local _, count = generator.components.container:Has(generator.kei_power_slot_fuel, 1)
        available = available + count * fueled.maxfuel
    end
    if available <= 1e-8 then
        return 0
    end
    return generator.kei_power_fuel_rate > 0 and available / generator.kei_power_fuel_rate or math.huge
end

local function ConsumeGeneratorFuel(generator, dt)
    local fueled = generator.components ~= nil and generator.components.fueled or nil
    if fueled == nil or dt == nil or dt <= 0 then
        return
    end
    local amount = (generator.kei_power_fuel_rate or 0) * dt
    if amount <= 0 then return end
    -- The fueled component holds the opened barrel. Keep sealed barrels in the slot
    -- until this paid interval actually needs them, even when it spans several barrels.
    local item = generator.kei_power_slot_fuel
    local deficit = amount - fueled.currentfuel
    if item ~= nil and deficit > 1e-8 then
        local container = generator.components.container
        local _, count = container:Has(item, 1)
        local barrels = math.min(count, math.ceil((deficit - 1e-8) / fueled.maxfuel))
        container:ConsumeByName(item, barrels)
        amount = amount - barrels * fueled.maxfuel
    end
    fueled:DoDelta(-amount)
end

local function UpdateBatteryVisual(inst)
    if not IsValid(inst) or inst.kei_power_battery_empty_animation == nil then
        return
    end
    local level = inst.kei_power_battery_level or 0
    local animation = level <= EPSILON
        and inst.kei_power_battery_empty_animation
        or inst.kei_power_battery_full_animation
    if animation ~= nil and inst.AnimState ~= nil then
        inst.AnimState:PlayAnimation(animation, true)
    end
end

local function SetBatteryLevel(inst, amount)
    if not IsValid(inst) or inst.kei_power_battery_capacity == nil then
        return
    end
    inst.kei_power_battery_level = math.max(0, math.min(
        inst.kei_power_battery_capacity, amount or 0))
    if inst._kei_battery_level ~= nil then
        inst._kei_battery_level:set(inst.kei_power_battery_level)
    end
    UpdateBatteryVisual(inst)
end

Power.WIRE_CAPACITY = {
    kei_utilities_electric = 1000,
    kei_utilities_electric_conduct = 4000,
    kei_utilities_electric_conduct_hiwatt = 20000,
}

local function GetCircuits()
    if Power._circuits ~= nil then return Power._circuits end
    local visited, circuits = {}, {}
    for _, device in pairs(Power._devices) do
        if IsValid(device) and not visited[device] then
            local circuit = { devices = {}, wire_capacity = math.huge }
            for _, node in ipairs(GetConnectedComponent(device)) do
                visited[node] = true
                if node:HasTag("kei_power_device") then table.insert(circuit.devices, node) end
                for _, route in pairs(node.kei_power_routes or {}) do
                    circuit.wire_capacity = math.min(circuit.wire_capacity, Power.WIRE_CAPACITY[route.grade] or math.huge)
                end
            end
            table.sort(circuit.devices, function(a, b) return a.GUID < b.GUID end)
            table.insert(circuits, circuit)
        end
    end
    Power._circuits = circuits
    return circuits
end

function Power.DescribeCircuit(inst)
    local circuit = inst.kei_power_circuit
    if circuit == nil or next(inst.kei_power_links or {}) == nil then return "未连接电线" end
    local status = circuit.overload and "线路过载，整网停机" or (circuit.working and "供电正常" or "供电不足，整网停机")
    return string.format("%s | 机组输出 %.0f W / 可发 %.0f W | 负载 %.0f W / 线路上限 %.0f W | 储电 %.0f / %.0f J",
        status, circuit.generation, circuit.available_generation, circuit.demand, circuit.wire_capacity,
        circuit.energy, circuit.capacity)
end

local function MeasureCircuit(circuit)
    local generators, batteries, powered = {}, {}, {}
    local generation, demand, energy, capacity = 0, 0, 0, 0
    local run_time = math.huge
    for _, device in ipairs(circuit.devices) do
        if next(device.kei_power_links or {}) ~= nil then
            local enabled = device.kei_power_work_signal ~= false
            local generated = math.max(0, device.kei_power_generation or 0)
            local consumed = math.max(0, device.kei_power_consumption or 0)
            if enabled and generated > 0 then
                local duration = GetGeneratorRunTime(device)
                local availability = device.GetGenerationAvailability ~= nil and device:GetGenerationAvailability() or 1
                if duration > 0 and availability > 0 then
                    table.insert(generators, device)
                    powered[device] = true
                    generation = generation + generated * availability
                    run_time = math.min(run_time, duration)
                end
            end
            if enabled and consumed > 0 then
                powered[device] = true
                demand = demand + consumed
                if device.GetPowerWorkRemaining then
                    local remaining = device:GetPowerWorkRemaining()
                    if remaining > 0 then run_time = math.min(run_time, remaining) end
                end
            end
            if enabled and (device.kei_power_battery_capacity or 0) > 0 then
                table.insert(batteries, device)
                energy = energy + (device.kei_power_battery_level or 0)
                capacity = capacity + device.kei_power_battery_capacity
            end
        end
    end
    circuit.generators, circuit.batteries, circuit.powered = generators, batteries, powered
    circuit.demand, circuit.energy, circuit.capacity = demand, energy, capacity
    circuit.overload = demand > circuit.wire_capacity + EPSILON
    circuit.working = not circuit.overload and (demand <= generation + EPSILON or energy > 1e-8)
    circuit.available_generation = generation
    circuit.generation = circuit.working and generation or 0
    circuit.battery_power = 0
    if not circuit.working then return math.huge end

    local surplus = generation - demand
    if surplus < -EPSILON then
        circuit.battery_power = surplus
        run_time = math.min(run_time, energy / -surplus)
    elseif surplus > EPSILON and capacity - energy > 1e-8 then
        circuit.battery_power = math.min(surplus, math.max(0, circuit.wire_capacity - demand))
        if circuit.battery_power > 0 then
            run_time = math.min(run_time, (capacity - energy) / circuit.battery_power)
        end
    end
    return run_time
end

local function AdvanceCircuit(circuit, dt)
    local delta = math.clamp(circuit.battery_power * dt, -circuit.energy, circuit.capacity - circuit.energy)
    local remaining = delta
    -- Wiring and on-load refreshes recompute the circuit without advancing time.
    -- Show its direction on the first eligible battery without transferring joules.
    local pending = dt == 0 and circuit.battery_power or 0
    for _, battery in ipairs(circuit.batteries) do
        local level = battery.kei_power_battery_level or 0
        local change = remaining > 0 and math.min(remaining, battery.kei_power_battery_capacity - level)
            or -math.min(-remaining, level)
        if change ~= 0 then SetBatteryLevel(battery, level + change) end
        local flow = change
        if (pending > 0 and level < battery.kei_power_battery_capacity)
            or (pending < 0 and level > 0) then
            flow, pending = pending, 0
        end
        battery.kei_power_discharging = flow < 0
        circuit.powered[battery] = flow ~= 0
        remaining = remaining - change
    end
    if circuit.working then
        for _, generator in ipairs(circuit.generators) do
            ConsumeGeneratorFuel(generator, dt)
        end
    end
    circuit.energy = circuit.energy + delta
    for _, device in ipairs(circuit.devices) do
        local active = circuit.working and circuit.powered[device] == true
        device.kei_power_circuit = circuit
        SetDevicePowered(device, active)
        if dt > 0 and active and device.OnPowerTick ~= nil then
            device:OnPowerTick(dt)
        end
    end
end

Power._devices = {}

function Power.RegisterDevice(inst)
    if not IsValid(inst) or TheWorld == nil or not TheWorld.ismastersim then
        return
    end
    if Power._world ~= TheWorld then
        Power._world, Power._devices, Power._refresh_task = TheWorld, {}, nil
    end
    Power._devices[inst.GUID] = inst
    Power._circuits = nil
    if Power._refresh_task == nil and TheWorld ~= nil then
        Power._refresh_task = TheWorld:DoPeriodicTask(POWER_TICK_INTERVAL,
            function()
                Power.RefreshAll(POWER_TICK_INTERVAL)
            end)
    end
    inst:ListenForEvent("onremove", function(entity)
        Power._devices[entity.GUID] = nil
        Power.DisconnectAll(entity)
        if next(Power._devices) == nil and Power._refresh_task ~= nil then
            Power._refresh_task:Cancel()
            Power._refresh_task = nil
        end
    end)
end

local function RefreshPowerStep(dt, offset)
    local next_change = Signal.Refresh(Power._devices, offset)
    -- Split at a timed gate edge just like a battery boundary, including an
    -- edge exactly at the end of the tick despite fractional second rounding.
    if next_change > dt and next_change - dt < 1e-8 then next_change = dt end
    for _, device in pairs(Power._devices) do
        if IsValid(device) and device.components.kei_researchstation ~= nil then
            device.components.kei_researchstation:Prepare()
        end
    end
    -- Re-evaluate all signals and loads when a running generator stops or a battery reaches a limit.
    local circuits = GetCircuits()
    for _, circuit in ipairs(circuits) do
        next_change = math.min(next_change, MeasureCircuit(circuit))
    end
    local step = math.min(dt, next_change)
    for _, circuit in ipairs(circuits) do
        AdvanceCircuit(circuit, step)
    end
    -- Research advances using the exact interval already paid for by its station.
    for _, device in pairs(Power._devices) do
        if IsValid(device) then
            if device._kei_gate_remaining ~= nil then Signal.AdvanceGate(device, step) end
            if device.components.kei_researchstation ~= nil then
                device.components.kei_researchstation:Advance(step)
            end
        end
    end
    return dt - step, dt >= next_change
end

function Power.RefreshAll(dt)
    if Power._refreshing then return end
    Power._refreshing = true
    local remaining = math.max(0, dt or 0)
    -- A new input may arrive between periodic ticks. Only a newly observed
    -- edge needs the partial-tick offset. Later substeps start at exact boundaries.
    local next_tick = Power._refresh_task and Power._refresh_task:NextTime()
    local offset = next_tick and math.clamp(POWER_TICK_INTERVAL - (next_tick - GetTime()), 0, POWER_TICK_INTERVAL) or 0
    local reached_limit
    repeat
        remaining, reached_limit = RefreshPowerStep(remaining, offset)
        offset = 0
    until not reached_limit
    Power._refreshing = nil
end

local function RemoveRoutePieces(route)
    if route == nil or route.pieces == nil then
        return
    end
    for _, piece in ipairs(route.pieces) do
        if IsValid(piece) then
            piece:Remove()
        end
    end
    route.pieces = nil
end

function Power.DisconnectNodes(source, target, kind)
    if not IsValid(source) or not IsValid(target) then return false end
    kind = kind or "power"
    local route = Routes(source, kind)[target.GUID]
    if route == nil then return false end
    RemoveRoutePieces(route)
    Routes(source, kind)[target.GUID] = nil
    Routes(target, kind)[source.GUID] = nil
    Links(source, kind)[target.GUID] = nil
    Links(target, kind)[source.GUID] = nil
    if kind == "power" then Power._circuits = nil end
    UpdateNodeAnimation(source)
    UpdateNodeAnimation(target)
    Power.RefreshAll(0)
    return true
end

function Power.DisconnectRoute(route)
    return route ~= nil and Power.DisconnectNodes(route.source, route.target_endpoint, route.wire_kind)
end

function Power.DisconnectAll(inst)
    if inst == nil then return end
    for _, kind in ipairs({ "power", "signal" }) do
        local routes = {}
        for _, route in pairs(Routes(inst, kind)) do table.insert(routes, route) end
        for _, route in ipairs(routes) do
            -- onremove may run after IsValid becomes false: clear both endpoints.
            RemoveRoutePieces(route)
            local other = route.source == inst and route.target_endpoint or route.source
            if IsValid(other) then
                Routes(other, kind)[inst.GUID] = nil
                Links(other, kind)[inst.GUID] = nil
                UpdateNodeAnimation(other)
            end
        end
    end
    inst.kei_power_links, inst.kei_power_routes = {}, {}
    inst.kei_signal_links, inst.kei_signal_routes = {}, {}
    Power._circuits = nil
    Power.RefreshAll(0)
end

function Power.ConnectNodes(source, target, grade, wire_kind)
    local kind = wire_kind or source.kei_power_wire_kind or "power"
    if not Power.CanConnectNodes(source, target, grade, kind)
        or Links(source, kind)[target.GUID] ~= nil
        or (kind == "signal" and not Signal.CanConnect(source, target))
    then
        return false
    end
    local route = Power.BuildPath(source, target, kind)
    if route == nil then return false end
    local build = kind == "signal" and "kei_logic_wires"
        or (grade or source.kei_power_grade or "kei_utilities_electric")
    route.grade, route.pieces = build, {}
    for _, segment in ipairs(Power.GetVisualSegments(route, build, kind)) do
        local piece = SpawnWirePiece(segment, build, route, kind)
        if piece == nil then RemoveRoutePieces(route); return false end
        table.insert(route.pieces, piece)
    end
    if route.corner ~= nil then
        local corner = SpawnWirePiece({
            start = route.corner, target = route.corner,
            animation = route.corner_animation, scale = 1,
        }, build, route, kind)
        if corner == nil then RemoveRoutePieces(route); return false end
        table.insert(route.pieces, corner)
    end
    local linkkey = kind == "signal" and "kei_signal_links" or "kei_power_links"
    local routekey = kind == "signal" and "kei_signal_routes" or "kei_power_routes"
    source[linkkey], target[linkkey] = source[linkkey] or {}, target[linkkey] or {}
    source[routekey], target[routekey] = source[routekey] or {}, target[routekey] or {}
    source[linkkey][target.GUID], target[linkkey][source.GUID] = target, source
    source[routekey][target.GUID], target[routekey][source.GUID] = route, route
    if kind == "power" then Power._circuits = nil end
    UpdateNodeAnimation(source)
    UpdateNodeAnimation(target)
    Power.RefreshAll(0)
    return true
end

function Power.SaveConnections(inst, data)
    local connections, refs = {}, {}
    for _, kind in ipairs({ "power", "signal" }) do
        for guid, target in pairs(Links(inst, kind)) do
            if IsValid(target) then
                local route = Routes(inst, kind)[guid]
                table.insert(connections, {
                    target = guid, grade = route.grade, wire_kind = kind,
                    outgoing = route.source == inst,
                })
                table.insert(refs, guid)
            end
        end
    end
    if #connections > 0 then
        data.kei_power_connections = connections
        return refs
    end
end

function Power.LoadConnections(inst, newents, data)
    for _, connection in ipairs(data ~= nil and data.kei_power_connections or {}) do
        local saved = newents and newents[connection.target]
        local target = saved and saved.entity
        local kind = connection.wire_kind
        if type(connection.outgoing) == "boolean" and IsValid(target) and Links(inst, kind)[target.GUID] == nil then
            local source, dest = inst, target
            if not connection.outgoing then source, dest = target, inst end
            Power.ConnectNodes(source, dest, connection.grade, kind)
        end
    end
end

function Power.GetPreviewPath(source, target, wire_kind)
    return Power.BuildPath(source, target, wire_kind)
end

return Power
