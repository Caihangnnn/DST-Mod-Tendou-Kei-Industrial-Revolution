-- Kei 专属旋翼调查仪：旋翼测绘机的独立副本。

local easing = require("easing")
local RotorSurveyRegistry = require("kei/drone/registry")
local RotorUpgrades = require("kei/drone/upgrades")
local DroneAnimation = require("kei/drone/animation")
local TargetLock = require("kei/drone/target_lock")
local CreateBeamMotes = require("kei/drone/collect_motes")
local GROUND_PATTERN_BANK = "kei_halo_350"

local assets =
{
    Asset("ANIM", "anim/kei_drone.zip"),
    Asset("ANIM", "anim/wx78_map_marker.zip"),
    Asset("ANIM", "anim/" .. GROUND_PATTERN_BANK .. ".zip"),
    Asset("ANIM", "anim/kei_projector_beams.zip"),
    Asset("ATLAS", "images/map_icons/kei_drone.xml"),
    Asset("IMAGE", "images/map_icons/kei_drone.tex"),
}

local prefabs =
{
    "kei_rotor_surveyor_globalicon",
    "kei_rotor_surveyor_revealableicon",
    "kei_survey_target_fx",
    "kei_rotor_target_lock_fx",
}

local FOLLOW_DISTANCE = 2
local FOLLOW_BRAKE_TIME = .2
local FOLLOW_STOP_INSET = .01
local PILOT_INPUT_TIMEOUT = 0.75

local function GetDroneSide(inst, previous)
    return DroneAnimation.GetSide(inst, previous)
end

local function PlayDroneAnimation(inst, prefix, loop, side, directional)
    return DroneAnimation.Play(inst, prefix, loop, side, false, false, directional)
end

local function IsGroundStandby(inst)
    if inst == nil or not inst:IsValid() then
        return false
    end
    if inst.is_ground_standby ~= nil then
        return inst.is_ground_standby:value()
    end
    if inst.sg ~= nil then
        return inst.sg:HasStateTag("dormant")
    end
    return false
end

local function HasProjectionRequest(inst)
    return (inst.scanning ~= nil and inst.scanning:value())
        or (inst.skill_beam_name ~= nil and inst.skill_beam_name:value() ~= "")
end

local function RefreshProjectionState(inst)
    if not TheWorld.ismastersim or inst.sg == nil or inst.sg.currentstate == nil then
        return
    end

    local state_name = inst.sg.currentstate.name
    if HasProjectionRequest(inst) then
        if state_name == "flight" or state_name == "projection_pst" then
            inst.sg:GoToState("projection")
        elseif state_name == "dormant" or state_name == "land_pst" or state_name == "landing" then
            inst.sg:GoToState("takeoff")
        end
    end
end

local FISHING_ANIMATION = "kei_halo_fishing"
-- 网面的动画按视角分成 96 段，每段都有相同的回弹周期。
local FISHING_VIEW_COUNT = 96

local function UpdateFishingNetView(effect, x, z)
    local eye = TheCamera ~= nil and TheCamera.camera_pos or nil
    if eye == nil then
        return
    end
    -- 六个绳结固定在世界坐标，换视角时从同一时刻继续播放网面的起伏。
    local heading = math.atan2(eye.z - z, eye.x - x)
    local view = math.floor(heading * FISHING_VIEW_COUNT / (2 * PI) + .5) % FISHING_VIEW_COUNT
    if effect.fishing_view ~= view then
        local anim = effect.decal.AnimState
        local time = anim:GetCurrentAnimationTime()
        local clip = view == 0 and FISHING_ANIMATION or string.format("%s_v%02d", FISHING_ANIMATION, view)
        anim:PlayAnimation(clip, true)
        anim:SetTime(time)
        effect.fishing_view = view
    end
end

local function GroundEffectPostUpdate(inst)
    local x, _, z = inst.Transform:GetWorldPosition()
    inst.decal.Transform:SetPosition(x, 0, z)
    if inst.animation == FISHING_ANIMATION then
        UpdateFishingNetView(inst, x, z)
    end
end

local function GroundEffectOnRemove(inst)
    if inst.decal ~= nil and inst.decal:IsValid() then
        inst.decal:Remove()
    end
end

local function CreateGroundEffect(decal)
    local inst = CreateEntity()

    inst:AddTag("DECOR")
    inst:AddTag("NOCLICK")
    inst.persists = false

    inst.entity:AddTransform()
    inst.decal = decal

    inst:AddComponent("updatelooper")
    inst.components.updatelooper:AddPostUpdateFn(GroundEffectPostUpdate)
    inst.OnRemoveEntity = GroundEffectOnRemove

    return inst
end

-- 图案是地面贴花，光束是机腹洒下的光。两者按同一技能配对。
-- motes 决定粒子流向。intake 随地面图案的节拍向上聚拢。
local PROJECTIONS =
{
    resurrection = { animation = "kei_halo_resurrection", colour = RGB(250, 206, 148), motes = "down" },
    heal = { animation = "kei_halo_heal", colour = RGB(109, 230, 203), motes = "down" },
    -- 强化的下行波纹随 shaft_strengthen 的动画帧播放。
    strengthen = { animation = "kei_halo_strengthen", colour = RGB(242, 143, 229) },
    confinement = { animation = "kei_halo_confinement", colour = RGB(98, 50, 251), motes = "up" },
    dead = { animation = "kei_halo_dead", colour = RGB(9, 28, 45), accent = RGB(61, 96, 156), motes = "up" },
    survey = { animation = "kei_halo_survey", colour = RGB(107, 220, 222) },
    teleport = { animation = "kei_halo_transmit", colour = RGB(235, 235, 235), accent = RGB(15, 15, 15), motes = "down" },
    collect = { animation = "kei_halo_collect", colour = RGB(255, 213, 121), motes = "intake" },
    fishing = { animation = FISHING_ANIMATION, colour = RGB(103, 190, 203), motes = "intake" },
    nature = { animation = "kei_halo_nature", colour = RGB(132, 234, 185), motes = "down" },
    friendly = { animation = "kei_halo_friendly", colour = RGB(232, 189, 224) },
}

-- 原稿的半径是 200 个动画像素。原版放置范围每 150 个动画像素对应一个世界单位。
local PROJECTION_ART_RADIUS = 200 / 150

local function CreateGroundDecal(sort_order, bank)
    local decal = CreateEntity()
    decal.entity:SetCanSleep(TheWorld.ismastersim)
    decal.entity:AddTransform()
    decal.entity:AddAnimState()
    decal:AddTag("FX")
    decal:AddTag("NOCLICK")
    decal.persists = false

    -- 独立的贴地实体只跟随机身的位置。OnGround 使用世界朝向。
    decal.AnimState:SetBank(bank or GROUND_PATTERN_BANK)
    decal.AnimState:SetBuild(bank or GROUND_PATTERN_BANK)
    decal.AnimState:SetOrientation(ANIM_ORIENTATION.OnGround)
    decal.AnimState:SetLayer(LAYER_BACKGROUND)
    decal.AnimState:SetSortOrder(sort_order)
    decal.AnimState:SetLightOverride(1)
    decal.AnimState:SetMultColour(1, 1, 1, .94)
    return decal
end

local function TargetMarkerPostUpdate(inst)
    local target = inst.entity:GetParent()
    if target ~= inst.marker_target then
        inst.marker_target = target
        if target ~= nil then
            local radius = math.max(.8, target:GetPhysicsRadius(0) + .55) * inst.marker_scale
            inst.decal.AnimState:SetScale(radius, radius)
            inst.decal:Show()
        else
            inst.decal:Hide()
        end
    end
    if target ~= nil then
        local x, _, z = target.Transform:GetWorldPosition()
        inst.decal.Transform:SetPosition(x, 0, z)
    end
end

local function MakeTargetMarker(name, bank, animation, scale, sort_order)
    local function fn()
        local inst = CreateEntity()
        inst.entity:AddTransform()
        inst.entity:AddNetwork()
        inst:AddTag("FX")
        inst:AddTag("NOCLICK")
        inst.persists = false
        inst.entity:SetPristine()

        if not TheNet:IsDedicated() then
            inst.marker_scale = scale
            inst.decal = CreateGroundDecal(sort_order, bank)
            inst.decal.AnimState:PlayAnimation(animation, true)
            inst.decal:Hide()
            inst:AddComponent("updatelooper")
            inst.components.updatelooper:AddPostUpdateFn(TargetMarkerPostUpdate)
            inst.OnRemoveEntity = GroundEffectOnRemove
        end
        return inst
    end
    return Prefab(name, fn, { Asset("ANIM", "anim/" .. bank .. ".zip") })
end

local function RemoveSkillBeam(inst)
    if inst.skill_beam ~= nil then
        if inst.skill_beam:IsValid() then
            inst.skill_beam:Remove()
        end
        inst.skill_beam = nil
    end
end

local function RefreshProjectionArt(inst)
    local projection = PROJECTIONS[inst.projected_mode:value()]
    if projection == nil then
        RemoveSkillBeam(inst)
        return
    end

    local effect = inst.skill_beam
    if effect == nil or not effect:IsValid() then
        local decal = CreateGroundDecal(3)
        local scale = TUNING.KEI_ROTOR_BEAM_RADIUS / PROJECTION_ART_RADIUS
        decal.AnimState:SetScale(scale, scale)
        effect = CreateGroundEffect(decal)
        inst:AddChild(effect)
        GroundEffectPostUpdate(effect)
        inst.skill_beam = effect
    end
    local animation = projection.animation
    if effect.animation ~= animation then
        effect.animation = animation
        effect.fishing_view = nil
        effect.decal.AnimState:PlayAnimation(animation, true)
        if effect.motes ~= nil then
            effect.motes:Remove()
        end
        effect.motes = CreateBeamMotes(effect.decal, inst, projection)
    end
end

local function SyncProjector(inst)
    local mode = inst.skill_beam_name:value()
    if PROJECTIONS[mode] == nil then
        mode = inst.scanning:value() and "survey" or ""
    end
    local projection = PROJECTIONS[mode]
    if projection ~= nil and inst._projector_mode ~= mode then
        inst.AnimState:OverrideSymbol("beam", "kei_projector_beams", "shaft_" .. mode)
        inst.AnimState:SetSymbolMultColour("beam", unpack(projection.colour))
        inst._projector_mode = mode
    end

    -- 技能选择可以发生在地面。只把已经完成升空、展开的图案同步给客户端。
    local state = inst.sg ~= nil and inst.sg.currentstate or nil
    local visible = state ~= nil and state.name == "projection_loop" and mode or ""
    if inst.projected_mode:value() ~= visible then
        inst.projected_mode:set(visible)
        if not TheNet:IsDedicated() then
            RefreshProjectionArt(inst)
        end
    end
end

local function SetSurveyTarget(inst, target)
    if inst._kei_survey_target == target then
        return
    end
    inst._kei_survey_target = target
    if target == nil and inst._kei_target_lock == nil
        and inst._kei_rotor_follow_owner == nil and inst._kei_drone_pilot == nil
        and not inst.components.mapdeliverable:IsDelivering() then
        inst:StopRotorMovement()
    end
end

local function UpdateSurveyReturn(inst, distance_sq)
    local return_distance = TUNING.KEI_ROTOR_SURVEY_RETURN_DISTANCE or 10
    if inst._kei_survey_returning then
        if distance_sq <= FOLLOW_DISTANCE * FOLLOW_DISTANCE then
            inst._kei_survey_returning = nil
        end
    elseif distance_sq > return_distance * return_distance then
        inst._kei_survey_returning = true
        SetSurveyTarget(inst, nil)
    end
    return inst._kei_survey_returning
end

local function CanTrackSurveyTarget(inst)
    if inst._kei_target_lock ~= nil or inst._kei_drone_pilot ~= nil
        or inst.components.mapdeliverable:IsDelivering() then
        return false
    end
    local owner = inst._kei_rotor_follow_owner
    return owner == nil or (owner:IsValid() and not owner:HasTag("playerghost")
        and not UpdateSurveyReturn(inst, inst:GetDistanceSqToInst(owner)))
end

local function SetSkillBeam(inst, beam_name)
    if beam_name ~= "survey" then
        inst._kei_survey_returning = nil
        SetSurveyTarget(inst, nil)
    end
    beam_name = beam_name or ""
    inst.skill_beam_name:set(beam_name)
    RefreshProjectionState(inst)
    SyncProjector(inst)
end

local function GetSkillBeam(inst)
    local beam_name = inst.skill_beam_name:value()
    return beam_name ~= "" and beam_name or nil
end

local function SetScanning(inst, scanning)
    inst.scanning:set(scanning)
    RefreshProjectionState(inst)
    SyncProjector(inst)
end

local function CalcDeliveryTime(inst, dest, doer)
    local x, _, z = inst.Transform:GetWorldPosition()
    local dist = math.sqrt(math2d.DistSq(x, z, dest.x, dest.z))
    local speed = RotorUpgrades.GetDroneSpeed(inst._kei_drone_owner)
    local accel_and_decel_dist = speed
    return dist <= accel_and_decel_dist and 2 or 2 + (dist - accel_and_decel_dist) / speed
end

local function OnStartDelivery(inst, dest, doer)
    TargetLock.Clear(inst)
    SetSurveyTarget(inst, nil)
    local _
    inst._x, _, inst._z = inst.Transform:GetWorldPosition()
    if dest.x ~= inst._x or dest.z ~= inst._z then
        DroneAnimation.SetFacingRotation(
            inst,
            math.atan2(inst._z - dest.z, dest.x - inst._x) / DEGREES
        )
        SetScanning(inst, true)
    end
    return true
end

local function CalcProgress(t, length, dx, dz, speed)
    if length <= 2 then
        return easing.inOutQuad(t, 0, 1, length)
    end

    local distance = math.sqrt(dx * dx + dz * dz)
    local accel_and_decel_dist = speed or RotorUpgrades.GetDroneSpeed(nil)
    local accel_part = accel_and_decel_dist / 2 / distance
    if t <= 1 then
        return easing.inQuad(t, 0, accel_part, 1)
    elseif t < length - 1 then
        return easing.linear(t - 1, accel_part, 1 - 2 * accel_part, length - 2)
    end
    return easing.outQuad(t - length + 1, 1 - accel_part, accel_part, 1)
end

local function OnDeliveryProgress(inst, t, length, origin, dest)
    local dx = dest.x - origin.x
    local dz = dest.z - origin.z
    local speed = RotorUpgrades.GetDroneSpeed(inst._kei_drone_owner)
    local k = CalcProgress(t, length, dx, dz, speed)
    local k1 = math.min(1, CalcProgress(t + FRAMES, length, dx, dz, speed))

    local x, y, z = inst.Transform:GetWorldPosition()
    x = origin.x + k * dx
    z = origin.z + k * dz
    inst.Transform:SetPosition(x, y, z)

    local _, vy, _ = inst.Physics:GetMotorVel()
    if k1 > k then
        local speed = (k1 - k) * math.sqrt(dx * dx + dz * dz) * 30
        local direction = math.atan2(-dz, dx) / DEGREES
        local relative_angle = (direction - inst.Transform:GetRotation()) * DEGREES
        inst.Physics:SetMotorVel(
            speed * math.cos(relative_angle),
            vy,
            -speed * math.sin(relative_angle)
        )
    else
        inst.Physics:SetMotorVel(0, vy, 0)
    end

    local is_scanning = inst.scanning:value()
    if IsFlyingPermittedFromPoint(x, y, z) then
        if not is_scanning then
            SetScanning(inst, true)
            inst:Show()
            if not (inst.SoundEmitter:PlayingSound("idle") or inst:IsAsleep()) then
                inst.SoundEmitter:PlaySound("rifts5/wagdrone_flying/idle", "idle")
            end
        end

        local owner = inst.components.globaltrackingicon.owner
        if owner ~= nil and owner.player_classified ~= nil then
            if owner._PostActivateHandshakeState_Server ~= POSTACTIVATEHANDSHAKE.READY then
                return
            end
            if math2d.DistSq(x, z, inst._x, inst._z) >= 16 then
                inst._x, inst._z = x, z
                owner.player_classified.MapExplorer:RevealArea(x, 0, z)
                inst.components.maprevealer:RestartPrivateRevealCooldown()
            end
        end
    elseif is_scanning then
        SetScanning(inst, false)
        -- The drone is now a persistent takeoff/landing entity. Do not hide
        -- it when a map-delivery route leaves the permitted scan area; the
        -- stategraph owns visibility for the drone itself.
        inst.SoundEmitter:KillSound("idle")
    end
end

local function OnStopDelivery(inst, dest)
    inst._x, inst._z = nil, nil
    local _, vy, _ = inst.Physics:GetMotorVel()
    inst.Physics:SetMotorVel(0, vy, 0)
    SetScanning(inst, false)
end

local function OnTracked(inst, tracker)
    inst.persists = false
    inst.components.globaltrackingicon:StartTracking(tracker, "kei_rotor_surveyor")
    inst.components.maprevealer:SetPrivateOwner(tracker)
    if inst.sg:HasStateTag("idle") then
        inst.components.spawnfader:FadeIn()
    end
end

local function OnUntracked(inst, tracker)
    inst.persists = false
    inst.components.globaltrackingicon:StopTracking()
    inst.components.maprevealer:SetPrivateOwner(inst)
end

local function OnTrackerDespawn(inst, tracker)
    inst.components.spawnfader:FadeOut()
    inst:ListenForEvent("spawnfaderout", inst.Remove)
end

local function OnEntityWake(inst)
    if not inst.SoundEmitter:PlayingSound("idle") then
        inst.SoundEmitter:PlaySound("rifts5/wagdrone_flying/idle", "idle")
    end
end

local function OnEntitySleep(inst)
    inst.SoundEmitter:KillSound("idle")
end

local function OnDroneRemoved(inst)
    TargetLock.Clear(inst)
    local follow_controller = inst._kei_drone_controller
    if follow_controller ~= nil
        and follow_controller:IsValid()
        and follow_controller.StopDroneFollow ~= nil
    then
        follow_controller:StopDroneFollow(inst._kei_drone_owner)
    end
    if inst.StopFollowing ~= nil then
        inst:StopFollowing()
    end
    local beam_controller = inst._kei_rotor_beam_controller
    if beam_controller ~= nil
        and beam_controller:IsValid()
        and beam_controller.components ~= nil
        and beam_controller.components["drone/beam"] ~= nil
    then
        beam_controller.components["drone/beam"]:Stop()
    end
    RemoveSkillBeam(inst)
    local pilot = inst._kei_drone_pilot
    if pilot ~= nil and pilot:IsValid() and pilot.sg ~= nil then
        pilot._kei_rotor_pilot_drone = nil
        pilot.sg:GoToState("kei_rotor_drone_pilot_stop", true)
    end
    RotorSurveyRegistry.Unregister(inst)
end

local function RecallForOwner(inst, owner)
    local controller = inst._kei_drone_controller
    if controller == nil
        or not controller:IsValid()
        or controller.RecallBoundDrone == nil
    then
        if owner ~= nil and owner.components ~= nil and owner.components.inventory ~= nil then
            controller = owner.components.inventory:GetEquippedItem(EQUIPSLOTS.HANDS)
            if controller == nil or controller.prefab ~= "kei_drone_controller" then
                controller = owner.components.inventory:FindItem(function(item)
                    return item.prefab == "kei_drone_controller"
                end)
            end
        end
    end

    if controller ~= nil and controller:IsValid() and controller.RecallBoundDrone ~= nil then
        return controller:RecallBoundDrone(owner)
    end

    RotorSurveyRegistry.Unregister(inst)
    if inst.components ~= nil and inst.components.follower ~= nil then
        inst.components.follower:SetLeader(nil)
    end
    inst:Remove()
    return true
end

local function Approach(inst, owner, dx, dz, distance_sq)
    if distance_sq <= FOLLOW_DISTANCE * FOLLOW_DISTANCE then
        return 0
    end

    DroneAnimation.SetFacingRotation(inst, math.atan2(-dz, dx) / DEGREES)
    -- 减速目标略在停靠圈内，保证无人机能越过边界并真正停住。
    local remaining = math.sqrt(distance_sq) - FOLLOW_DISTANCE + FOLLOW_STOP_INSET
    return math.min(RotorUpgrades.GetDroneSpeed(owner), remaining / FOLLOW_BRAKE_TIME)
end

local function UpdateAutoHeading(inst, x, z)
    if inst._kei_drone_pilot ~= nil or inst.components.mapdeliverable:IsDelivering() then
        return
    end

    if inst._kei_target_lock ~= nil then
        local destination = TargetLock.GetDestination(inst, FOLLOW_DISTANCE)
        if destination == nil then return 0 end
        local tx, _, tz = destination.Transform:GetWorldPosition()
        local dx, dz = tx - x, tz - z
        return Approach(inst, inst._kei_drone_owner, dx, dz, dx * dx + dz * dz)
    end

    local owner = inst._kei_rotor_follow_owner
    local dx, dz, distance_sq
    if owner ~= nil then
        if inst.components.follower:GetLeader() ~= owner or not owner:IsValid() or owner:HasTag("playerghost") then
            local controller = inst._kei_drone_controller
            if controller ~= nil and controller:IsValid() and controller.StopDroneFollow ~= nil then
                controller:StopDroneFollow(owner)
            else
                inst:StopFollowing()
            end
            return
        end
        local ox, _, oz = owner.Transform:GetWorldPosition()
        dx, dz = ox - x, oz - z
        distance_sq = dx * dx + dz * dz
        if inst._kei_rotor_beam_controller ~= nil and inst:GetSkillBeam() == "survey" then
            UpdateSurveyReturn(inst, distance_sq)
        end
    end

    local target = inst._kei_survey_target
    if target ~= nil then
        if target:IsValid() and not target:IsInLimbo() then
            local tx, _, tz = target.Transform:GetWorldPosition()
            local target_dx, target_dz = tx - x, tz - z
            local target_sq = target_dx * target_dx + target_dz * target_dz
            local radius = TUNING.KEI_ROTOR_SURVEY_TRACK_RADIUS or 8
            if target_sq <= radius * radius then
                return Approach(inst, owner or inst._kei_drone_owner, target_dx, target_dz, target_sq)
            end
        end
        SetSurveyTarget(inst, nil)
    end
    return owner ~= nil and Approach(inst, owner, dx, dz, distance_sq) or 0
end

local function StartFollowing(inst, owner)
    if not TheWorld.ismastersim or owner == nil or not owner:IsValid()
        or owner:HasTag("playerghost") or inst._kei_drone_pilot ~= nil then
        return false
    end

    TargetLock.Clear(inst)
    inst._kei_rotor_follow_owner = owner
    inst.components.follower:SetLeader(owner)
    return true
end

local function StopFollowing(inst)
    if inst._kei_rotor_follow_owner == nil then
        return
    end

    inst._kei_rotor_follow_owner = nil
    inst._kei_survey_returning = nil
    inst.components.follower:SetLeader(nil)
    if inst._kei_drone_pilot == nil and not inst.components.mapdeliverable:IsDelivering() then
        inst:StopRotorMovement()
    end
end

local function OnPilotLocomote(inst, data)
    if TheWorld == nil or not TheWorld.ismastersim then
        return
    end

    local dir = data ~= nil and data.dir or nil
    if dir == nil then
        inst._kei_rotor_auto_drive = false
        inst._kei_rotor_move_deadline = nil
        local _, vy, _ = inst.Physics:GetMotorVel()
        inst.Physics:SetMotorVel(0, vy, 0)
        return
    end

    local speed = RotorUpgrades.GetDroneSpeed(inst._kei_drone_owner)
    inst._kei_rotor_auto_drive = data ~= nil and data.auto_drive == true
    if inst._kei_rotor_auto_drive then
        inst._kei_rotor_move_deadline = nil
    else
        -- 普通控制需要客户端持续发送心跳。客户端存在其他高负载逻辑时，
        -- 允许短暂延迟，避免无人机因一次丢帧而提前停止；明确的空输入仍
        -- 会在上面的分支立即停止。
        inst._kei_rotor_move_deadline = GetTime()
            + (tonumber(TUNING.KEI_ROTOR_PILOT_INPUT_TIMEOUT) or PILOT_INPUT_TIMEOUT)
    end
    -- dir 与 fishing 的 RunInDirection 参数一致，单位为角度；只有三角
    -- 函数计算边界方向时才转换为弧度。
    local angle = dir * DEGREES
    local owner = inst._kei_drone_pilot
    if owner ~= nil and owner:IsValid() then
        local ox, _, oz = owner.Transform:GetWorldPosition()
        local x, y, z = inst.Transform:GetWorldPosition()
        local dx, dz = x - ox, z - oz
        local distance = math.sqrt(dx * dx + dz * dz)
        local range = RotorUpgrades.GetControlRange(owner)
        if distance >= range then
            local outward = dx * math.cos(angle) - dz * math.sin(angle)
            if outward > 0 then
                local _, vy, _ = inst.Physics:GetMotorVel()
                inst.Physics:SetMotorVel(0, vy, 0)
                return
            end
        end
    end

    local facing_rotation = DroneAnimation.SetFacingRotation(inst, dir)
    local _, vy, _ = inst.Physics:GetMotorVel()
    local relative_angle = (dir - facing_rotation) * DEGREES
    inst.Physics:SetMotorVel(
        speed * math.cos(relative_angle),
        vy,
        -speed * math.sin(relative_angle)
    )
end

local function StopRotorMovement(inst)
    if TheWorld == nil or not TheWorld.ismastersim or inst == nil or not inst:IsValid() then
        return
    end

    inst._kei_rotor_auto_drive = false
    inst._kei_rotor_move_deadline = nil
    if inst.Physics ~= nil then
        local _, vy, _ = inst.Physics:GetMotorVel()
        inst.Physics:SetMotorVel(0, vy, 0)
    end
end

local function OnPilotMoveWatchdog(inst)
    if inst._kei_drone_pilot == nil
        or inst._kei_rotor_auto_drive
        or inst._kei_rotor_move_deadline == nil
        or GetTime() <= inst._kei_rotor_move_deadline
    then
        return
    end

    inst._kei_rotor_move_deadline = nil
    local _, vy, _ = inst.Physics:GetMotorVel()
    inst.Physics:SetMotorVel(0, vy, 0)
end

local function OnSurveyorSkinChanged(inst, skin_build)
    inst.build:set(skin_build or 0)
end

local function fn()
    local inst = CreateEntity()

    inst.entity:AddTransform()
    inst.entity:AddAnimState()
    inst.entity:AddSoundEmitter()
    inst.entity:AddNetwork()
    inst.Transform:SetEightFaced()
    DroneAnimation.SetFacingRotation(inst, 0)
    -- 驾驶时无人机必须在远离角色后继续运行并保持可同步，不能进入实体休眠。
    inst.entity:SetCanSleep(false)

    MakeFlyingCharacterPhysics(inst, 50, 0.4)
    inst.Physics:SetCollisionMask(COLLISION.GROUND)

    inst.AnimState:SetBank("kei_drone")
    inst.AnimState:SetBuild("kei_drone")
    inst.AnimState:SetSymbolLightOverride("beam", 0.78)
    PlayDroneAnimation(inst, "idle_ground", true, GetDroneSide(inst))

    inst:AddTag("flying")
    inst:AddTag("mapscout")
    inst:AddTag("kei_rotor_surveyor")
    inst:AddTag("staysthroughvirtualrooms")

    inst.scanning = net_bool(inst.GUID, "kei_rotor_surveyor.scanning", "scanningdirty")
    inst.build = net_hash(inst.GUID, "kei_rotor_surveyor.build", "builddirty")
    inst.skill_beam_name = net_string(inst.GUID, "kei_rotor_surveyor.skill_beam", "skillbeamdirty")
    inst.projected_mode = net_string(inst.GUID, "kei_rotor_surveyor.projected_mode", "projectedmodedirty")
    inst._kei_drone_owner_userid_net = net_string(inst.GUID, "kei_rotor_surveyor.owner_userid")
    inst.is_ground_standby = net_bool(inst.GUID, "kei_rotor_surveyor.is_ground_standby")
    inst:AddComponent("spawnfader")

    inst.IsGroundStandby = IsGroundStandby

    inst.entity:SetPristine()

    if not TheWorld.ismastersim then
        inst:ListenForEvent("projectedmodedirty", RefreshProjectionArt)
        inst:DoTaskInTime(0, RefreshProjectionArt)
        return inst
    end

    inst:AddComponent("inspectable")
    inst:AddComponent("mapdeliverable")
    inst.components.mapdeliverable:SetDeliveryTimeFn(CalcDeliveryTime)
    inst.components.mapdeliverable:SetOnStartDeliveryFn(OnStartDelivery)
    inst.components.mapdeliverable:SetOnDeliveryProgressFn(OnDeliveryProgress)
    inst.components.mapdeliverable:SetOnStopDeliveryFn(OnStopDelivery)

    inst:AddComponent("globaltrackingicon")
    -- 控制器绑定所有者后才开始追踪，下方的 icondata 对应图集里的 kei_drone.png。

    inst:AddComponent("maprevealer")
    inst.components.maprevealer:SetPrivateOwner(inst)

    -- Use vanilla follower ownership and cleanup, but disable its ground-pet
    -- leashing behaviour because this drone deliberately flies in straight lines.
    inst:AddComponent("follower")
    inst.components.follower:DisableLeashing()

    inst:SetStateGraph("SGkei_rotor_surveyor")

    inst:ListenForEvent("newstate", SyncProjector)
    inst:ListenForEvent("onremove", OnDroneRemoved)
    inst:ListenForEvent("locomote", OnPilotLocomote)
    inst:DoPeriodicTask(FRAMES, OnPilotMoveWatchdog)

    inst.OnEntityWake = OnEntityWake
    inst.OnEntitySleep = OnEntitySleep
    inst.OnDroneScoutSkinChanged = OnSurveyorSkinChanged
    inst.SetSkillBeam = SetSkillBeam
    inst.GetSkillBeam = GetSkillBeam
    inst.CanTrackSurveyTarget = CanTrackSurveyTarget
    inst.SetSurveyTarget = SetSurveyTarget
    inst.RecallForOwner = RecallForOwner
    inst.UpdateAutoHeading = UpdateAutoHeading
    inst.StartFollowing = StartFollowing
    inst.StopFollowing = StopFollowing
    inst.StopRotorMovement = StopRotorMovement
    inst.persists = false

    return inst
end

local function GetSurveyorRange(inst, owner)
    return RotorUpgrades.GetControlRange(owner or inst._kei_drone_owner)
end

local globalicon, revealableicon = MakeGlobalTrackingIcons("kei_rotor_surveyor", {
    icondata = {
        icon = "kei_drone",
        priority = 21,
        globalicon = "kei_drone",
        selectedicon = "kei_drone",
        selectedpriority = MINIMAP_DECORATION_PRIORITY,
        fogrevealer = true,
    },
    global_common_postinit = function(inst)
        inst:SetPrefabNameOverride("kei_rotor_surveyor")
        inst.GetDroneRange = GetSurveyorRange
    end,
})

return Prefab("kei_rotor_surveyor", fn, assets, prefabs), globalicon, revealableicon,
    MakeTargetMarker("kei_survey_target_fx", GROUND_PATTERN_BANK, "kei_survey_contact", 1, 4),
    MakeTargetMarker("kei_rotor_target_lock_fx", TargetLock.BANK, "locked", 1.6, 5)
