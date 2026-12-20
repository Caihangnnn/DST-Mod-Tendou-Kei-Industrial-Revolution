-- Server-only authority. The client can name a global gate proxy but never a
-- position. Ownership, power and destination are checked again at the move.
local Star = require("kei/power/star_devices")
local Trip = {}
local function valid(ent)
    return type(ent) == "table" and ent.IsValid ~= nil and ent:IsValid()
end

function Trip.Available(player, source)
    if not valid(player) or not player.sg or player:HasTag("playerghost") or player:HasTag("INLIMBO")
        or player:HasTag("kei_dormant") or player:HasTag("noteleport")
        or not player.components.health or player.components.health:IsDead()
        or not player.components.inventory or player.components.inventory:IsHeavyLifting()
        or (player.components.rider and player.components.rider:IsRiding()) then
        return false, "现在无法传送。"
    end
    if not valid(source) then return false, "传送连接已失效。" end
    if source.prefab == "kei_star_orb" then
        if source.components.inventoryitem:GetGrandOwner() ~= player
            or source.components.inventoryitem.islockedinslot
            or source.components.stackable:StackSize() < 1 then
            return false, "请把星环宝珠放在随身物品栏或背包里。"
        end
    elseif source.prefab == "kei_star_gate" then
        if not source._kei_powered:value() then return false, "出发阵尚未通电。" end
        if player:GetDistanceSqToInst(source) > 2.5 * 2.5 then return false, "请先走到星环传送阵上。" end
        if source._star_motion == "deploy" then return false, "出发阵还在展开。" end
    else
        return false, "传送源无效。"
    end
    return true
end

function Trip.Check(player, source, gate)
    local ok, reason = Trip.Available(player, source)
    if not ok then return false, reason end
    if not valid(gate) or gate.prefab ~= "kei_star_gate" or gate:HasTag("INLIMBO") then
        return false, "目标传送阵已不存在。"
    end
    if gate == source then return false, "请选另一座通电的传送阵。" end
    if not gate._kei_powered:value() then return false, "目标传送阵已断电。" end
    if gate._star_motion == "deploy" then return false, "目标阵还在展开。" end
    local fx, fy, fz = player.Transform:GetWorldPosition()
    local x, y, z = gate.Transform:GetWorldPosition()
    if source.prefab == "kei_star_orb" and (x - fx)^2 + (z - fz)^2 < .25 then
        return false, "你已在这座传送阵上。"
    end
    if not IsTeleportingPermittedFromPointToPoint(fx, fy, fz, x, y, z)
        or not TheWorld.Map:IsPassableAtPoint(x, y, z)
        or TheWorld.Map:IsGroundTargetBlocked(gate:GetPosition()) then
        return false, "星环无法抵达这片区域。"
    end
    return true
end

local function child(player, name)
    local fx = SpawnPrefab(name)
    player:AddChild(fx)
    return fx
end

local function cleanup(fx)
    if valid(fx) then fx:Remove() end
end

-- Reuse only the recorder's visual entity. Its disappearing-monster callback
-- must never run on a player. The SG owns the two independent rising passes.
local function startGrid(player, arriving)
    local mem = player.sg.statemem
    local grid = mem.grid
    if not grid then
        grid = child(player, "kei_recorder_grid_fx")
        mem.grid = grid
    end
    grid.departing:set(not arriving)
    grid.entry:set(arriving and 0 or 255)
    grid.exit:set(0)
    mem.channel = arriving and grid.entry or grid.exit
    mem.started = GetTime()
    if not TheNet:IsDedicated() then grid:PushEvent("kei_gridsample") end
    cleanup(mem.scan)
    mem.scan = child(player, "kei_star_scan_fx")
end

local function StandAtCenter(player, gate)
    local x, y, z = gate.Transform:GetWorldPosition()
    if player.Physics then player.Physics:Teleport(x, y, z)
    else player.Transform:SetPosition(x, y, z) end
end

function Trip.Enter(player, data)
    local mem = player.sg.statemem
    mem.source, mem.gate = data.source, data.gate
    player.components.locomotor:Stop()
    player:ClearBufferedAction()
    player.AnimState:PlayAnimation("idle_loop", true)
    if mem.source.prefab == "kei_star_gate" then
        -- The map is already confirmed. Never pull a player onto the disc
        -- for an inventory cast or a cancelled map selection.
        StandAtCenter(player, mem.source)
        Star.Play(mem.source, "send")
    else
        mem.cast = child(player, "kei_star_cast_fx")
    end
    player.SoundEmitter:PlaySound("rifts6/vault_portal/teleport_fx")
    player.sg:SetTimeout(79 * FRAMES)
end

function Trip.Update(player)
    local mem = player.sg.statemem
    if mem.channel and valid(mem.grid) then
        local step = math.min(255, math.floor((GetTime() - mem.started) * 255 + .5))
        mem.channel:set(step)
        if not TheNet:IsDedicated() then mem.grid:PushEvent("kei_gridsample") end
        if step >= 255 then mem.channel = nil end
    end
end

function Trip.Out(player)
    startGrid(player, false)
end

function Trip.Move(player)
    local mem = player.sg.statemem
    local source, gate = mem.source, mem.gate
    local ok, reason = Trip.Check(player, source, gate)
    if not ok then
        player.sg:GoToState("idle")
        if player.components.talker then player.components.talker:Say(reason) end
        return
    end
    if mem.moved then return end
    mem.moved = true
    mem.channel = nil
    mem.grid.exit:set(255)
    StandAtCenter(player, gate)
    -- Consume one item from this specific stack only after a committed move.
    if source.prefab == "kei_star_orb" then source.components.stackable:Get(1):Remove() end
    Star.Play(gate, "receive")
    player:PushEvent("teleport_move")
    if player.SnapCamera then player:SnapCamera() end
    player.SoundEmitter:PlaySound("rifts6/vault_portal/teleport_arrive_FX")
end

function Trip.In(player)
    startGrid(player, true)
end

function Trip.Exit(player)
    local mem = player.sg.statemem
    cleanup(mem.grid)
    cleanup(mem.scan)
    cleanup(mem.cast)
end

return Trip
