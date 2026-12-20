require("prefabutil")
local Power = require("kei/power/system")
local CombatProtocolDefs = require("kei/protocols/combat")
local TaskSummon = require("kei/taskbook/summon")
local RecorderBoss = require("kei/recorder/boss")
local RecorderDragonfly = require("kei/recorder/bosses/recorder_dragonfly")
local RecorderEyeOfTerror = require("kei/recorder/bosses/recorder_eyeofterror")
local RecorderBearger = require("kei/recorder/bosses/recorder_bearger")
local RecorderMoose = require("kei/recorder/bosses/recorder_moose")
local RecorderMalbatross = require("kei/recorder/bosses/recorder_malbatross")
local RecorderAntlion = require("kei/recorder/bosses/recorder_antlion")
local RecorderBeeQueen = require("kei/recorder/bosses/recorder_beequeen")
local RecorderDeerclops = require("kei/recorder/bosses/recorder_deerclops")
local RecorderDaywalker = require("kei/recorder/bosses/recorder_daywalker")
local RecorderDaywalker2 = require("kei/recorder/bosses/recorder_daywalker2")
local RecorderAlterguardian = require("kei/recorder/bosses/recorder_alterguardian")
local RecorderKlaus = require("kei/recorder/bosses/recorder_klaus")
local RecorderVaultPillarGuard = require("kei/recorder/bosses/recorder_vault_pillar_guard")
local RecorderLordfruitfly = require("kei/recorder/bosses/recorder_lordfruitfly")
local RecorderStalker = require("kei/recorder/bosses/recorder_stalker")

local assets = {
    Asset("ANIM", "anim/kei_data_recorder.zip"),
    Asset("ANIM", "anim/kei_record_drone.zip"),
    Asset("ANIM", "anim/wx78_shadowdrone_debuffer.zip"),
}

local item_assets = {
    Asset("ANIM", "anim/kei_items.zip"),
    Asset("ATLAS", "images/inventoryimages/kei_items.xml"),
    Asset("IMAGE", "images/inventoryimages/kei_items.tex"),
}

local RECORDER_BANK = "kei_data_recorder"
local RECORDER_BUILD = "kei_data_recorder"
local RECORDER_WORLD_SCALE = 1.2
local GRID_SHADER = "shaders/kei_recorder_grid.ksh"
local GRID_IN_TIME = 1.0
local GRID_OUT_TIME = 1.0
local RECORDER_NO_PLAYERS_CHECK_PERIOD = TUNING.KEI_RECORDER_NO_PLAYERS_CHECK_PERIOD or 3

local RECORDER_KIT_BANK = "kei_item"
local RECORDER_KIT_BUILD = "kei_items"
local RECORDER_KIT_ANIM = "kei_data_recorder_item_ground"
local SUMMON_SCAN_DURATION = 1.5
local SUMMON_DISTANCE = 4
local GetRecorderChallenge = CombatProtocolDefs.GetRecorderChallenge

local function GetCombatProtocolFromItem(item)
    if item == nil then
        return nil
    end
    return item.kei_combat_protocol
        or (CombatProtocolDefs.COMBAT_PROTOCOL_PREFABS ~= nil
            and CombatProtocolDefs.COMBAT_PROTOCOL_PREFABS[item.prefab]
            or nil)
end

local RECORDER_STATE = {
    idle = 0,
    recording = 1,
    complete = 2,
}

local RECORD_DRONE_COUNT = 3
local DRONE_ORBIT = {
    standby = { radius = 1.45, speed = 0.32 },
    approach = { radius = 2.4, speed = 0 },
    summon = { radius = 2.4, speed = 0 },
    scan = { radius = 3, speed = 0.45 },
}
local DRONE_SPACING = TWOPI / RECORD_DRONE_COUNT
local DRONE_FLIGHT_SPEED = 16
local CancelNoPlayersCheck

local RECORDER_STATE_ANIM = {
    idle = "idle",
    recording = "recording_loop",
    complete = "complete_loop",
}

local function Say(doer, key)
    -- 记录仪动作的反馈仍由操作者 Kei 说出。
    if doer ~= nil and doer.components.talker ~= nil and STRINGS.CHARACTERS.KEI[key] ~= nil then
        doer.components.talker:Say(STRINGS.CHARACTERS.KEI[key])
    end
end

local function ClearRecordDrones(inst)
    if inst.kei_record_drones ~= nil then
        for _, drone in pairs(inst.kei_record_drones) do
            if drone:IsValid() then
                drone:Remove()
            end
        end
        inst.kei_record_drones = nil
    end
end

local function SetRecordDronesMode(inst, target, mode)
    if inst.kei_packing_up then
        return
    end
    -- 切换速度前先求出编队此刻的方位，避免三架子机突然穿过底座换位。
    local now = GetTime()
    if inst._kei_drone_mode ~= nil then
        inst._kei_drone_base_angle = (inst._kei_drone_base_angle
            + (now - inst._kei_drone_since) * DRONE_ORBIT[inst._kei_drone_mode].speed) % TWOPI
    else
        inst._kei_drone_base_angle = math.random() * TWOPI
    end
    inst._kei_drone_since = now
    inst._kei_drone_mode = mode

    if mode == "standby" and inst:IsAsleep() then
        ClearRecordDrones(inst)
        return
    end
    local x, _, z = inst.Transform:GetWorldPosition()
    local drones = inst.kei_record_drones or {}
    inst.kei_record_drones = drones
    for i = 1, RECORD_DRONE_COUNT do
        local drone = drones[i]
        if drone == nil or not drone:IsValid() then
            drone = SpawnPrefab("kei_record_drone")
            drones[i] = drone
            if drone ~= nil then
                local a = inst._kei_drone_base_angle + (i - 1) * DRONE_SPACING
                drone.Transform:SetPosition(x + math.cos(a) * DRONE_ORBIT.standby.radius, 0,
                    z + math.sin(a) * DRONE_ORBIT.standby.radius)
            end
        end
        if drone ~= nil then
            drone:SetRecorderOrbit(inst, target, i, inst._kei_drone_base_angle, mode)
        end
    end
end

local function RestoreStandbyDrones(inst)
    if inst.kei_state ~= "recording" and inst.kei_record_drones == nil and not inst:IsAsleep() then
        SetRecordDronesMode(inst, inst, "standby")
    end
end

local function OnRecorderSleep(inst)
    if inst.kei_state ~= "recording" then
        ClearRecordDrones(inst)
    end
end

local function ClearForceField(inst)
    if inst.kei_forcefield_walls ~= nil then
        for _, wall in ipairs(inst.kei_forcefield_walls) do
            if wall:IsValid() then
                if wall.RetractWallWithJitter ~= nil then
                    wall:RetractWallWithJitter(0.4)
                    wall:DoTaskInTime(1, wall.Remove)
                else
                    wall:Remove()
                end
            end
        end
        inst.kei_forcefield_walls = nil
    end
    if inst.kei_forcefield_collision ~= nil and inst.kei_forcefield_collision:IsValid() then
        inst.kei_forcefield_collision:Remove()
        inst.kei_forcefield_collision = nil
    end
end

local function CreateForceField(inst)
    ClearForceField(inst)

    -- 力场资源不是所有服务器环境都提供；记录流程本身不应因此中断。
    if WAGPUNK_ARENA_COLLISION_DATA == nil then
        return
    end

    local x, y, z = inst.Transform:GetWorldPosition()

    inst.kei_forcefield_walls = {}
    for _, data in ipairs(WAGPUNK_ARENA_COLLISION_DATA) do
        local wall = SpawnPrefab("wagpunk_cagewall")
        if wall ~= nil then
            wall.persists = false
            wall.Transform:SetPosition(x + data[1], 0, z + data[2])
            wall.Transform:SetRotation(math.floor(data[3] / 90) * 90)
            wall.sfxlooper = data[4] or nil
            if wall.ExtendWallWithJitter ~= nil then
                wall:ExtendWallWithJitter(0.4)
            end
            table.insert(inst.kei_forcefield_walls, wall)
        end
    end

    inst.kei_forcefield_collision = SpawnPrefab("wagpunk_arena_collision")
    if inst.kei_forcefield_collision ~= nil then
        inst.kei_forcefield_collision.Transform:SetPosition(x, 0, z)
        inst.kei_forcefield_collision.Transform:SetRotation(0)
    end
end

-- 初级盘和高级盘分别占用一个符号，翻面和退出时仍能显示上一张盘面。
local function SetRecorderDisc(inst, symbol, protocol)
    local visual = CombatProtocolDefs.GetProtocolVisual(protocol)
    if visual.build == "kei_protocol_ground" then
        inst.AnimState:OverrideSymbol(symbol, visual.build, visual.image)
    else
        inst.AnimState:ClearOverrideSymbol(symbol)
    end
end

local function SetRecorderState(inst, state, transition)
    -- 记录仪状态同时驱动交互逻辑和动画表现。
    inst.kei_state = state
    if inst._kei_recorder_state ~= nil then
        inst._kei_recorder_state:set(RECORDER_STATE[state] or RECORDER_STATE.idle)
    end
    inst:RemoveTag("kei_recording")
    inst:RemoveTag("kei_record_complete")
    if state == "recording" then
        SetRecorderDisc(inst, "recorder_cd", inst.kei_recording_protocol)
    elseif state == "complete" then
        SetRecorderDisc(inst, "recorder_cd_advanced", inst.kei_completed_protocol)
    end
    local loop_anim = RECORDER_STATE_ANIM[state] or "idle"
    if transition ~= nil then
        inst.AnimState:PlayAnimation(transition)
        inst.AnimState:PushAnimation(loop_anim, true)
    else
        inst.AnimState:PlayAnimation(loop_anim, true)
    end
    if state == "recording" then
        inst:AddTag("kei_recording")
        CreateForceField(inst)
        SetRecordDronesMode(inst, inst, "approach")
    else
        if state == "complete" then
            inst:AddTag("kei_record_complete")
        end
        CancelNoPlayersCheck(inst)
        ClearForceField(inst)
        -- 召唤结束或空闲时，3 架投影无人机飞回记录器周围环绕待命。
        SetRecordDronesMode(inst, inst, "standby")
    end
end

local function CancelSummonTask(inst)
    inst.kei_spawn_point = nil
    if inst.kei_summon_task ~= nil then
        inst.kei_summon_task:Cancel()
        inst.kei_summon_task = nil
    end
end

CancelNoPlayersCheck = function(inst)
    if inst.kei_no_players_check_task ~= nil then
        inst.kei_no_players_check_task:Cancel()
        inst.kei_no_players_check_task = nil
    end
end

local function GiveProtocolCD(inst, doer, protocol)
    local cd_prefab = CombatProtocolDefs.GetProtocolPrefab(protocol)
    local cd = cd_prefab ~= nil and SpawnPrefab(cd_prefab) or nil
    if cd == nil then
        return false
    end

    if doer ~= nil and doer.components.inventory ~= nil then
        doer.components.inventory:GiveItem(cd, nil, doer:GetPosition())
    else
        cd.Transform:SetPosition(inst.Transform:GetWorldPosition())
    end
    return true
end

local function ClearTargetListener(inst)
    -- 记录结束或中断时要解绑死亡监听，避免旧目标之后触发回调。
    if inst.kei_target ~= nil and inst.kei_target_death_fn ~= nil then
        inst:RemoveEventCallback("death", inst.kei_target_death_fn, inst.kei_target)
    end
    if inst.kei_target ~= nil and inst.kei_target_minhealth_fn ~= nil then
        inst:RemoveEventCallback("minhealth", inst.kei_target_minhealth_fn, inst.kei_target)
    end
    inst.kei_target = nil
    inst.kei_target_death_fn = nil
    inst.kei_target_minhealth_fn = nil
    inst.kei_target_complete_fn = nil
end

local function ClearOwnerListener(inst)
    local owner = inst.kei_recording_owner
    if owner ~= nil then
        if inst.kei_owner_death_fn ~= nil then
            inst:RemoveEventCallback("death", inst.kei_owner_death_fn, owner)
        end
        if inst.kei_owner_remove_fn ~= nil then
            inst:RemoveEventCallback("onremove", inst.kei_owner_remove_fn, owner)
        end
    end
    inst.kei_recording_owner = nil
    inst.kei_owner_death_fn = nil
    inst.kei_owner_remove_fn = nil
end

local function ClearChallengeSupport(inst)
    if inst.kei_target_support_entities ~= nil then
        for _, support in ipairs(inst.kei_target_support_entities) do
            if support ~= nil and support:IsValid() then
                -- Recorder-only supports can suppress their normal death
                -- callbacks while the challenge is being cleaned up.
                support.kei_recorder_cleanup = true
                support:Remove()
            end
        end
        inst.kei_target_support_entities = nil
    end
end

local StartRecorderDissolve

local function StopRecorderTransmission(target)
    if target == nil then
        return
    end
    local fx = target.kei_recorder_grid
    if fx ~= nil and fx:IsValid() then fx:Remove() end
    target.kei_recorder_grid = nil
end

local function ClearChallengeTasks(target, reset_grid)
    if target ~= nil then
        RecorderDragonfly.Remove(target)
        RecorderEyeOfTerror.Remove(target)
        RecorderBearger.Remove(target)
        RecorderMoose.Remove(target)
        RecorderMalbatross.Remove(target)
        RecorderAntlion.Remove(target)
        RecorderBeeQueen.Remove(target)
        RecorderDeerclops.Remove(target)
        RecorderDaywalker.Remove(target)
        RecorderDaywalker2.Remove(target)
        RecorderAlterguardian.Remove(target)
        RecorderKlaus.Remove(target)
        RecorderStalker.Remove(target)
        RecorderVaultPillarGuard.Remove(target)
        RecorderLordfruitfly.Remove(target)
        RecorderBoss.Remove(target)
        TaskSummon.CleanupSpecialTarget(target)
        if target.kei_recorder_land_task ~= nil then
            target.kei_recorder_land_task:Cancel()
            target.kei_recorder_land_task = nil
        end
        if reset_grid ~= false then
            StopRecorderTransmission(target)
        end
    end
end

local function ClearStaleRecorderDaywalkerEntities(inst)
    if inst == nil or not inst:IsValid() then
        return
    end

    local x, y, z = inst.Transform:GetWorldPosition()
    local stale_tags = {
        "kei_recorder_daywalker",
        "kei_recorder_daywalker2",
        "kei_recorder_stalker",
        "kei_recorder_junk_pile_big",
        "kei_recorder_pigelitefighter",
        "junkmob",
    }
    local stale_entities = TheSim:FindEntities(
        x,
        y,
        z,
        (TUNING.KEI_RECORDER_RANGE or 35) * 2,
        nil,
        { "INLIMBO" },
        stale_tags
    )

    for _, entity in ipairs(stale_entities) do
        if entity.kei_recorder_source == inst then
            if entity:HasTag("kei_recorder_daywalker")
                or entity:HasTag("kei_recorder_daywalker2")
                or entity:HasTag("kei_recorder_stalker")
            then
                ClearChallengeTasks(entity, false)
            end
            if entity:IsValid() then
                entity:Remove()
            end
        end
    end

    -- Also discard support references left by a previous interrupted spawn.
    ClearChallengeSupport(inst)
end

local function RemoveSummonedTarget(inst)
    local target = inst.kei_target
    ClearChallengeTasks(target, false)
    ClearOwnerListener(inst)
    ClearTargetListener(inst)
    ClearChallengeSupport(inst)
    if target ~= nil and target:IsValid() then
        StartRecorderDissolve(target)
    end
end

local function AggroRecorderChallenge(target, doer)
    if target ~= nil
        and target:IsValid()
        and target.components.combat ~= nil
        and doer ~= nil
        and doer:IsValid()
    then
        target.components.combat:SuggestTarget(doer)
    end
end

local function UpdateGrid(fx)
    local target = fx.entity:GetParent()
    if target == nil or target.AnimState == nil then return end
    if fx.grid_target ~= target then
        fx.grid_target = target
        target._kei_grid_visual = fx
        target.AnimState:SetDefaultEffectHandle(resolvefilepath(GRID_SHADER))
    end
    if target._kei_grid_visual ~= fx then return end
    -- GetVisualBB 的纵轴朝下，着色器里的网格从足底向上计高。
    local _, ymin, _, ymax = target.AnimState:GetVisualBB()
    local bottom = math.min(0, -(ymax or 0))
    local top = math.max(bottom + .75, -(ymin or -1))
    local band = math.max(.65, (top - bottom) * .38)
    local _, world_y = target.Transform:GetWorldPosition()
    local low = world_y + bottom - .3
    local high = world_y + top + band * 1.2 + .3
    local dt = math.min(.12, GetTime() - (fx.sample_time or GetTime()))
    local entry = fx.entry:value() / 255
    local exit = fx.exit:value() / 255
    if fx.departing:value() then
        exit = math.min(1, exit + dt / GRID_OUT_TIME)
    else
        entry = math.min(1, entry + dt / GRID_IN_TIME)
    end
    target.AnimState:SetFloatParams(low + (high - low) * entry, low + (high - low) * exit, band)
end

local function GridSample(fx)
    fx.sample_time = GetTime()
    UpdateGrid(fx)
end

local function GridRemoved(fx)
    local target = fx.grid_target
    if target ~= nil and target:IsValid() and target._kei_grid_visual == fx then
        target._kei_grid_visual = nil
        target.AnimState:ClearDefaultEffectHandle()
        target.AnimState:SetFloatParams(0, 0, 0)
    end
end

local function grid_fn()
    local fx = CreateEntity()
    fx.entity:AddTransform()
    fx.entity:AddNetwork()
    fx:AddTag("FX")
    fx:AddTag("NOCLICK")
    fx.entry = net_byte(fx.GUID, "kei_grid.in", "kei_gridsample")
    fx.exit = net_byte(fx.GUID, "kei_grid.out", "kei_gridsample")
    fx.departing = net_bool(fx.GUID, "kei_grid.departing", "kei_gridsample")
    fx.entity:SetPristine()
    if not TheNet:IsDedicated() then
        fx:ListenForEvent("kei_gridsample", GridSample)
        fx:AddComponent("updatelooper")
        fx.components.updatelooper:AddOnUpdateFn(UpdateGrid)
        fx.OnRemoveEntity = GridRemoved
    end
    fx.persists = false
    return fx
end

local function StartGrid(target, departing)
    local fx = target.kei_recorder_grid
    if fx == nil or not fx:IsValid() then
        fx = SpawnPrefab("kei_recorder_grid_fx")
        target:AddChild(fx)
        target.kei_recorder_grid = fx
        fx.entry:set(departing and 255 or 0)
    elseif fx.timer ~= nil then
        fx.timer:Cancel()
    end
    fx.departing:set(departing)
    local channel = departing and fx.exit or fx.entry
    local duration = departing and GRID_OUT_TIME or GRID_IN_TIME
    local started = GetTime()
    local function sample()
        local t = math.min(1, (GetTime() - started) / duration)
        channel:set(math.floor(t * 255 + .5))
        if not TheNet:IsDedicated() then GridSample(fx) end
        if t >= 1 then
            target.kei_recorder_grid = nil
            fx:Remove()
            if departing and target:IsValid() then target:Remove() end
        end
    end
    fx.timer = fx:DoPeriodicTask(2 * FRAMES, sample)
    sample()
end


StartRecorderDissolve = function(target)
    if target.kei_recorder_dissolving then return end
    target.kei_recorder_dissolving = true
    if target.AnimState == nil then target:Remove() else StartGrid(target, true) end
end

local function PrepareRecorderChallenge(inst, target, doer)
    target.kei_recorder_spawned = true
    target.kei_recorder_source = inst

    RecorderBoss.Apply(target, inst)
    if target.prefab == "kei_recorder_dragonfly" then
        RecorderDragonfly.Apply(target)
    elseif target.prefab == "kei_recorder_eyeofterror" then
        RecorderEyeOfTerror.Apply(target)
    elseif target.prefab == "kei_recorder_bearger" then
        RecorderBearger.Apply(target)
    elseif target.prefab == "kei_recorder_moose" then
        RecorderMoose.Apply(target)
    elseif target.prefab == "kei_recorder_malbatross" then
        RecorderMalbatross.Apply(target)
    elseif target.prefab == "kei_recorder_antlion" then
        RecorderAntlion.Apply(target)
    elseif target.prefab == "kei_recorder_daywalker" then
        RecorderDaywalker.Apply(target)
    elseif target.prefab == "kei_recorder_alterguardian" then
        RecorderAlterguardian.Apply(target)
    elseif target.prefab == "kei_recorder_klaus" then
        RecorderKlaus.Apply(target)
    elseif target.prefab == "kei_recorder_stalker" then
        RecorderStalker.Apply(target)
    elseif target.prefab == "kei_recorder_vault_pillar_guard" then
        RecorderVaultPillarGuard.Apply(target, inst)
    elseif target.prefab == "kei_recorder_lordfruitfly" then
        RecorderLordfruitfly.Apply(target)
    end
    TaskSummon.PrepareSpecialTarget(target, doer, inst)

    if target.AnimState ~= nil then StartGrid(target, false) end

    -- 初始仇恨指向召唤者，后续仍由原版 AI 处理换目标。
    AggroRecorderChallenge(target, doer)
    target:DoTaskInTime(0, function(inst)
        AggroRecorderChallenge(inst, doer)
    end)
end

local function AbortRecordingWithoutReward(inst)
    if inst.kei_state ~= "recording" then
        return
    end

    CancelSummonTask(inst)
    RemoveSummonedTarget(inst)
    inst.kei_recording_protocol = nil
    inst.kei_target_prefab = nil
    inst.kei_completed_protocol = nil
    SetRecorderState(inst, "idle", "deactivate")
end

local function WatchRecorderOwner(inst, owner)
    if owner == nil then
        return
    end

    inst.kei_recording_owner = owner
    inst.kei_owner_death_fn = function()
        AbortRecordingWithoutReward(inst)
    end
    inst.kei_owner_remove_fn = function()
        AbortRecordingWithoutReward(inst)
    end
    inst:ListenForEvent("death", inst.kei_owner_death_fn, owner)
    inst:ListenForEvent("onremove", inst.kei_owner_remove_fn, owner)
end

local function CompleteRecording(inst, target)
    -- 只有记录器召唤出的目标死亡，才会产出高级巨兽协议。
    if inst.kei_state ~= "recording" or target ~= inst.kei_target then
        return
    end

    local challenge = GetRecorderChallenge(inst.kei_recording_protocol)
    if challenge == nil then
        return
    end

    CancelSummonTask(inst)
    inst.kei_completed_protocol = challenge.advanced_protocol
    inst.kei_recording_protocol = nil
    ClearChallengeTasks(target)
    ClearOwnerListener(inst)
    ClearTargetListener(inst)
    ClearChallengeSupport(inst)
    SetRecorderState(inst, "complete", "finish")
    return true
end

local function SpawnRecorderChallenge(inst, doer, point)
    if inst.kei_state ~= "recording" or inst.kei_target ~= nil then
        return false
    end

    local challenge = GetRecorderChallenge(inst.kei_recording_protocol)
    if challenge == nil then
        return false
    end

    ClearStaleRecorderDaywalkerEntities(inst)

    local summon_prefab = challenge.summon_prefab == "dragonfly"
        and "kei_recorder_dragonfly"
        or challenge.summon_prefab == "deerclops"
        and "kei_recorder_deerclops"
        or challenge.summon_prefab == "eyeofterror"
        and "kei_recorder_eyeofterror"
        or challenge.summon_prefab == "bearger"
        and "kei_recorder_bearger"
        or challenge.summon_prefab == "moose"
        and "kei_recorder_moose"
        or challenge.summon_prefab == "malbatross"
        and "kei_recorder_malbatross"
        or challenge.summon_prefab == "antlion"
        and "kei_recorder_antlion"
        or challenge.summon_prefab == "beequeen"
        and "kei_recorder_beequeen"
        or challenge.summon_prefab == "daywalker"
        and "kei_recorder_daywalker"
        or challenge.summon_prefab == "daywalker2"
        and "kei_recorder_daywalker2"
        or challenge.summon_prefab == "alterguardian_phase3"
        and "kei_recorder_alterguardian"
        or challenge.summon_prefab == "klaus"
        and "kei_recorder_klaus"
        or challenge.summon_prefab == "lordfruitfly"
        and "kei_recorder_lordfruitfly"
        or challenge.summon_prefab == "stalker_atrium"
        and "kei_recorder_stalker"
        or challenge.summon_prefab
    local target = SpawnPrefab(summon_prefab)
    if target == nil then
        ClearOwnerListener(inst)
        GiveProtocolCD(inst, doer, challenge.basic_protocol)
        inst.kei_recording_protocol = nil
        SetRecorderState(inst, "idle", "deactivate")
        Say(doer, "ANNOUNCE_KEI_RECORD_STOPPED")
        return false
    end

    target.persists = false
    local x, y, z = point:Get()
    if target.Physics ~= nil then
        target.Physics:Teleport(x, y, z)
    else
        target.Transform:SetPosition(x, y, z)
    end

    PrepareRecorderChallenge(inst, target, doer)

    inst.kei_target = target
    inst.kei_target_prefab = target.prefab
    inst.kei_target_death_fn = function(target_inst)
        if CompleteRecording(inst, target_inst) then
            Say(doer, "ANNOUNCE_KEI_RECORD_DONE")
        end
    end
    if target.prefab == "kei_recorder_vault_pillar_guard" then
        inst.kei_target_complete_fn = function()
            if CompleteRecording(inst, target) then
                Say(doer, "ANNOUNCE_KEI_RECORD_DONE")
            end
        end
    end
    inst:ListenForEvent("death", inst.kei_target_death_fn, target)
    if target.prefab == "daywalker" or target.prefab == "daywalker2"
        or target.prefab == "kei_recorder_daywalker"
        or target.prefab == "kei_recorder_daywalker2"
    then
        inst.kei_target_minhealth_fn = function(target_inst)
            if CompleteRecording(inst, target_inst) then
                Say(doer, "ANNOUNCE_KEI_RECORD_DONE")
            end
        end
        inst:ListenForEvent("minhealth", inst.kei_target_minhealth_fn, target)
    end
    SetRecordDronesMode(inst, target, "scan")
    return true
end

local function StartKeiRecording(inst, cd, doer)
    -- 记录器只接受初级巨兽协议，不再接受空白 CD 或绑定目标。
    local protocol = GetCombatProtocolFromItem(cd)
    local challenge = GetRecorderChallenge(protocol)
    if inst.kei_state ~= "idle" or inst.kei_packing_up or challenge == nil then
        return false
    end

    -- 预先确定扫描中心，确保巨兽出现在三束光的交点。
    local center = inst:GetPosition()
    local offset = FindWalkableOffset(center, math.random() * TWOPI, SUMMON_DISTANCE, 12, true)
    local point = offset and center + offset or center
    inst.kei_spawn_point = point
    if cd.components.inventoryitem ~= nil and cd.components.inventoryitem.owner ~= nil then
        cd.components.inventoryitem:RemoveFromOwner(true)
    end
    cd:Remove()

    inst.kei_recording_protocol = challenge.basic_protocol
    WatchRecorderOwner(inst, doer)
    inst.kei_target_prefab = nil
    inst.kei_completed_protocol = nil
    SetRecorderState(inst, "recording", "activate")
    CancelNoPlayersCheck(inst)
    inst.kei_no_players_check_task = inst:DoPeriodicTask(
        RECORDER_NO_PLAYERS_CHECK_PERIOD,
        function(recorder)
            if recorder.kei_state ~= "recording" then
                CancelNoPlayersCheck(recorder)
                return
            end

            if #RecorderBoss.GetArenaPlayers(recorder) == 0 then
                recorder:StopKeiRecording(recorder.kei_recording_owner)
            end
        end
    )
    local scan_started
    inst.kei_summon_task = inst:DoPeriodicTask(2 * FRAMES, function()
        for i = 1, RECORD_DRONE_COUNT do
            local drone = inst.kei_record_drones and inst.kei_record_drones[i]
            if drone == nil or not drone:IsValid() then
                inst:StopKeiRecording(doer)
                return
            end
            if scan_started == nil and not drone.kei_in_formation then
                return
            end
        end
        if scan_started == nil then
            SetRecordDronesMode(inst, inst, "summon")
            scan_started = GetTime()
        elseif GetTime() - scan_started >= SUMMON_SCAN_DURATION then
            CancelSummonTask(inst)
            SpawnRecorderChallenge(inst, doer, point)
        end
    end)
    Say(doer, "ANNOUNCE_KEI_RECORDING")
    return true
end

local function StopKeiRecording(inst, doer)
    -- 主动停止记录会移除记录器召唤的巨兽，并返还原本的初级协议。
    if inst.kei_state ~= "recording" then
        return false
    end

    CancelNoPlayersCheck(inst)
    CancelSummonTask(inst)
    local protocol = inst.kei_recording_protocol
    RemoveSummonedTarget(inst)
    GiveProtocolCD(inst, doer, protocol)
    inst.kei_recording_protocol = nil
    inst.kei_target_prefab = nil
    inst.kei_completed_protocol = nil
    SetRecorderState(inst, "idle", "deactivate")
    Say(doer, "ANNOUNCE_KEI_RECORD_STOPPED")
    return true
end

local function HarvestKeiData(inst, doer)
    -- 收获时根据击败的巨兽生成高级巨兽协议 CD。
    if inst.kei_state ~= "complete" or inst.kei_completed_protocol == nil then
        return false
    end
    if not GiveProtocolCD(inst, doer, inst.kei_completed_protocol) then
        return false
    end
    inst.kei_completed_protocol = nil
    inst.kei_target_prefab = nil
    SetRecorderState(inst, "idle", "harvest")
    return true
end

local function GiveRecorderKit(doer, x, y, z)
    local kit = SpawnPrefab("kei_data_recorder_item")
    if kit == nil then
        return false
    end
    if doer ~= nil and doer.components.inventory ~= nil then
        doer.components.inventory:GiveItem(kit, nil, Vector3(x, y, z))
    else
        kit.Transform:SetPosition(x, y, z)
    end
    return true
end

local function FinishPackUp(inst)
    if inst.kei_packup_task ~= nil then
        inst.kei_packup_task:Cancel()
        inst.kei_packup_task = nil
    end
    if inst.kei_packup_finish_fn ~= nil then
        inst:RemoveEventCallback("animqueueover", inst.kei_packup_finish_fn)
        inst.kei_packup_finish_fn = nil
    end
    if inst:IsValid() then
        inst:Remove()
    end
end

local function PlayPackUpAnimation(inst)
    inst.AnimState:PlayAnimation("pack")

    inst.kei_packup_finish_fn = FinishPackUp
    inst:ListenForEvent("animqueueover", inst.kei_packup_finish_fn)
    inst.kei_packup_task = inst:DoTaskInTime(2, inst.kei_packup_finish_fn)
end

local function PackUpKeiRecorder(inst, doer)
    if inst.kei_state ~= "idle" or inst.kei_packing_up then
        return false
    end

    local x, y, z = inst.Transform:GetWorldPosition()
    if not GiveRecorderKit(doer, x, y, z) then
        return false
    end

    inst.kei_packing_up = true
    inst.persists = false
    inst:AddTag("NOCLICK")
    ClearRecordDrones(inst)
    ClearForceField(inst)
    CancelSummonTask(inst)
    ClearTargetListener(inst)
    PlayPackUpAnimation(inst)

    return true
end

local function OnHammered(inst)
    inst.components.workable:SetWorkLeft(999999)
    inst:PushEvent("workinghit")
end

local function OnHit(inst)
    inst:PushEvent("workinghit")
end

local function OnSave(inst, data)
    -- 记录中无法安全保存目标实体，因此读档后返还初级协议并回到 idle。
    data.kei_state = inst.kei_state
    data.kei_recording_protocol = inst.kei_recording_protocol
    data.kei_target_prefab = inst.kei_target_prefab
    data.kei_completed_protocol = inst.kei_completed_protocol
    data.return_recording_protocol = inst.kei_state == "recording"
        and inst.kei_recording_protocol
        or nil
end

local function OnLoad(inst, data)
    if data ~= nil then
        inst.kei_target_prefab = data.kei_target_prefab
        inst.kei_completed_protocol = data.kei_completed_protocol
        inst.kei_recording_protocol = nil
        SetRecorderState(inst, data.kei_state == "complete" and "complete" or "idle")
        if data.return_recording_protocol ~= nil then
            -- 延迟一帧生成，确保实体位置和世界状态已恢复。
            inst:DoTaskInTime(0, function()
                GiveProtocolCD(inst, nil, data.return_recording_protocol)
            end)
        end
    end
end

local function OnBuilt(inst)
    PreventCharacterCollisionsWithPlacedObjects(inst)
    -- 部署完成但未提交 CD 时保持未激活外观，并召出 3 架伴飞待命投影子机。
    inst.AnimState:PlayAnimation("appear")
    inst.AnimState:PushAnimation("idle", true)
    SetRecordDronesMode(inst, inst, "standby")
end

local function GetStatus(inst)
    return string.upper(inst.kei_state)
end

-- 沿用实验室的暖光校正，只调整外壳，保留盘面和投影各自的亮度。
local function UpdateRecorderLighting(inst)
    local red, _, blue = TheSim:GetAmbientColour()
    if inst._kei_recorder_red == red and inst._kei_recorder_blue == blue then
        return
    end
    inst._kei_recorder_red, inst._kei_recorder_blue = red, blue
    local warmth = math.max(0, red - blue) / 255
    inst.AnimState:SetSymbolLightOverride("recorder_hub", red / 255)
    inst.AnimState:SetSymbolMultColour("recorder_hub", 1 - .55 * warmth, 1 - .32 * warmth, 1, 1)
end

local function StartRecorderLighting(inst)
    UpdateRecorderLighting(inst)
    if not inst._kei_recorder_light_task then
        inst._kei_recorder_light_task = inst:DoPeriodicTask(.2, UpdateRecorderLighting)
    end
end

local function StopRecorderLighting(inst)
    if inst._kei_recorder_light_task then
        inst._kei_recorder_light_task:Cancel()
        inst._kei_recorder_light_task = nil
    end
end

local function recorder_fn()
    local inst = CreateEntity()

    -- 记录仪是可部署结构，因此需要实体、声音、网络和八方向朝向。
    inst.entity:AddTransform()
    inst.entity:AddAnimState()
    inst.entity:AddSoundEmitter()
    inst.entity:AddNetwork()

    inst.Transform:SetEightFaced()
    inst.AnimState:SetBank(RECORDER_BANK)
    inst.AnimState:SetBuild(RECORDER_BUILD)
    inst.AnimState:SetScale(RECORDER_WORLD_SCALE, RECORDER_WORLD_SCALE, RECORDER_WORLD_SCALE)
    inst.AnimState:PlayAnimation("idle", true)
    inst.AnimState:SetSymbolLightOverride("recorder_fx_idle", .85)
    inst.AnimState:SetSymbolLightOverride("recorder_cd", .55)
    inst.AnimState:SetSymbolLightOverride("recorder_cd_advanced", .55)
    inst.AnimState:SetSymbolLightOverride("recorder_fx_record", .9)
    inst.AnimState:SetSymbolLightOverride("recorder_fx_complete", .9)
    if not TheNet:IsDedicated() then
        inst:ListenForEvent("entitywake", StartRecorderLighting)
        inst:ListenForEvent("entitysleep", StopRecorderLighting)
        if not inst:IsAsleep() then
            StartRecorderLighting(inst)
        end
    end

    inst:AddTag("structure")
    inst:AddTag("kei_data_recorder")

    Power.MakeDevicePhysics(inst, RECORDER_BANK)
    inst:SetDeploySmartRadius(DEPLOYSPACING_RADIUS[DEPLOYSPACING.DEFAULT] / 2)
    inst._kei_recorder_state = net_tinybyte(inst.GUID, "kei_data_recorder._state", "kei_recorderstatedirty")

    inst.entity:SetPristine()

    if not TheWorld.ismastersim then
        -- 客户端只保留表现和标签，服务器负责状态机与交互。
        return inst
    end

    inst:AddComponent("inspectable")
    inst.components.inspectable.getstatus = GetStatus
    inst:AddComponent("lootdropper")
    inst.components.lootdropper:SetLoot({ "transistor" })

    local workable = inst:AddComponent("workable")
    workable:SetWorkAction(ACTIONS.HAMMER)
    workable:SetWorkLeft(999999)
    workable:SetOnFinishCallback(OnHammered)
    workable:SetOnWorkCallback(OnHit)

    inst.kei_state = "idle"
    -- 把记录仪交互函数挂到实例上，供 kei_actions.lua 的动作调用。
    inst.StartKeiRecording = StartKeiRecording
    inst.StopKeiRecording = StopKeiRecording
    inst.HarvestKeiData = HarvestKeiData
    inst.PackUpKeiRecorder = PackUpKeiRecorder

    inst:ListenForEvent("onbuilt", OnBuilt)
    inst:ListenForEvent("onremove", ClearRecordDrones)
    inst:ListenForEvent("onremove", ClearForceField)
    inst:ListenForEvent("onremove", CancelSummonTask)
    inst:ListenForEvent("onremove", CancelNoPlayersCheck)
    inst:ListenForEvent("onremove", RemoveSummonedTarget)

    inst.OnSave = OnSave
    inst.OnLoad = OnLoad

    inst.OnEntitySleep = OnRecorderSleep
    inst.OnEntityWake = RestoreStandbyDrones
    inst:DoTaskInTime(0, RestoreStandbyDrones)

    return inst
end

local function kit_postinit(inst)
    inst.components.inventoryitem.atlasname = "images/inventoryimages/kei_items.xml"
    inst.components.inventoryitem:ChangeImageName("kei_data_recorder_item")
end

local function UpdateRecordDronePosition(inst)
    local recorder = inst.kei_recorder
    if recorder == nil or not recorder:IsValid() then
        inst:Remove()
        return
    end

    local mode = inst.kei_drone_mode or "standby"
    local target = inst.kei_target
    if mode == "scan"
        and (target == nil
            or not target:IsValid()
            or (target.components.health ~= nil and target.components.health:IsDead()))
    then
        target = recorder
        mode = "standby"
        local now = GetTime()
        inst.kei_base_angle = inst.kei_base_angle + (now - inst.kei_orbit_since) * DRONE_ORBIT.scan.speed
        inst.kei_orbit_since = now
        inst.kei_target = recorder
        inst.kei_drone_mode = "standby"
        inst.AnimState:PlayAnimation("debuffscan_pst")
        inst.AnimState:PushAnimation("idle_loop", true)
    elseif target == nil or not target:IsValid() then
        target = recorder
    end

    local tx, ty, tz = target.Transform:GetWorldPosition()
    if (mode == "approach" or mode == "summon") and recorder.kei_spawn_point ~= nil then
        tx, ty, tz = recorder.kei_spawn_point:Get()
    end
    local orbit = DRONE_ORBIT[mode]
    local radius = orbit.radius
    if mode == "scan" then
        radius = math.max(radius, target:GetPhysicsRadius(0) + 2)
    end

    local angle = inst.kei_base_angle + (GetTime() - inst.kei_orbit_since) * orbit.speed
        + (inst.kei_index - 1) * DRONE_SPACING

    local dest_x = tx + math.cos(angle) * radius
    local dest_z = tz + math.sin(angle) * radius
    local cx, _, cz = inst.Transform:GetWorldPosition()
    local dx = dest_x - cx
    local dz = dest_z - cz
    local distance = math.sqrt(dx * dx + dz * dz)
    if mode == "approach" then
        inst.kei_in_formation = distance <= .15
    end
    local step = math.min(.14, DRONE_FLIGHT_SPEED * FRAMES / math.max(distance, .001))
    inst.Transform:SetPosition(cx + dx * step, 0, cz + dz * step)
    inst:FacePoint(tx, ty, tz)
end

local function RecordDroneOnRemove(inst)
    if inst.kei_orbit_task ~= nil then
        inst.kei_orbit_task:Cancel()
        inst.kei_orbit_task = nil
    end
    inst.kei_target = nil
    inst.kei_recorder = nil
end

local function SetRecorderOrbit(inst, recorder, target, index, base_angle, mode)
    inst.kei_recorder = recorder
    inst.kei_target = target or recorder
    inst.kei_index = index or 1
    inst.kei_base_angle = base_angle or 0
    inst.kei_orbit_since = GetTime()

    inst.kei_in_formation = false
    local prev_mode = inst.kei_drone_mode
    inst.kei_drone_mode = mode or "standby"

    if prev_mode ~= inst.kei_drone_mode then
        if inst.kei_drone_mode == "summon" or inst.kei_drone_mode == "scan" then
            if prev_mode ~= "summon" and prev_mode ~= "scan" then
                inst.AnimState:PlayAnimation("debuffscan_pre")
                inst.AnimState:PushAnimation("debuffscan_loop", true)
            end
        else
            if prev_mode == "summon" or prev_mode == "scan" then
                inst.AnimState:PlayAnimation("debuffscan_pst")
                inst.AnimState:PushAnimation("idle_loop", true)
            else
                inst.AnimState:PlayAnimation("idle_loop", true)
            end
        end
    end

    if inst.kei_orbit_task == nil then
        inst.kei_orbit_task = inst:DoPeriodicTask(FRAMES, UpdateRecordDronePosition)
    end
end

local function record_drone_fn()
    local inst = CreateEntity()

    inst.entity:AddTransform()
    inst.entity:AddAnimState()
    inst.entity:AddSoundEmitter()
    inst.entity:AddDynamicShadow()
    inst.entity:AddNetwork()

    inst.Transform:SetEightFaced()
    inst.DynamicShadow:SetSize(.62, .4)

    -- 复用原版 8 朝向无人机骨架，使用专属千禧白/青粉全息投影子机贴图包。
    inst.AnimState:SetBank("wx78_shadowdrone_debuffer")
    inst.AnimState:SetBuild("kei_record_drone")
    inst.AnimState:SetScale(.6, .6, .6)
    inst.AnimState:PlayAnimation("idle_loop", true)
    inst.AnimState:SetSymbolLightOverride("fx_scan_parts", 0.9)
    inst.AnimState:SetSymbolMultColour("fx_scan_parts", 1, 1, 1, .62)
    inst.AnimState:SetSymbolLightOverride("shadowdrone_prop_parts", 0.7)

    inst:AddTag("FX")
    inst:AddTag("NOCLICK")
    inst:AddTag("NOBLOCK")
    inst:AddTag("flying")
    inst:AddTag("kei_record_drone")

    inst.entity:SetPristine()

    if not TheWorld.ismastersim then
        return inst
    end

    inst.persists = false
    inst.SetRecorderOrbit = SetRecorderOrbit
    inst.OnRemoveEntity = RecordDroneOnRemove

    return inst
end

-- 同时返回结构 prefab、部署包 prefab 和 placer。
local prefab_deps = {
    "kei_recorder_grid_fx",
    "kei_record_drone",
    "wagpunk_cagewall",
    "wagpunk_arena_collision",
    "junk_pile_big",
    "kei_recorder_daywalker",
    "kei_recorder_daywalker2",
    "kei_recorder_stalker",
    "kei_recorder_junk_pile_big",
    "kei_recorder_pigelitefighter1",
    "kei_recorder_pigelitefighter2",
    "kei_recorder_pigelitefighter3",
    "kei_recorder_pigelitefighter4",
    "propsign",
}
for _, def in ipairs(CombatProtocolDefs.COMBAT_PROTOCOL_LIST) do
    table.insert(prefab_deps, def.prefab)
end

return Prefab("kei_data_recorder", recorder_fn, assets, prefab_deps),
    Prefab("kei_recorder_grid_fx", grid_fn, { Asset("SHADER", GRID_SHADER) }),
    Prefab("kei_record_drone", record_drone_fn, assets),
    MakeDeployableKitItem(
        "kei_data_recorder_item",
        "kei_data_recorder",
        RECORDER_KIT_BANK,
        RECORDER_KIT_BUILD,
        RECORDER_KIT_ANIM,
        item_assets,
        { size = "small", y_offset = nil, scale = 0.8 },
        { "kei_data_recorder_item" },
        nil,
        { deploymode = DEPLOYMODE.DEFAULT, deployspacing = DEPLOYSPACING.DEFAULT },
        nil,
        kit_postinit
    ),
    MakePlacer("kei_data_recorder_item_placer", RECORDER_BANK, RECORDER_BUILD, "idle", false, nil, nil, RECORDER_WORLD_SCALE, nil, "eight")
