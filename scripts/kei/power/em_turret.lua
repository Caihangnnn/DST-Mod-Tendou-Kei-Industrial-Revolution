-- Grid time is the only charge clock. The simulation deals one hit per
-- discharge, while each client draws its own short, camera-aligned arc.
local Pulse = require("kei/power/pulse_tower")
local Turret = {
    BANK = "kei_em_turret",
    RADIUS = 5 * TILE_SCALE,
    WATTS = 600, STANDBY = 50,
    MIN_TIME = 2, MAX_TIME = 10, MAX_DAMAGE = 500,
}

local NEED = { "_health", "_combat" }
local EXCLUDE = {
    "INLIMBO", "FX", "DECOR", "NOCLICK", "notarget", "noattack", "invisible", "debugnoattack",
    "creaturecorpse", "spawnprotection", "player", "playerghost", "structure", "wall",
    "eyeturret", "engineering", "companion", "player_aligned", "pet", "friendly",
}

local function Threat(inst, target)
    local c = target.components
    if not c.combat or not c.health or c.health:IsDead() or c.health:IsInvincible()
        or not target.entity:IsVisible() or target.is_teleporting or Pulse.IsFriendly(target)
        or not c.combat:CanBeAttacked(inst) then
        return
    end

    -- A normally peaceful creature is only a threat while attacking our side.
    -- Never inherit a player's target blindly (e.g. hunting a herd animal).
    local victim = c.combat.target
    if victim and victim:IsValid() and (victim == inst or Pulse.IsFriendly(victim)) then return 2 end
    if target:HasAnyTag("hostile", "alwayshostile") then return 1 end
end

local function FindThreat(inst)
    local x, _, z = inst.Transform:GetWorldPosition()
    local best, priority, distance = nil, 0, math.huge
    for _, target in ipairs(TheSim:FindEntities(x, 0, z, Turret.RADIUS, NEED, EXCLUDE)) do
        local rank = Threat(inst, target)
        if rank and rank >= priority then
            local dsq = inst:GetDistanceSqToInst(target)
            if rank > priority or dsq < distance then
                best, priority, distance = target, rank, dsq
            end
        end
    end
    return best
end

local function Burst(clip, x, y, z)
    local fx = CreateEntity()
    fx.entity:AddTransform()
    fx.entity:AddAnimState()
    fx.entity:SetCanSleep(false)
    fx.persists = false
    fx:AddTag("FX")
    fx:AddTag("NOCLICK")
    fx.Transform:SetPosition(x, y, z)
    fx.AnimState:SetBank(Turret.BANK)
    fx.AnimState:SetBuild(Turret.BANK)
    fx.AnimState:SetLightOverride(1)
    fx.AnimState:SetFinalOffset(3)
    fx.AnimState:PlayAnimation(clip)
    fx:ListenForEvent("animover", fx.Remove)
    return fx
end

-- Project the emitter onto the horizontal plane through the impact. A continuous
-- angle keeps the endpoints attached even between the eight views of the head.
local function AlignArc(fx, inst, width)
    if not inst:IsValid() then return fx:Remove() end
    local eye, view = TheCamera.camera_pos, TheCamera.camera_dir
    local tx, ty, tz, lit = inst.AnimState:GetSymbolPosition("emitter")
    if not lit or not eye or not view or eye.y - ty < .001 then return fx:Hide() end
    local x, y, z = fx.Transform:GetWorldPosition()
    local t = (y - ty) / (eye.y - ty)
    local dx, dz = tx - x + (eye.x - tx) * t, tz - z + (eye.z - tz) * t
    local length = math.sqrt(dx * dx + dz * dz)
    if length < .01 then return fx:Hide() end
    local along = (dx * view.x + dz * view.z) / length
    fx.Transform:SetRotation(math.atan2(-dz, dx) * RADIANS)
    -- The native strip spans 300 design pixels at 150 pixels per world unit.
    fx.AnimState:SetScale(length * .5, width * math.sqrt(math.max(0, 1 - along * along)) / math.max(.1, -view.y))
    fx:Show()
end

local function Flash(inst)
    local x, y, z = inst._em_x:value(), inst._em_y:value(), inst._em_z:value()
    local scale = .62 + .38 * inst._em_strength:value() / 100
    local hit = Burst("impact", x, y, z)
    hit.AnimState:SetScale(scale, scale)
    local arc = Burst("arc", x, y, z)
    arc.AnimState:SetOrientation(ANIM_ORIENTATION.OnGround)
    -- ForceFacePoint changes the pose on the next rendered frame. Drawing
    -- immediately would connect one frame to the old side of the turret.
    arc:Hide()
    arc:DoPeriodicTask(FRAMES, AlignArc, FRAMES, inst, scale)
end

function Turret.InitNetwork(inst)
    -- Store the impact position, not a net_entity. Even a lethal hit, which can
    -- immediately remove the target, must be visible to remote observers.
    inst._em_x = net_float(inst.GUID, "kei_em_turret.x")
    inst._em_y = net_float(inst.GUID, "kei_em_turret.y")
    inst._em_z = net_float(inst.GUID, "kei_em_turret.z")
    inst._em_strength = net_byte(inst.GUID, "kei_em_turret.strength")
    inst._em_shot = net_event(inst.GUID, "kei_em_turret.shot")
    if not TheWorld.ismastersim then inst:ListenForEvent("kei_em_turret.shot", Flash) end
end

local function Damage(t)
    return math.min(Turret.MAX_DAMAGE, math.floor(t * Turret.MAX_DAMAGE / Turret.MAX_TIME + .5))
end

function Turret.SetCharge(inst, t)
    if t + 1e-7 >= Turret.MAX_TIME then t = Turret.MAX_TIME end
    inst._em_charge = math.max(0, t)
    inst.kei_power_consumption = t == Turret.MAX_TIME and Turret.STANDBY or Turret.WATTS
end

function Turret.GetPowerWorkRemaining(inst)
    return Turret.MAX_TIME - inst._em_charge
end

function Turret.Display(inst)
    local anim = inst.AnimState
    if not inst._kei_powered:value() then
        anim:PlayAnimation("off", true)
    elseif inst._em_charge >= Turret.MAX_TIME then
        anim:PlayAnimation("full", true)
    else
        anim:PlayAnimation("charge")
        anim:SetFrame(math.floor(inst._em_charge / FRAMES))
        anim:PushAnimation("full", true)
    end
end

function Turret.SetPowered(inst, powered)
    if inst._kei_powered:value() == powered then return end
    inst._kei_powered:set(powered)
    if not inst.AnimState:IsCurrentAnimation("fire") and not inst.AnimState:IsCurrentAnimation("deploy") then
        Turret.Display(inst)
    end
end

local function Fire(inst, target)
    local charge = inst._em_charge
    local x, y, z = target.Transform:GetWorldPosition()
    inst:ForceFacePoint(x, y, z)
    Turret.SetCharge(inst, 0)
    inst.AnimState:PlayAnimation("fire")
    inst.SoundEmitter:PlaySound("dontstarve/common/together/electricity/electrocute_sml", nil, .48)
    inst._em_x:set(x)
    inst._em_y:set(y + math.clamp(target:GetPhysicsRadius(.5), .5, 1.5))
    inst._em_z:set(z)
    inst._em_strength:set(math.floor(charge * 100 / Turret.MAX_TIME + .5))
    inst._em_shot:push()
    if not TheNet:IsDedicated() then Flash(inst) end
    target.components.combat:GetAttacked(inst, Damage(charge), nil, "electric")
end

function Turret.PowerTick(inst, dt)
    local full = inst._em_charge == Turret.MAX_TIME
    if not full then Turret.SetCharge(inst, inst._em_charge + dt) end
    if inst._em_charge + 1e-7 >= Turret.MIN_TIME and not inst:IsAsleep() then
        local target = FindThreat(inst)
        if target then return Fire(inst, target) end
    end
    if not full and inst._em_charge == Turret.MAX_TIME then Turret.Display(inst) end
end

function Turret.GetStatus(inst)
    if inst.kei_power_work_signal == false then return "SIGNAL_OFF" end
    if not inst._kei_powered:value() then return "GENERIC" end
    if inst._em_charge == Turret.MAX_TIME then return "FULL" end
    return inst._em_charge + 1e-7 >= Turret.MIN_TIME and "READY" or "CHARGING"
end

function Turret.Describe(inst)
    local t = inst._em_charge
    local detail = t + 1e-7 < Turret.MIN_TIME
        and string.format("还需 %.1f 秒可攻击", Turret.MIN_TIME - t)
        or string.format("本次基础伤害 %d", Damage(t))
    return string.format("蓄能 %.1f / %d 秒，%s，最高 %d。\n半径 %d 块地皮，当前用电 %d W。",
        t, Turret.MAX_TIME, detail, Turret.MAX_DAMAGE, Turret.RADIUS / TILE_SCALE,
        inst._kei_powered:value() and inst.kei_power_consumption or 0)
end

return Turret
