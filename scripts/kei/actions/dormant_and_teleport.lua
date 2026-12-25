-- 休眠/唤醒与地图传送动作及状态机。
local Common = require("kei/actions/common")
local KeiEffectManager = require("kei/effect_manager")

local IsKei = Common.IsKei
local HIGH_ACTION_PRIORITY = Common.HIGH_ACTION_PRIORITY
local ArriveAnywhere = Common.ArriveAnywhere

local function AddKeiActionHandler(action, state)
    AddStategraphActionHandler("wilson", ActionHandler(action, state))
    AddStategraphActionHandler("wilson_client", ActionHandler(action, state))
end

local MAP_TELEPORT_DELAY = 12 * FRAMES
local MAP_TELEPORT_FINISH_DELAY = 12 * FRAMES
local MAP_TELEPORT_CANT_TAGS = { "INLIMBO", "NOCLICK", "FX" }

local function IsKeiMapTeleportBlocked(doer)
    return not IsKei(doer)
        or doer:HasTag("playerghost")
        or doer:HasTag("kei_dormant")
        or doer:HasTag("noteleport")
        or (doer.components.health ~= nil and doer.components.health:IsDead())
        or (doer.components.rider ~= nil and doer.components.rider:IsRiding())
        or (doer.components.inventory ~= nil and doer.components.inventory:IsHeavyLifting())
end

local function IsClearTeleportPoint(pt)
    local x, y, z = pt:Get()
    for _, ent in ipairs(TheSim:FindEntities(x, y, z, MAX_PHYSICS_RADIUS, nil, MAP_TELEPORT_CANT_TAGS)) do
        local radius = ent:GetPhysicsRadius(0)
        if radius > 0 and ent:GetDistanceSqToPoint(x, y, z) < radius * radius then
            return false
        end
    end
    return true
end

local function IsValidMapTeleportPoint(doer, pt)
    if doer == nil or pt == nil or TheWorld == nil or TheWorld.Map == nil then
        return false
    end

    local map = TheWorld.Map
    local x, y, z = pt:Get()
    local px, py, pz = doer.Transform:GetWorldPosition()

    if not IsTeleportingPermittedFromPointToPoint(px, py, pz, x, y, z) then
        return false
    end

    if map:GetPlatformAtPoint(x, z) ~= nil then
        return true
    end

    return map:IsPassableAtPoint(x, y, z)
        and not map:IsGroundTargetBlocked(pt)
        and IsClearTeleportPoint(pt)
end

local function StartKeiMapTeleport(doer, pt)
    if IsKeiMapTeleportBlocked(doer) or not IsValidMapTeleportPoint(doer, pt) then
        return false
    end

    doer.sg:GoToState("kei_map_teleport", pt)
    return true
end

local dormant_action = AddAction("KEI_DORMANT", "休眠", function(act)
    if not IsKei(act.doer) or act.target ~= act.doer or act.doer.StartKeiDormant == nil then
        return false
    end
    return act.doer:StartKeiDormant(false)
end)
dormant_action.mount_valid = false
dormant_action.rmb = true
dormant_action.priority = 5
dormant_action.invalid_hold_action = true
AddKeiActionHandler(ACTIONS.KEI_DORMANT, "kei_dormant_poweroff")

local wake_action = AddAction("KEI_WAKE", "唤醒", function(act)
    if not IsKei(act.doer) or act.target ~= act.doer or act.doer.StopKeiDormant == nil then
        return false
    end
    return act.doer:StopKeiDormant(false)
end)
wake_action.mount_valid = false
wake_action.rmb = true
wake_action.priority = 5
wake_action.invalid_hold_action = true
AddKeiActionHandler(ACTIONS.KEI_WAKE, "kei_dormant_poweron")

local map_teleport_action = AddAction("KEI_MAP_TELEPORT", "传送", function(act)
    local pt = act:GetActionPoint()
    return pt ~= nil and StartKeiMapTeleport(act.doer, pt) or false
end)
map_teleport_action.mount_valid = false
map_teleport_action.rmb = true
map_teleport_action.priority = HIGH_ACTION_PRIORITY
map_teleport_action.customarrivecheck = ArriveAnywhere
map_teleport_action.map_only = true
map_teleport_action.invalid_hold_action = true
map_teleport_action.maponly_checkvalidpos_fn = function(act)
    local pt = act:GetActionPoint()
    if IsKeiMapTeleportBlocked(act.doer) or not IsValidMapTeleportPoint(act.doer, pt) then
        return false
    end
    return true, nil, pt.x, pt.z, nil
end
AddKeiActionHandler(ACTIONS.KEI_MAP_TELEPORT, "kei_map_teleport_pre")

local function SetKeiDormantControls(inst, enabled)
    if inst.components.inventory ~= nil then
        if enabled and not inst:HasTag("kei_dormant") then
            inst.components.inventory:Show()
        else
            inst.components.inventory:Hide()
            inst.components.inventory:CloseAllChestContainers()
        end
    end
    inst:ShowActions(enabled)
    if inst.components.playercontroller ~= nil then
        inst.components.playercontroller:EnableMapControls(enabled)
        inst.components.playercontroller:Enable(enabled)
        if not enabled then
            inst.components.playercontroller:RemotePausePrediction()
        end
    end
end

AddStategraphState("wilson", State{
    name = "kei_map_teleport_pre",
    tags = { "busy", "pausepredict", "nomorph" },

    onenter = function(inst)
        inst.components.locomotor:Stop()
        if not inst:PerformBufferedAction() then
            inst.sg:GoToState("idle")
        end
    end,
})

AddStategraphState("wilson_client", State{
    name = "kei_map_teleport_pre",
    tags = { "busy", "pausepredict", "nomorph" },
    server_states = { "kei_map_teleport_pre", "kei_map_teleport" },

    onenter = function(inst)
        inst.components.locomotor:Stop()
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
})

AddStategraphState("wilson", State{
    name = "kei_map_teleport",
    tags = { "busy", "nopredict", "nomorph", "noattack", "nointerrupt" },

    onenter = function(inst, targetpos)
        if targetpos == nil or not IsValidMapTeleportPoint(inst, targetpos) then
            inst.sg:GoToState("idle")
            return
        end

        local protocolslots = inst.components.kei_protocolslots
        local experience = inst.components.kei_experience
        local experience_cost = TUNING.KEI_MAP_TELEPORT_EXPERIENCE_COST or 100
        if protocolslots == nil
            or not protocolslots:HasLifeProtocol("map_teleport")
            or experience == nil
            or (experience.current or 0) < experience_cost
        then
            inst.sg:GoToState("idle")
            return
        end

        experience:DoDelta(-experience_cost, nil, "kei_map_teleport")

        inst.sg.statemem.targetpos = targetpos
        inst.components.locomotor:Stop()
        inst:AddTag("notarget")
        if inst.components.health ~= nil then
            inst.components.health:SetInvincible(true)
        end
        if inst.DynamicShadow ~= nil then
            inst.DynamicShadow:Enable(false)
        end

        KeiEffectManager.Clear(inst, "teleport_start")

        local x, y, z = inst.Transform:GetWorldPosition()
        local fx = SpawnPrefab("hermitcrab_fx_med")
        if fx ~= nil then
            KeiEffectManager.Register(inst, fx)
            fx.Transform:SetPosition(x, y, z)
        end
        inst:Hide()
        if inst.ScreenFade ~= nil then
            inst:ScreenFade(false, 0.5)
        end

        inst.sg.statemem.teleport_task = inst:DoTaskInTime(MAP_TELEPORT_DELAY, function(inst)
            local pt = inst.sg.statemem.targetpos
            if pt == nil or not IsValidMapTeleportPoint(inst, pt) then
                inst.sg:GoToState("idle")
                return
            end

            local platform = TheWorld.Map:GetPlatformAtPoint(pt.x, pt.z)
            local x, y, z = pt:Get()
            if platform ~= nil then
                local _, py, _ = platform.Transform:GetWorldPosition()
                y = py
            end

            local arrival_fx = SpawnPrefab("hermitcrab_fx_med")
            if arrival_fx ~= nil then
                KeiEffectManager.Register(inst, arrival_fx)
                arrival_fx.Transform:SetPosition(x, y, z)
            end

            if inst.Physics ~= nil then
                inst.Physics:Teleport(x, y, z)
            else
                inst.Transform:SetPosition(x, y, z)
            end
            inst:PushEvent("teleport_move")
            if protocolslots ~= nil then
                protocolslots:ScheduleRefresh()
            end
            if inst.SnapCamera ~= nil then
                inst:SnapCamera()
            end
            if inst.ScreenFade ~= nil then
                inst:ScreenFade(true, 0.5)
            end

            inst.sg.statemem.finish_task = inst:DoTaskInTime(MAP_TELEPORT_FINISH_DELAY, function(inst)
                inst.sg:GoToState("idle")
            end)
        end)
    end,

    onexit = function(inst)
        if inst.sg.statemem.teleport_task ~= nil then
            inst.sg.statemem.teleport_task:Cancel()
            inst.sg.statemem.teleport_task = nil
        end
        if inst.sg.statemem.finish_task ~= nil then
            inst.sg.statemem.finish_task:Cancel()
            inst.sg.statemem.finish_task = nil
        end

        inst:RemoveTag("notarget")
        if inst.components.health ~= nil then
            inst.components.health:SetInvincible(false)
        end
        if inst.DynamicShadow ~= nil then
            inst.DynamicShadow:Enable(true)
        end
        inst:Show()
        if inst.ScreenFade ~= nil then
            inst:ScreenFade(true, 0.25)
        end
    end,
})

AddStategraphState("wilson", State{
    name = "kei_dormant_poweroff",
    tags = { "busy", "pausepredict", "notalking", "noattack" },

    onenter = function(inst)
        inst.components.locomotor:Stop()
        inst.Transform:SetNoFaced()
        inst:AddTag("notarget")
        inst.AnimState:PlayAnimation("kei_cradle_enter")
        SetKeiDormantControls(inst, false)
        if inst.components.talker ~= nil then
            inst.components.talker:ShutUp()
            inst.components.talker:IgnoreAll("kei_dormant")
        end
    end,

    timeline =
    {
        FrameEvent(0, function(inst) inst.SoundEmitter:PlaySound("WX_rework/chassis/internal_rumble") end),
        FrameEvent(10, function(inst) inst.SoundEmitter:PlaySound("rifts5/generic_metal/ratchet") end),
        FrameEvent(19, function(inst)
            inst.sg:AddStateTag("nointerrupt")
            if inst.components.health ~= nil then
                if not inst.kei_dormant_old_invincible_saved then
                    inst.kei_dormant_old_invincible = inst.components.health.invincible == true
                    inst.kei_dormant_old_invincible_saved = true
                end
                inst.components.health:SetInvincible(true)
            end
        end),
        FrameEvent(25, function(inst)
            inst.SoundEmitter:PlaySound("WX_rework/chassis/chassis_clunk")
        end),
    },

    events = {
        EventHandler("animover", function(inst)
            inst.sg.statemem.dormant_success = inst:PerformBufferedAction()
            inst.sg:GoToState("idle")
        end),
    },

    onexit = function(inst)
        inst.Transform:SetFourFaced()
        if not inst.sg.statemem.dormant_success then
            inst:RemoveTag("notarget")
            if inst.kei_dormant_old_invincible_saved and inst.components.health ~= nil then
                inst.components.health:SetInvincible(inst.kei_dormant_old_invincible == true)
            end
            inst.kei_dormant_old_invincible = nil
            inst.kei_dormant_old_invincible_saved = nil
        end
        SetKeiDormantControls(inst, true)
        if inst.components.talker ~= nil then
            inst.components.talker:StopIgnoringAll("kei_dormant")
        end
    end,
})

-- The 84-frame idle has a matching wake clip every seven frames.
local CRADLE_WAKE_PHASES = 12

local function FinishCradleWake(inst)
    if inst.sg.statemem.forced then
        inst:StopKeiDormant(false)
    else
        inst:PerformBufferedAction()
    end
    inst.sg:GoToState("idle")
end

AddStategraphState("wilson", State{
    name = "kei_dormant_poweron",
    tags = { "busy", "pausepredict", "notalking", "noattack", "nointerrupt" },

    onenter = function(inst, forced)
        inst.components.locomotor:Stop()
        inst.sg.statemem.forced = forced
        local cradle = inst.kei_dormant_visual
        if cradle == nil or not cradle:IsValid() then
            FinishCradleWake(inst)
            return
        end
        SetKeiDormantControls(inst, false)
        local anim = cradle.AnimState
        local phase = anim:GetCurrentAnimationTime() / anim:GetCurrentAnimationLength()
        local wake_phase = math.floor(phase * CRADLE_WAKE_PHASES + .5) % CRADLE_WAKE_PHASES
        anim:PlayAnimation("kei_cradle_wake_" .. wake_phase)
        inst.SoundEmitter:PlaySound("rifts5/generic_metal/ratchet")
        inst.sg:SetTimeout(anim:GetCurrentAnimationLength())
    end,

    ontimeout = FinishCradleWake,

    onexit = function(inst)
        if inst:HasTag("kei_dormant") then
            local cradle = inst.kei_dormant_visual
            if cradle ~= nil and cradle:IsValid() then
                cradle.AnimState:PlayAnimation("kei_cradle_idle", true)
            end
            SetKeiDormantControls(inst, true)
        end
    end,
})

local function AddDormantPreviewState(name, entering)
    AddStategraphState("wilson_client", State{
        name = name,
        tags = { "busy", "pausepredict", "notalking", "noattack" },
        server_states = { name },
        onenter = function(inst)
            inst.components.locomotor:Stop()
            if entering then
                inst.Transform:SetNoFaced()
                inst.AnimState:PlayAnimation("kei_cradle_enter")
            end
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
        ontimeout = function(inst)
            inst:ClearBufferedAction()
            inst.sg:GoToState("idle")
        end,
        onexit = entering and function(inst) inst.Transform:SetFourFaced() end or nil,
    })
end

AddDormantPreviewState("kei_dormant_poweroff", true)
AddDormantPreviewState("kei_dormant_poweron", false)

-- 休眠时仅将移速乘为 0 仍会触发 SGwilson/SGwilson_client 的 locomote 进入跑步并播放脚步声；
-- 在顶层 locomote 事件中拦截休眠态，彻底禁止踏步与脚步音效。
for _, sg_name in ipairs({ "wilson", "wilson_client" }) do
    AddStategraphPostInit(sg_name, function(sg)
        local locomote = sg.events ~= nil and sg.events.locomote or nil
        if locomote == nil or locomote.fn == nil or locomote._kei_dormant_patched then
            return
        end
        locomote._kei_dormant_patched = true
        local old_fn = locomote.fn
        locomote.fn = function(inst, data, ...)
            if inst ~= nil and inst:HasTag("kei_dormant") then
                local locomotor = inst.components.locomotor
                if locomotor ~= nil then
                    locomotor.wantstomoveforward = false
                    locomotor.wantstorun = false
                    locomotor.dest = nil
                    if locomotor.ResetPath ~= nil then
                        locomotor:ResetPath()
                    end
                    if locomotor.StopMoving ~= nil then
                        locomotor:StopMoving()
                    end
                    if locomotor.StopUpdatingInternal ~= nil then
                        locomotor:StopUpdatingInternal()
                    end
                end
                if inst.sg ~= nil and inst.sg:HasStateTag("moving") then
                    inst.sg:GoToState("idle")
                end
                return
            end
            return old_fn(inst, data, ...)
        end
    end)
end