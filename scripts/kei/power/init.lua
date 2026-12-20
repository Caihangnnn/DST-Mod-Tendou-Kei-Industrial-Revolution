-- Player interaction layer for the electricity prototype.
-- The server owns the selected endpoint; the client mirrors it for preview.

local Power = require("kei/power/system")
local ChargerActions = require("kei/actions/common")
local BatterySlots = require("kei/power/battery_slots")

require("kei/power/holo_lures").RegisterBrains(AddBrainPostInit)
AddPrefabPostInit("shadowmeteor", require("kei/power/meteor_cannon").WatchMeteor)

local OilWell = require("kei/power/oil_well")
AddPrefabPostInit("fissure", OilWell.PrepareFissure)
AddPrefabPostInit("fissure_lower", OilWell.PrepareFissure)
AddComponentPostInit("playeractionpicker", OilWell.AttachPicker)

local function SetPreviewWireScale(part, animation, scale)
    scale = scale or 1
    if animation == "UD" then
        part.AnimState:SetScale(1, scale)
    elseif animation == "LR" or animation == "LR_UD_Bridge" then
        part.AnimState:SetScale(scale, 1)
    else
        part.AnimState:SetScale(1, 1)
    end
end

local function ApplyPreviewGeometry(part, animation, length)
    animation = animation or "LR"
    part.AnimState:PlayAnimation(animation, true)
    -- Wire preview pieces use the same native-size geometry as the pieces
    -- spawned by the server.  `length` is retained in the helper signature
    -- because preview data is shared with the route splitter.
    SetPreviewWireScale(part, animation, length)
    local is_one_way = animation == "L"
        or animation == "U"
        or animation == "D"
        or animation == "R"
    local is_corner = animation == "LD"
        or animation == "LU"
        or animation == "RD"
        or animation == "RU"
        or animation == "LR_UD_Bridge"
    part.AnimState:SetLayer(LAYER_BACKGROUND)
    part.AnimState:SetSortOrder(is_one_way and -1 or (is_corner and 1 or 0))
end

AddPrefabPostInit("player_classified", function(inst)
    inst._kei_wire_source = net_entity(inst.GUID, "kei_wire.source")
end)

local GetWireSource = Power.GetWireSource

local function SetWireSource(player, source, item)
    if player.player_classified then player.player_classified._kei_wire_source:set(source) end
    player.kei_selected_wire_item = item
end

AddPlayerPostInit(function(player)
    if TheWorld.ismastersim then
        player:ListenForEvent("newactiveitem", function(inst, data)
            if inst.kei_selected_wire_item and inst.kei_selected_wire_item ~= (data and data.item) then
                SetWireSource(inst, nil, nil)
            end
        end)
    end
end)

local function IsPowerWire(item)
    return Power.IsWireItem(item)
end

local function GetWallPlacementPoint(doer, fallback)
    -- The wall placer has already resolved the cursor to the canonical wall
    -- point.  POINT actions normally receive the raw cursor position, which
    -- can differ from the position shown by the placer by a fraction of a
    -- tile.  Use the placer when it is available, while retaining the
    -- fallback for server-side actions where the client placer does not
    -- exist.
    local controller = doer ~= nil and doer.components ~= nil
        and doer.components.playercontroller or nil
    local placer = controller ~= nil and controller.deployplacer or nil
    if placer ~= nil and placer:IsValid() then
        return placer:GetPosition()
    end
    return fallback
end

local function CanPlacePowerNode(item, pos, doer)
    if item == nil or item.replica == nil
        or item.replica.inventoryitem == nil
        or pos == nil
    then
        return false
    end
    local snapped = Power.SnapWallPoint(pos)
    if item.components ~= nil and item.components.deployable ~= nil then
        return item.components.deployable:CanDeploy(snapped, nil, doer, 0)
    end
    return item.replica.inventoryitem:CanDeploy(snapped, nil, doer, 0)
end

local function ConsumeOne(item)
    if item ~= nil and item.components ~= nil and item.components.stackable ~= nil then
        local one = item.components.stackable:Get()
        if one ~= nil then
            one:Remove()
        end
    elseif item ~= nil then
        item:Remove()
    end
end

local function GetActiveItem(doer)
    local inventory = doer ~= nil and doer.replica ~= nil
        and doer.replica.inventory or nil
    return inventory ~= nil and inventory:GetActiveItem() or nil
end

local function DepositInputBatteries(act)
    local charger = act ~= nil and act.target or nil
    local item = act and (act.invobject or (act.doer and GetActiveItem(act.doer)))
    local inventory = act ~= nil and act.doer ~= nil
        and act.doer.components ~= nil and act.doer.components.inventory or nil
    local container = charger ~= nil and charger.components ~= nil
        and charger.components.container or nil
    if not ChargerActions.CanDepositElectrobank(charger, item)
        or inventory == nil or container == nil
        or item.components.inventoryitem:GetGrandOwner() ~= act.doer
    then
        return false
    end

    local count = container:CanAcceptCount(item)
    if count <= 0 then return false end
    local battery
    if count < item.components.stackable:StackSize() then
        battery = item.components.stackable:Get(count)
        battery.components.inventoryitem:OnRemoved()
    else
        battery = item.components.inventoryitem:RemoveFromOwner(true)
    end
    if battery == nil then
        return false
    end
    if container:GiveItem(battery, 1, act.doer:GetPosition(), false) then
        return true
    end

    inventory:GiveItem(battery)
    return false
end

local function CollectOutputBatteries(act)
    local charger = act ~= nil and act.target or nil
    local inventory = act ~= nil and act.doer ~= nil
        and act.doer.components ~= nil and act.doer.components.inventory or nil
    local container = charger ~= nil and charger.components ~= nil
        and charger.components.container or nil
    local device = charger and BatterySlots.devices[charger.prefab]
    local output = container and container:GetItemInSlot(2)
    if not device or not inventory or not output or output.prefab ~= device.output
    then
        return false
    end

    local battery = container:RemoveItemBySlot(2)
    if battery == nil then
        return false
    end

    -- Inventory:GiveItem handles a full inventory by dropping the item at the
    -- player's feet, so harvesting never destroys a completed battery.
    inventory:GiveItem(battery)
    return true
end

local charger_insert_action = AddAction(
    "KEI_CHARGER_INSERT",
    "充电",
    DepositInputBatteries
)
charger_insert_action.priority = 25
charger_insert_action.invalid_hold_action = true

local charger_harvest_action = AddAction(
    "KEI_CHARGER_HARVEST",
    "收获电池",
    CollectOutputBatteries
)
charger_harvest_action.priority = 25
charger_harvest_action.invalid_hold_action = true

STRINGS.ACTIONS.KEI_CHARGER_INSERT = { GENERIC = "充电", DISCHARGE = "存入满电池" }
STRINGS.ACTIONS.KEI_CHARGER_HARVEST = { GENERIC = "收获电池", DISCHARGE = "取出空电池" }
local function BatteryActionString(act)
    return act.target and act.target.kei_power_cell_seconds and "DISCHARGE" or "GENERIC"
end
charger_insert_action.strfn = BatteryActionString
charger_harvest_action.strfn = BatteryActionString

AddStategraphActionHandler(
    "wilson",
    ActionHandler(ACTIONS.KEI_CHARGER_INSERT, "doshortaction")
)
AddStategraphActionHandler(
    "wilson_client",
    ActionHandler(ACTIONS.KEI_CHARGER_INSERT, "doshortaction")
)
AddStategraphActionHandler(
    "wilson",
    ActionHandler(ACTIONS.KEI_CHARGER_HARVEST, "doshortaction")
)
AddStategraphActionHandler(
    "wilson_client",
    ActionHandler(ACTIONS.KEI_CHARGER_HARVEST, "doshortaction")
)

-- Also offer direct insertion when the action picker uses the SCENE path.
AddComponentAction("SCENE", "container", function(target, doer, actions)
    local active_item = GetActiveItem(doer)
    if ChargerActions.CanDepositElectrobank(target, active_item) then
        table.insert(actions, ACTIONS.KEI_CHARGER_INSERT)
    end
end)

local place_node_action = AddAction("KEI_POWER_PLACE_NODE", "建立节点", function(act)
    local item = act.invobject
    local pt = GetWallPlacementPoint(act.doer, act:GetActionPoint())
    if not IsPowerWire(item) or pt == nil then
        return false
    end
    if GetWireSource(act.doer) ~= nil then
        SetWireSource(act.doer, nil, nil)
        return true
    end
    if item.components == nil
        or item.components.deployable == nil
        or not CanPlacePowerNode(item, pt, act.doer)
    then
        return false
    end
    return Power.PlaceNode(item, pt, item.kei_power_grade, item.kei_power_wire_kind)
end)
place_node_action.rmb = true
place_node_action.priority = 20
place_node_action.invalid_hold_action = true
AddStategraphActionHandler("wilson", ActionHandler(ACTIONS.KEI_POWER_PLACE_NODE, "doshortaction"))
AddStategraphActionHandler("wilson_client", ActionHandler(ACTIONS.KEI_POWER_PLACE_NODE, "doshortaction"))

local connect_action = AddAction("KEI_POWER_CONNECT", "连接电线", function(act)
    local item = act.invobject
    local target = act.target
    if not IsPowerWire(item)
        or not Power.IsCompatibleEndpoint(target, item.kei_power_grade, item.kei_power_wire_kind, GetWireSource(act.doer) == nil)
    then
        return false
    end

    local doer = act.doer
    local source = GetWireSource(doer)
    if source == nil or not source:IsValid() then
        SetWireSource(doer, target, item)
        return true
    end

    if not Power.CanConnectNodes(source, target, item.kei_power_grade, item.kei_power_wire_kind) then
        SetWireSource(doer, nil, nil)
        return false
    end

    local connected = Power.ConnectNodes(source, target, item.kei_power_grade, item.kei_power_wire_kind)
    SetWireSource(doer, nil, nil)
    if connected then
        ConsumeOne(item)
    end
    return connected
end)
connect_action.rmb = true
connect_action.priority = 25
connect_action.invalid_hold_action = true
connect_action.extra_arrive_dist = function(doer, dest, act)
    return act ~= nil and act.target ~= nil and act.target.prefab == "kei_turbine_reef" and TILE_SCALE or 0
end
STRINGS.ACTIONS.KEI_POWER_CONNECT = {
    GENERIC = "连接电线",
    SIGNAL_SOURCE = "选择信号发送端",
    SIGNAL_TARGET = "接入信号接收端",
    CONTROL_BUILDING = "用信号控制建筑",
}
connect_action.strfn = function(act)
    if act.invobject ~= nil and act.invobject.kei_power_wire_kind == "signal" then
        if GetWireSource(act.doer) == nil then return "SIGNAL_SOURCE" end
        if act.target and act.target:HasTag("kei_power_device") and not act.target:HasTag("kei_signal_device") then
            return "CONTROL_BUILDING"
        end
        return "SIGNAL_TARGET"
    end
    return "GENERIC"
end
AddStategraphActionHandler("wilson", ActionHandler(ACTIONS.KEI_POWER_CONNECT, "doshortaction"))
AddStategraphActionHandler("wilson_client", ActionHandler(ACTIONS.KEI_POWER_CONNECT, "doshortaction"))

AddComponentAction("POINT", "inventoryitem", function(item, doer, pos, actions, right)
    local placement_pos = GetWallPlacementPoint(doer, pos)
    if right
        and IsPowerWire(item)
        and placement_pos ~= nil
        and item.replica ~= nil
        and item.replica.inventoryitem ~= nil
        and CanPlacePowerNode(item, placement_pos, doer)
    then
        table.insert(actions, ACTIONS.KEI_POWER_PLACE_NODE)
    end
end)

if not TheNet:IsDedicated() and TheInput ~= nil then
    local preview_parts = {}

    local function ClearPreview()
        if #preview_parts == 0 then return end
        for _, part in ipairs(preview_parts) do
            if part:IsValid() then
                part:Remove()
            end
        end
        preview_parts = {}
    end

    local function MakePreviewPart(grade, animation, length, x, z, wire_kind, rotation)
        local part = CreateEntity()
        part:AddTag("CLASSIFIED")
        part:AddTag("NOCLICK")
        part:AddTag("placer")
        part.persists = false
        part.entity:SetCanSleep(false)
        part.entity:AddTransform()
        part.entity:AddAnimState()
        part.AnimState:SetOrientation(ANIM_ORIENTATION.OnGround)
        local bank = wire_kind == "signal" and "kei_logic_wires" or grade
        part.AnimState:SetBank(bank)
        part.AnimState:SetBuild(bank)
        ApplyPreviewGeometry(part, animation, length)
        if rotation and rotation ~= 0 then
            part.Transform:SetRotation(rotation)
            part.AnimState:SetSortOrder(-2)
        end
        part.AnimState:SetMultColour(0.3, 0.9, 1, 0.72)
        part.AnimState:SetAddColour(0.05, 0.32, 0.46, 0)
        part.AnimState:SetLightOverride(1)
        part.Transform:SetPosition(x, 0, z)
        return part
    end

    -- Only the hovered device and the selected source need pin hints. Reuse
    -- client-only markers across mouse moves; they must never take mouse focus.
    local markers = {}
    local port_kinds = { "power", "signal" }
    local function ShowPorts(item, source, target, route)
        local count = 0
        local function ShowDevice(device, selected)
            if not device or not device:IsValid() or not device:HasTag("kei_power_device") then return end
            for _, kind in ipairs(port_kinds) do
                local ports = Power.GetDevicePorts(device, kind)
                if ports then
                    for _, port in ipairs(ports) do
                        count = count + 1
                        local marker = markers[count]
                        if marker and marker.port_kind ~= kind then
                            marker:Remove()
                            marker = nil
                        end
                        if not marker then
                            marker = MakePreviewPart("kei_utilities_electric", "None", 1,
                                port.x, port.z, kind)
                            marker.port_kind = kind
                            marker.AnimState:SetLayer(LAYER_WORLD_DEBUG)
                            markers[count] = marker
                        end
                        marker.Transform:SetPosition(port.x, 0, port.z)
                        local chosen = selected and selected.x == port.x and selected.z == port.z
                        local scale = chosen and 1.3 or 1
                        marker.AnimState:SetScale(scale, scale)
                        if chosen then
                            marker.AnimState:SetMultColour(1, 1, 0.22, 1)
                            marker.AnimState:SetAddColour(0.45, 0.35, 0, 0)
                        elseif kind == item.kei_power_wire_kind then
                            marker.AnimState:SetMultColour(0.22, 1, 0.45, 1)
                            marker.AnimState:SetAddColour(0, 0.35, 0.1, 0)
                        else
                            marker.AnimState:SetMultColour(1, 0.22, 0.18, 0.8)
                            marker.AnimState:SetAddColour(0.28, 0, 0, 0)
                        end
                    end
                end
            end
        end
        if item then
            ShowDevice(source, route and route.start)
            if target ~= source then ShowDevice(target, route and route.target) end
        end
        for i = #markers, count + 1, -1 do
            markers[i]:Remove()
            markers[i] = nil
        end
    end

    local function RefreshPreview()
        local player = ThePlayer
        local item = player ~= nil and player.replica.inventory ~= nil
            and player.replica.inventory:GetActiveItem() or nil
        ClearPreview()
        if not IsPowerWire(item) then
            if #markers > 0 then ShowPorts(nil) end
            return
        end

        local source = GetWireSource(player)
        local target = TheInput:GetWorldEntityUnderMouse()
        local kind = item.kei_power_wire_kind
        local route = Power.CanConnectNodes(source, target, item.kei_power_grade, kind)
            and Power.GetPreviewPath(source, target, kind) or nil
        ShowPorts(item, source, target, route)
        if not route then return end

        for _, segment in ipairs(Power.GetVisualSegments(
            route,
            item.kei_power_grade,
            item.kei_power_wire_kind,
            true
        )) do
            local x = (segment.start.x + segment.target.x) * 0.5
            local z = (segment.start.z + segment.target.z) * 0.5
            table.insert(preview_parts, MakePreviewPart(
                item.kei_power_grade,
                segment.animation,
                segment.scale,
                x,
                z,
                item.kei_power_wire_kind,
                segment.rotation
            ))
        end
        if route.corner ~= nil then
            table.insert(preview_parts, MakePreviewPart(
                item.kei_power_grade,
                route.corner_animation,
                1,
                route.corner.x,
                route.corner.z,
                item.kei_power_wire_kind
            ))
        end
    end

    TheInput:AddMoveHandler(RefreshPreview)
    TheInput:AddMouseButtonHandler(function(button, down)
        if down and button == MOUSEBUTTON_RIGHT then
            RefreshPreview()
        end
    end)

    AddPlayerPostInit(function(player)
        player:DoPeriodicTask(0.1, function()
            if ThePlayer == player then
                RefreshPreview()
            end
        end)
        player:ListenForEvent("onremove", function()
            ClearPreview()
            ShowPorts(nil)
        end)
    end)
end
