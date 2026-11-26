-- 战斗协议主动技能动作及状态机（克眼冲刺、梦魇疯猪跳劈、附身座狼喷火、战车格挡）。
local Common = require("kei/actions/common")
local EyeOfTerrorDash = require("kei/protocols/combat/effects/beast/_eyeofterror_dash")
local DaywalkerLeap = require("kei/protocols/combat/effects/beast/_daywalker_leap")
local RookGuard = require("kei/protocols/combat/effects/biome/rook")
local SpDamageUtil = require("components/spdamageutil")
local SlowSources = require("kei/slow_sources")

local IsKei = Common.IsKei

local function AddKeiActionHandler(action, state)
    AddStategraphActionHandler("wilson", ActionHandler(action, state))
    AddStategraphActionHandler("wilson_client", ActionHandler(action, state))
end

local function ToggleKeiOffPhysics(inst)
    inst.sg.statemem.isphysicstoggle = true
    inst.Physics:SetCollisionMask(COLLISION.GROUND)
end

local function ToggleKeiOnPhysics(inst)
    inst.sg.statemem.isphysicstoggle = nil
    inst.Physics:SetCollisionMask(
        COLLISION.WORLD,
        COLLISION.OBSTACLES,
        COLLISION.SMALLOBSTACLES,
        COLLISION.CHARACTERS,
        COLLISION.GIANTS
    )
end

local DASH_DAMAGE_MUST_TAGS = { "_combat" }
local DASH_DAMAGE_CANT_TAGS = { "INLIMBO", "wall", "companion", "flight", "invisible", "notarget", "noattack", "playerghost" }
local DASH_DAMAGE_SIDE_RANGE = 1
local DASH_DAMAGE_PHYSICS_PADDING = 3

local function GetEquippedWeapon(doer)
    return doer.components.inventory ~= nil and doer.components.inventory:GetEquippedItem(EQUIPSLOTS.HANDS) or nil
end

local function IsDashDamageTarget(doer, target)
    return target ~= doer
        and target:IsValid()
        and not target:IsInLimbo()
        and target.components.combat ~= nil
        and doer.components.combat ~= nil
        and doer.components.combat:IsValidTarget(target)
        and not (target.components.health ~= nil and target.components.health:IsDead())
end

local function HitDashTarget(doer, target, weapon)
    if not IsDashDamageTarget(doer, target) then
        return
    end

    local damage, spdamage = doer.components.combat:CalcDamage(target, weapon)
    damage = damage * 2
    spdamage = SpDamageUtil.ApplyMult(spdamage, 2)
    target.components.combat:GetAttacked(doer, damage, weapon, nil, spdamage)
end

local function DoEyeOfTerrorDashDamage(doer, startpt, endpt)
    if doer.components.combat == nil or startpt == nil or endpt == nil then
        return
    end

    local p1 = { x = startpt.x, y = startpt.z }
    local p2 = { x = endpt.x, y = endpt.z }
    local dx = p2.x - p1.x
    local dy = p2.y - p1.y
    local dist = dx * dx + dy * dy
    local weapon = GetEquippedWeapon(doer)
    local hit = {}
    local pv = {}

    if dist > 0 then
        dist = math.sqrt(dist)
        local radius = (dist + doer.components.combat.hitrange * 0.5 + DASH_DAMAGE_PHYSICS_PADDING) * 0.5
        dx = dx / dist
        dy = dy / dist
        local cx = p1.x + dx * radius
        local cz = p1.y + dy * radius

        local targets = TheSim:FindEntities(cx, 0, cz, radius, DASH_DAMAGE_MUST_TAGS, DASH_DAMAGE_CANT_TAGS)
        for _, target in ipairs(targets) do
            if IsDashDamageTarget(doer, target) then
                pv.x, pv._, pv.y = target.Transform:GetWorldPosition()
                local range = DASH_DAMAGE_SIDE_RANGE + target:GetPhysicsRadius(0.5)
                if DistPointToSegmentXYSq(pv, p1, p2) < range * range then
                    hit[target] = true
                    HitDashTarget(doer, target, weapon)
                end
            end
        end
    end

    local angle = (doer.Transform:GetRotation() + 90) * DEGREES
    local p3 = {
        x = p2.x + doer.components.combat.hitrange * math.sin(angle),
        y = p2.y + doer.components.combat.hitrange * math.cos(angle),
    }
    local targets = TheSim:FindEntities(p2.x, 0, p2.y, doer.components.combat.hitrange + DASH_DAMAGE_PHYSICS_PADDING, DASH_DAMAGE_MUST_TAGS, DASH_DAMAGE_CANT_TAGS)
    for _, target in ipairs(targets) do
        if not hit[target] and IsDashDamageTarget(doer, target) then
            pv.x, pv._, pv.y = target.Transform:GetWorldPosition()
            local radius = target:GetPhysicsRadius(0.5)
            local range = doer.components.combat.hitrange + radius
            if distsq(pv.x, pv.y, p2.x, p2.y) < range * range then
                range = DASH_DAMAGE_SIDE_RANGE + radius
                if DistPointToSegmentXYSq(pv, p2, p3) < range * range then
                    HitDashTarget(doer, target, weapon)
                end
            end
        end
    end
end

local function DoEyeOfTerrorDash(doer, targetpos)
    if not EyeOfTerrorDash.IsReady(doer) then
        return false
    end

    local pt = EyeOfTerrorDash.GetTargetPoint(doer, targetpos)
    if pt == nil then
        return false
    end

    local startpt = doer:GetPosition()
    doer:ForceFacePoint(pt)
    local fx = SpawnPrefab("spear_wathgrithr_lightning_lunge_fx")
    if fx ~= nil then
        fx.Transform:SetPosition(pt:Get())
        fx.Transform:SetRotation(doer:GetRotation())
    end
    if doer.SoundEmitter ~= nil then
        doer.SoundEmitter:PlaySound("meta3/wigfrid/spear_lighting_lunge")
    end

    if EyeOfTerrorDash.HasDamageProtocol(doer) then
        DoEyeOfTerrorDashDamage(doer, startpt, pt)
    end
    doer.Physics:Teleport(pt.x, 0, pt.z)

    doer.kei_eyeofterror_dash_on_cooldown = true
    if doer._kei_eyeofterror_dash_on_cooldown ~= nil then
        doer._kei_eyeofterror_dash_on_cooldown:set(true)
    end
    if doer._kei_eyeofterror_dash_cd_task ~= nil then
        doer._kei_eyeofterror_dash_cd_task:Cancel()
    end
    doer._kei_eyeofterror_dash_cd_task = doer:DoTaskInTime(TUNING.KEI_EYEOFTERROR_DASH_COOLDOWN or 1, function(inst)
        inst.kei_eyeofterror_dash_on_cooldown = nil
        inst._kei_eyeofterror_dash_cd_task = nil
        if inst._kei_eyeofterror_dash_on_cooldown ~= nil then
            inst._kei_eyeofterror_dash_on_cooldown:set(false)
        end
    end)

    return true
end

local function SetDaywalkerAiming(doer, aiming)
    if doer == nil then
        return
    end
    doer.kei_daywalker_aiming = aiming == true or nil
    if TheWorld.ismastersim and doer._kei_daywalker_aiming ~= nil then
        doer._kei_daywalker_aiming:set(aiming == true)
    end
end

local function StartDaywalkerLeapCooldown(doer)
    if doer == nil then
        return
    end

    SetDaywalkerAiming(doer, false)

    if not TheWorld.ismastersim then
        return
    end

    if doer.kei_daywalker_leap_cd_task ~= nil then
        doer.kei_daywalker_leap_cd_task:Cancel()
        doer.kei_daywalker_leap_cd_task = nil
    end

    doer.kei_daywalker_leap_on_cooldown = true
    if doer._kei_daywalker_leap_on_cooldown ~= nil then
        doer._kei_daywalker_leap_on_cooldown:set(true)
    end

    doer.kei_daywalker_leap_cd_task = doer:DoTaskInTime(TUNING.KEI_DAYWALKER_LEAP_COOLDOWN or 3, function(inst)
        inst.kei_daywalker_leap_on_cooldown = nil
        inst.kei_daywalker_leap_cd_task = nil
        if inst._kei_daywalker_leap_on_cooldown ~= nil then
            inst._kei_daywalker_leap_on_cooldown:set(false)
        end
    end)
end

local DAYWALKER_LEAP_MUST_TAGS = { "_combat" }
local DAYWALKER_LEAP_CANT_TAGS = { "INLIMBO", "wall", "companion", "flight", "invisible", "notarget", "noattack", "playerghost" }

local function SlowDaywalkerLeapTarget(target)
    if target.components.locomotor == nil then
        return
    end

    if not SlowSources.TryApply(
        target,
        "kei_daywalker_leap_slow",
        target,
        TUNING.KEI_DAYWALKER_LEAP_SLOW_MULT or 0.1
    ) then
        return
    end

    if target._kei_daywalker_leap_slow_task ~= nil then
        target._kei_daywalker_leap_slow_task:Cancel()
    end

    target._kei_daywalker_leap_slow_task = target:DoTaskInTime(TUNING.KEI_DAYWALKER_LEAP_SLOW_DURATION or 3, function(inst)
        SlowSources.Release(inst, "kei_daywalker_leap_slow", inst)
        inst._kei_daywalker_leap_slow_task = nil
    end)
end

local function SpawnDaywalkerLeapSinkhole(pos)
    local sinkhole = SpawnPrefab("daywalker_sinkhole")
    if sinkhole == nil then
        return
    end

    sinkhole.persists = false
    sinkhole.Transform:SetPosition(pos:Get())
    sinkhole:PushEvent("docollapse")
    sinkhole:DoTaskInTime(TUNING.KEI_DAYWALKER_SINKHOLE_DURATION or 3, function(inst)
        if inst:IsValid() then
            if ErodeAway ~= nil then
                ErodeAway(inst)
            else
                inst:Remove()
            end
        end
    end)
end

local function DoDaywalkerLeapImpact(doer, pos)
    if doer.components.combat == nil or pos == nil then
        return
    end

    SpawnDaywalkerLeapSinkhole(pos)

    local radius = TUNING.KEI_DAYWALKER_LEAP_RADIUS or 4
    local base_damage = TUNING.KEI_DAYWALKER_LEAP_DAMAGE_BASE or 150
    local advanced = DaywalkerLeap.HasAdvancedProtocol(doer)
    local maxhealth_percent = advanced and (TUNING.KEI_DAYWALKER_LEAP_DAMAGE_MAXHEALTH_PERCENT or 0.04) or 0
    local x, y, z = pos:Get()
    local targets = TheSim:FindEntities(x, y, z, radius, DAYWALKER_LEAP_MUST_TAGS, DAYWALKER_LEAP_CANT_TAGS)

    for _, target in ipairs(targets) do
        if target ~= doer
            and target:IsValid()
            and target.components.combat ~= nil
            and doer.components.combat:IsValidTarget(target)
            and not (target.components.health ~= nil and target.components.health:IsDead())
        then
            local maxhealth = target.components.health ~= nil and target.components.health.maxhealth or 0
            local damage = base_damage + maxhealth * maxhealth_percent
            target.components.combat:GetAttacked(doer, damage)
            if advanced then
                SlowDaywalkerLeapTarget(target)
            end
        end
    end
end

local function DoDaywalkerLeap(doer, targetpos)
    if not DaywalkerLeap.IsAiming(doer) or not DaywalkerLeap.IsReady(doer) then
        return false
    end
    local pt = DaywalkerLeap.GetTargetPoint(doer, targetpos)
    if pt == nil then
        return false
    end

    StartDaywalkerLeapCooldown(doer)
    doer:PushEvent("kei_daywalker_leap", { targetpos = pt })
    return true
end

-- 按 R 触发喷火：插入附身座狼协议后，右键自身即可持续喷火。
local flamethrower_action = AddAction("KEI_MUTATEDWARG_FLAMETHROWER", "喷火", function(act)
    if not IsKei(act.doer) or act.target ~= act.doer or act.doer:HasTag("playerghost") then
        return false
    end
    if act.doer.components.kei_protocolslots == nil
        or not act.doer.components.kei_protocolslots:HasCombatProtocol("mutatedwarg")
    then
        return false
    end
    if act.doer.kei_mutatedwarg_channelcasting == nil then
        act.doer.kei_mutatedwarg_channelcasting = true
    end
    return true
end)
flamethrower_action.mount_valid = false
flamethrower_action.rmb = true
flamethrower_action.distance = math.huge
flamethrower_action.priority = 3
flamethrower_action.invalid_hold_action = true
AddStategraphActionHandler("wilson", ActionHandler(ACTIONS.KEI_MUTATEDWARG_FLAMETHROWER, "kei_mutatedwarg_flamethrower"))
AddStategraphActionHandler("wilson_client", ActionHandler(ACTIONS.KEI_MUTATEDWARG_FLAMETHROWER, "kei_mutatedwarg_flamethrower"))

AddComponentAction("SCENE", "inspectable", function(inst, doer, actions, right)
    if not right
        or not IsKei(doer)
        or inst ~= doer
        or doer:HasTag("playerghost")
    then
        return
    end
    if doer.components.kei_protocolslots == nil
        or not doer.components.kei_protocolslots:HasCombatProtocol("mutatedwarg")
    then
        return
    end
    if doer.kei_mutatedwarg_channelcasting == nil then
        table.insert(actions, ACTIONS.KEI_MUTATEDWARG_FLAMETHROWER)
        return
    end
end)

AddStategraphState("wilson", State{
    name = "kei_mutatedwarg_flamethrower",
    tags = { "doing", "nomorph", "nodangle" },

    onenter = function(inst)
        inst.AnimState:PlayAnimation("channelcast_idle_pre")
        inst.AnimState:PushAnimation("channelcast_idle", true)
        inst.sg:SetTimeout(TUNING.KEI_MUTATEDWARG_FLAMETHROWER_DURATION or 5)
    end,

    ontimeout = function(inst)
        inst.sg.statemem.finished = true
        inst.kei_mutatedwarg_channelcasting = nil
        inst.AnimState:PlayAnimation("channelcast_idle_pst")
    end,

    events =
    {
        EventHandler("animqueueover", function(inst)
            if inst.AnimState:AnimDone() then
                inst.sg:GoToState("idle")
            end
        end),
    },
})

AddStategraphState("wilson_client", State{
    name = "kei_mutatedwarg_flamethrower",
    tags = { "doing", "nodangle" },
    server_states = { "kei_mutatedwarg_flamethrower" },

    onenter = function(inst)
        inst.AnimState:PlayAnimation("channelcast_idle_pre")
        inst.AnimState:PushAnimation("channelcast_idle", true)
        inst.sg:SetTimeout(TUNING.KEI_MUTATEDWARG_FLAMETHROWER_DURATION or 5)
    end,

    ontimeout = function(inst)
        inst.sg.statemem.finished = true
        inst.kei_mutatedwarg_channelcasting = nil
        inst.AnimState:PlayAnimation("channelcast_idle_pst")
    end,

    events =
    {
        EventHandler("animqueueover", function(inst)
            if inst.AnimState:AnimDone() then
                inst.sg:GoToState("idle")
            end
        end),
    },
})

local EYEOFTERROR_DASH_POST_ANIM_SPEED = 1

-- 克眼战斗数据：右键点地选择方向；初级只冲刺，高级冲刺会造成路径伤害。
local eyeofterror_dash_action = AddAction("KEI_EYEOFTERROR_DASH", "冲锋", function(act)
    if not IsKei(act.doer) or not EyeOfTerrorDash.HasProtocol(act.doer) or not EyeOfTerrorDash.IsReady(act.doer) then
        return false
    end
    local pt = act:GetActionPoint()
    return pt ~= nil and DoEyeOfTerrorDash(act.doer, pt) or false
end)
eyeofterror_dash_action.mount_valid = true
eyeofterror_dash_action.rmb = true
eyeofterror_dash_action.distance = math.huge
eyeofterror_dash_action.priority = 3
eyeofterror_dash_action.invalid_hold_action = true

AddKeiActionHandler(ACTIONS.KEI_EYEOFTERROR_DASH, "kei_eyeofterror_dash_pre")

AddStategraphState("wilson", State{
    name = "kei_eyeofterror_dash_pre",
    tags = { "aoe", "doing", "busy", "nointerrupt", "nomorph" },

    onenter = function(inst)
        inst.components.locomotor:Stop()
        inst.AnimState:SetDeltaTimeMultiplier(EYEOFTERROR_DASH_POST_ANIM_SPEED)
        if inst:PerformBufferedAction() then
            inst.AnimState:PlayAnimation("lunge_pst")
            if inst.components.bloomer ~= nil then
                inst.components.bloomer:PushBloom("kei_eyeofterror_dash", "shaders/anim.ksh", -2)
            end
            if inst.components.colouradder ~= nil then
                inst.components.colouradder:PushColour("kei_eyeofterror_dash", 1, 0.2, 0.2, 0)
            end
        else
            inst.sg:GoToState("idle")
        end
    end,

    events =
    {
        EventHandler("animover", function(inst)
            if not inst.AnimState:AnimDone() then
                return
            end
            inst.sg:GoToState("idle")
        end),
    },

    onexit = function(inst)
        inst.AnimState:SetDeltaTimeMultiplier(1)
        if inst.components.bloomer ~= nil then
            inst.components.bloomer:PopBloom("kei_eyeofterror_dash")
        end
        if inst.components.colouradder ~= nil then
            inst.components.colouradder:PopColour("kei_eyeofterror_dash")
        end
    end,
})

AddStategraphState("wilson_client", State{
    name = "kei_eyeofterror_dash_pre",
    tags = { "doing", "busy", "nointerrupt" },
    server_states = { "kei_eyeofterror_dash_pre" },

    onenter = function(inst)
        inst.components.locomotor:Stop()
        inst.AnimState:SetDeltaTimeMultiplier(EYEOFTERROR_DASH_POST_ANIM_SPEED)
        inst.AnimState:PlayAnimation("lunge_pst")
        inst:PerformPreviewBufferedAction()
        inst.sg:SetTimeout(2)
    end,

    onupdate = function(inst)
        if inst.sg:ServerStateMatches() then
            if inst.entity:FlattenMovementPrediction() then
                inst.sg:GoToState("idle", "noanim")
            end
        elseif inst.bufferedaction == nil then
            inst.sg:GoToState("idle")
        end
    end,

    ontimeout = function(inst)
        inst:ClearBufferedAction()
        inst.sg:GoToState("idle")
    end,

    onexit = function(inst)
        inst.AnimState:SetDeltaTimeMultiplier(1)
    end,
})


-- 发条战车战斗数据：鼠标未拿物品时右键任意位置进入短时格挡窗口；手部装备不会阻止触发。
local rook_guard_action = AddAction("KEI_ROOK_GUARD", "格挡", function(act)
    if not IsKei(act.doer)
        or not RookGuard.HasProtocol(act.doer)
        or not RookGuard.IsReady(act.doer)
    then
        return false
    end
    return true
end)
rook_guard_action.mount_valid = false
rook_guard_action.rmb = true
rook_guard_action.distance = math.huge
rook_guard_action.priority = 10
rook_guard_action.invalid_hold_action = true

AddKeiActionHandler(ACTIONS.KEI_ROOK_GUARD, "kei_rook_guard")

local ROOK_GUARD_ANIM_SPEED = 2

local function PlayRookGuardStart(inst)
    inst.AnimState:PlayAnimation("wx_defense_on_pre")
end

local function PlayRookGuardOpen(inst)
    inst.AnimState:PlayAnimation("wx_defense_on")
end

local function PlayRookGuardEnd(inst)
    inst.AnimState:PlayAnimation("wx_defense_off")
end

AddStategraphState("wilson", State{
    name = "kei_rook_guard",
    tags = { "doing", "busy", "nointerrupt", "nomorph", "notalking", "kei_rook_guard" },

    onenter = function(inst)
        inst.components.locomotor:Stop()
        if not inst:PerformBufferedAction() or not RookGuard.BeginGuard(inst) then
            inst.sg:GoToState("idle")
            return
        end
        inst.AnimState:SetDeltaTimeMultiplier(ROOK_GUARD_ANIM_SPEED)
        PlayRookGuardStart(inst)
        inst.sg:SetTimeout(3)
    end,

    events =
    {
        EventHandler("animover", function(inst)
            if not inst.AnimState:AnimDone() then
                return
            end
            if inst.AnimState:IsCurrentAnimation("wx_defense_on_pre") then
                PlayRookGuardOpen(inst)
            elseif inst.AnimState:IsCurrentAnimation("wx_defense_on") then
                inst.sg.statemem.guard_finished = true
                RookGuard.FinishGuard(inst)
                PlayRookGuardEnd(inst)
            else
                inst.sg.statemem.finished = true
                inst.sg:GoToState("idle")
            end
        end),
    },

    ontimeout = function(inst)
        inst.sg.statemem.finished = true
        RookGuard.FinishGuard(inst)
        inst.sg:GoToState("idle")
    end,

    onexit = function(inst)
        if not inst.sg.statemem.guard_finished and not inst.sg.statemem.finished then
            RookGuard.CancelGuard(inst, true)
        end
        inst.AnimState:SetDeltaTimeMultiplier(1)
    end,
})

AddStategraphState("wilson_client", State{
    name = "kei_rook_guard",
    tags = { "doing", "busy", "nointerrupt", "notalking", "kei_rook_guard" },
    server_states = { "kei_rook_guard" },

    onenter = function(inst)
        inst.components.locomotor:Stop()
        inst.AnimState:SetDeltaTimeMultiplier(ROOK_GUARD_ANIM_SPEED)
        PlayRookGuardStart(inst)
        inst:PerformPreviewBufferedAction()
        inst.sg:SetTimeout(3)
    end,

    onupdate = function(inst)
        if inst.sg:ServerStateMatches() then
            if inst.entity:FlattenMovementPrediction() then
                inst.sg:GoToState("idle", "noanim")
            end
        elseif inst.bufferedaction == nil then
            inst.sg:GoToState("idle")
        end
    end,

    events =
    {
        EventHandler("animover", function(inst)
            if not inst.AnimState:AnimDone() then
                return
            end
            if inst.AnimState:IsCurrentAnimation("wx_defense_on_pre") then
                PlayRookGuardOpen(inst)
            elseif inst.AnimState:IsCurrentAnimation("wx_defense_on") then
                PlayRookGuardEnd(inst)
            else
                inst.sg:GoToState("idle")
            end
        end),
    },

    ontimeout = function(inst)
        inst:ClearBufferedAction()
        inst.sg:GoToState("idle")
    end,

    onexit = function(inst)
        inst:ClearBufferedAction()
        inst.AnimState:SetDeltaTimeMultiplier(1)
    end,
})
local daywalker_aim_action = AddAction("KEI_DAYWALKER_AIM", "选择跳劈", function(act)
    if not IsKei(act.doer) or not DaywalkerLeap.HasProtocol(act.doer) or not DaywalkerLeap.IsReady(act.doer) then
        return false
    end
    SetDaywalkerAiming(act.doer, true)
    return true
end)
daywalker_aim_action.mount_valid = true
daywalker_aim_action.rmb = true
daywalker_aim_action.distance = math.huge
daywalker_aim_action.priority = 4
daywalker_aim_action.invalid_hold_action = true

local daywalker_cancel_aim_action = AddAction("KEI_DAYWALKER_CANCEL_AIM", "取消跳劈", function(act)
    if not IsKei(act.doer) then
        return false
    end
    SetDaywalkerAiming(act.doer, false)
    return true
end)
daywalker_cancel_aim_action.mount_valid = true
daywalker_cancel_aim_action.rmb = true
daywalker_cancel_aim_action.distance = math.huge
daywalker_cancel_aim_action.priority = 4
daywalker_cancel_aim_action.invalid_hold_action = true

local daywalker_leap_action = AddAction("KEI_DAYWALKER_LEAP", "跳劈", function(act)
    if not IsKei(act.doer)
        or not DaywalkerLeap.HasProtocol(act.doer)
        or not DaywalkerLeap.IsAiming(act.doer)
        or not DaywalkerLeap.IsReady(act.doer)
    then
        return false
    end
    local pt = act:GetActionPoint()
    return pt ~= nil and DoDaywalkerLeap(act.doer, pt) or false
end)
daywalker_leap_action.mount_valid = true
daywalker_leap_action.distance = math.huge
daywalker_leap_action.priority = 4
daywalker_leap_action.invalid_hold_action = true

AddKeiActionHandler(ACTIONS.KEI_DAYWALKER_AIM, "kei_daywalker_aim")
AddKeiActionHandler(ACTIONS.KEI_DAYWALKER_CANCEL_AIM, "kei_daywalker_aim")
AddKeiActionHandler(ACTIONS.KEI_DAYWALKER_LEAP, "kei_daywalker_leap_pre")

local DAYWALKER_LEAP_PRE_ANIM_SPEED = 3
local DAYWALKER_LEAP_POST_ANIM_SPEED = 4

AddStategraphState("wilson", State{
    name = "kei_daywalker_aim",
    tags = { "doing" },

    onenter = function(inst)
        inst:PerformBufferedAction()
        inst.sg:GoToState("idle")
    end,
})

AddStategraphState("wilson_client", State{
    name = "kei_daywalker_aim",
    tags = { "doing" },
    server_states = { "kei_daywalker_aim" },

    onenter = function(inst)
        inst:PerformPreviewBufferedAction()
        inst.sg:GoToState("idle")
    end,
})

AddStategraphState("wilson", State{
    name = "kei_daywalker_leap_pre",
    tags = { "aoe", "doing", "busy", "nointerrupt", "nomorph" },

    onenter = function(inst)
        inst.components.locomotor:Stop()
        inst.AnimState:SetDeltaTimeMultiplier(DAYWALKER_LEAP_PRE_ANIM_SPEED)
        inst.AnimState:PlayAnimation("atk_leap_pre")
    end,

    events =
    {
        EventHandler("kei_daywalker_leap", function(inst, data)
            inst.sg.statemem.leap = true
            inst.sg:GoToState("kei_daywalker_leap", data ~= nil and data.targetpos or nil)
        end),
        EventHandler("animover", function(inst)
            if not inst.AnimState:AnimDone() then
                return
            end
            if inst.AnimState:IsCurrentAnimation("atk_leap_pre") then
                inst.AnimState:PlayAnimation("atk_leap_lag")
                inst:PerformBufferedAction()
            else
                inst.sg:GoToState("idle")
            end
        end),
    },

    onexit = function(inst)
        inst.AnimState:SetDeltaTimeMultiplier(1)
    end,
})

AddStategraphState("wilson", State{
    name = "kei_daywalker_leap",
    tags = { "aoe", "doing", "busy", "nointerrupt", "nopredict", "nomorph" },

    onenter = function(inst, targetpos)
        if targetpos == nil or not inst.AnimState:IsCurrentAnimation("atk_leap_lag") then
            inst.sg:GoToState("idle", true)
            return
        end

        inst.AnimState:SetDeltaTimeMultiplier(1)
        ToggleKeiOffPhysics(inst)
        inst.Transform:SetEightFaced()
        inst.AnimState:PlayAnimation("atk_leap")
        inst.SoundEmitter:PlaySound("dontstarve/common/deathpoof")
        inst.sg.statemem.startingpos = inst:GetPosition()
        inst.sg.statemem.targetpos = targetpos

        if inst.sg.statemem.startingpos.x ~= targetpos.x or inst.sg.statemem.startingpos.z ~= targetpos.z then
            inst:ForceFacePoint(targetpos:Get())
            inst.Physics:SetMotorVel(math.sqrt(distsq(inst.sg.statemem.startingpos.x, inst.sg.statemem.startingpos.z, targetpos.x, targetpos.z)) / (12 * FRAMES), 0, 0)
        end
    end,

    timeline =
    {
        TimeEvent(12 * FRAMES, function(inst)
            ToggleKeiOnPhysics(inst)
            inst.Physics:Stop()
            inst.Physics:SetMotorVel(0, 0, 0)
            inst.Physics:Teleport(inst.sg.statemem.targetpos.x, 0, inst.sg.statemem.targetpos.z)
        end),
        TimeEvent(13 * FRAMES, function(inst)
            ShakeAllCameras(CAMERASHAKE.VERTICAL, 0.7, 0.015, 0.8, inst, 20)
            inst.sg:RemoveStateTag("nointerrupt")
            DoDaywalkerLeapImpact(inst, inst.sg.statemem.targetpos)
            inst.AnimState:SetDeltaTimeMultiplier(DAYWALKER_LEAP_POST_ANIM_SPEED)
        end),
    },

    events =
    {
        EventHandler("animover", function(inst)
            if inst.AnimState:AnimDone() then
                inst.sg:GoToState("idle")
            end
        end),
    },

    onexit = function(inst)
        if inst.sg.statemem.isphysicstoggle then
            ToggleKeiOnPhysics(inst)
            inst.Physics:Stop()
            inst.Physics:SetMotorVel(0, 0, 0)
            local x, y, z = inst.Transform:GetWorldPosition()
            if TheWorld.Map:IsPassableAtPoint(x, 0, z) and not TheWorld.Map:IsGroundTargetBlocked(Vector3(x, 0, z)) then
                inst.Physics:Teleport(x, 0, z)
            elseif inst.sg.statemem.targetpos ~= nil then
                inst.Physics:Teleport(inst.sg.statemem.targetpos.x, 0, inst.sg.statemem.targetpos.z)
            end
        end
        inst.AnimState:SetDeltaTimeMultiplier(1)
        inst.Transform:SetFourFaced()
    end,
})

AddStategraphState("wilson_client", State{
    name = "kei_daywalker_leap_pre",
    tags = { "doing", "busy", "nointerrupt" },
    server_states = { "kei_daywalker_leap_pre", "kei_daywalker_leap" },

    onenter = function(inst)
        inst.components.locomotor:Stop()
        inst.AnimState:SetDeltaTimeMultiplier(DAYWALKER_LEAP_PRE_ANIM_SPEED)
        inst.AnimState:PlayAnimation("atk_leap_pre")
        inst.AnimState:PushAnimation("atk_leap_lag", false)
        inst:PerformPreviewBufferedAction()
        inst.sg:SetTimeout(2)
    end,

    onupdate = function(inst)
        if inst.sg:ServerStateMatches() then
            if inst.entity:FlattenMovementPrediction() then
                inst.sg:GoToState("idle", "noanim")
            end
        elseif inst.bufferedaction == nil then
            inst.sg:GoToState("idle")
        end
    end,

    ontimeout = function(inst)
        inst:ClearBufferedAction()
        inst.sg:GoToState("idle")
    end,

    onexit = function(inst)
        inst.AnimState:SetDeltaTimeMultiplier(1)
    end,
})