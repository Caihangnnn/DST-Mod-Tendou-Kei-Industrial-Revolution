local Trip = require("kei/power/star_trip")
local NS = "TendouKei"

local function Say(player, msg)
    if player.components.talker then player.components.talker:Say(msg) end
end

AddStategraphState("wilson", State{
    name = "kei_star_travel",
    tags = { "busy", "nopredict", "nomorph", "noattack" },
    onenter = Trip.Enter,
    onupdate = Trip.Update,
    timeline = {
        TimeEvent(12 * FRAMES, Trip.Out),
        TimeEvent(42 * FRAMES, Trip.Move),
        TimeEvent(47 * FRAMES, Trip.In),
    },
    ontimeout = function(inst) inst.sg:GoToState("idle") end,
    onexit = Trip.Exit,
})

local function Open(act)
    local player, source = act.doer, act.invobject or act.target
    local ok, reason = Trip.Available(player, source)
    if not ok then
        Say(player, reason)
        return true
    end
    local token = ((player._kei_star_seq or 0) % 65535) + 1
    player._kei_star_seq = token
    player._kei_star_select = { source = source, token = token }
    SendModRPCToClient(CLIENT_MOD_RPC[NS].StarMap, player.userid, token, source)
    return true
end

local orb = AddAction("KEI_STAR_ORB", "选择传送阵", Open)
orb.rmb, orb.instant, orb.priority = true, true, 3
local gate = AddAction("KEI_STAR_GATE", "阵间传送", Open)
gate.rmb, gate.priority, gate.distance = true, 3, .45
gate.arrivedist = .16 -- Walk into the emblem before opening the map.
AddStategraphActionHandler("wilson", ActionHandler(gate, "doshortaction"))
AddStategraphActionHandler("wilson_client", ActionHandler(gate, "doshortaction"))

AddComponentAction("INVENTORY", "inventoryitem", function(inst, doer, actions)
    if inst.prefab == "kei_star_orb" and not doer:HasTag("playerghost")
        and inst.replica.inventoryitem and inst.replica.inventoryitem:IsGrandOwner(doer) then
        table.insert(actions, orb)
    end
end)

-- KEI_STAR_GATE 的 SCENE/inspectable 注册统一合并在 component_actions.lua 中，避免同模组重复注册互相覆盖。

AddClientModRPCHandler(NS, "StarMap", function(token, source)
    local function Finish(icon)
        SendModRPCToServer(MOD_RPC[NS].StarPick, token, icon)
    end
    if not (ThePlayer and ThePlayer.HUD and ThePlayer.HUD.controls and source and source:IsValid())
        or ThePlayer.HUD:IsMapScreenOpen() then
        Finish()
        return
    end
    require("kei/power/star_map").Open(ThePlayer, source, Finish)
end)

AddModRPCHandler(NS, "StarPick", function(player, token, icon)
    local session = player._kei_star_select
    if not session or token ~= session.token then return end
    player._kei_star_select = nil
    if icon == nil then return end
    if type(icon) ~= "table" or icon.prefab ~= "globalmapicon" or not icon:IsValid()
        or not icon:HasTag("kei_star_marker") then return end
    local target = icon._target
    if not target or target._star_icon ~= icon then return end
    local ok, reason = Trip.Check(player, session.source, target)
    if not ok then Say(player, reason) return end
    -- The map may have paused single-player part way through the opening gesture.
    if player.sg:HasStateTag("busy") and player.sg.currentstate.name ~= "doshortaction" then
        Say(player, "现在无法传送。")
        return
    end
    player.sg:GoToState("kei_star_travel", { source = session.source, gate = target })
end)
