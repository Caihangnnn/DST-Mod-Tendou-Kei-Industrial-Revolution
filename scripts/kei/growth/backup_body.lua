-- Kei backup body: a temporary, owner-bound ghost resurrection point.

local BackupBody = {}

local SHADER_CUTOFF_HEIGHT = -0.125
local BACKUP_BODY_PREFAB = "kei_backupbody"

local function IsValid(inst)
    return inst ~= nil and inst:IsValid()
end

local function GetExperience(inst)
    return inst ~= nil
        and inst.components ~= nil
        and inst.components.kei_experience ~= nil
        and inst.components.kei_experience
        or nil
end

local function HasEnoughReviveExperience(inst)
    local experience = GetExperience(inst)
    return experience ~= nil
        and (experience.current or 0) >= (TUNING.KEI_BACKUP_BODY_REVIVE_EXPERIENCE or 500)
end

local function ClearOwnerLink(inst)
    local owner = inst._kei_backup_owner
    if owner ~= nil then
        if owner.kei_backupbody == inst then
            owner.kei_backupbody = nil
        end
        if owner.kei_backupbody_pending == inst then
            owner.kei_backupbody_pending = nil
        end
    end
    inst._kei_backup_owner = nil
end

local function RemoveBackupBody(inst)
    if not IsValid(inst) or inst._kei_backupbody_removing then
        return
    end

    inst._kei_backupbody_removing = true
    if inst._kei_backupbody_dissolve_task ~= nil then
        inst._kei_backupbody_dissolve_task:Cancel()
        inst._kei_backupbody_dissolve_task = nil
    end
    inst:Remove()
end

local function StartBackupBodyDissolve(inst)
    if not IsValid(inst) or inst.AnimState == nil then
        return
    end

    local duration = math.max(0, TUNING.KEI_BACKUP_BODY_LIFETIME or 30)
    if duration <= 0 then
        RemoveBackupBody(inst)
        return
    end

    local tick_time = math.max(TheSim:GetTickTime(), FRAMES)
    local elapsed = 0
    inst.AnimState:SetErosionParams(0, SHADER_CUTOFF_HEIGHT, -1.0)
    inst._kei_backupbody_dissolve_task = inst:DoPeriodicTask(tick_time, function(body)
        if not IsValid(body) then
            return
        end

        elapsed = elapsed + tick_time
        local amount = math.min(1, elapsed / duration)
        body.AnimState:SetErosionParams(amount, SHADER_CUTOFF_HEIGHT, -1.0)
        if amount >= 1 then
            if body._kei_backupbody_dissolve_task ~= nil then
                body._kei_backupbody_dissolve_task:Cancel()
                body._kei_backupbody_dissolve_task = nil
            end
            body._kei_backupbody_removing = true
            body:Remove()
        end
    end)
end

local function RestoreSkeletonPrefab(inst)
    if not inst.kei_backupbody_skeleton_saved then
        return
    end

    inst.skeleton_prefab = inst.kei_backupbody_skeleton_prefab
    inst.kei_backupbody_skeleton_prefab = nil
    inst.kei_backupbody_skeleton_saved = nil
end

local function OnBackupBodyRemoved(inst)
    if inst._kei_backupbody_dissolve_task ~= nil then
        inst._kei_backupbody_dissolve_task:Cancel()
        inst._kei_backupbody_dissolve_task = nil
    end
    ClearOwnerLink(inst)
end

local function OnBackupBodyHaunt(inst, doer)
    if inst._kei_backupbody_removing or inst._kei_backupbody_revive_pending then
        return false
    end
    if doer == nil
        or not doer:HasTag("playerghost")
        or doer.prefab ~= "kei"
        or inst._kei_backup_owner_userid == nil
        or doer.userid ~= inst._kei_backup_owner_userid
        or not HasEnoughReviveExperience(doer)
    then
        return false
    end

    -- 使用原版按来源坐标复活的分支，角色恢复时接管视觉表现。
    if inst._kei_backupbody_dissolve_task ~= nil then
        inst._kei_backupbody_dissolve_task:Cancel()
        inst._kei_backupbody_dissolve_task = nil
    end
    inst.AnimState:SetErosionParams(0, 0, 0)
    inst._kei_backupbody_revive_pending = true
    doer.kei_backupbody_pending = inst
    inst._kei_backupbody_original_prefab = inst.prefab
    inst.prefab = "wx78_backupbody"
    return true
end

local function SpawnBackupBody(owner)
    local body = SpawnPrefab(BACKUP_BODY_PREFAB)
    if body == nil then
        return nil
    end

    local x, y, z = owner.Transform:GetWorldPosition()
    body.Transform:SetPosition(x, y, z)
    body.Transform:SetRotation(owner.Transform:GetRotation())
    body._kei_backup_owner = owner
    body._kei_backup_owner_userid = owner.userid

    owner.kei_backupbody = body
    -- 备份体在死亡动画结束后才出现，溶解也从出现这一刻开始播放。
    StartBackupBodyDissolve(body)
    return body
end

function BackupBody.OnPlayerDeath(inst)
    if inst:HasTag("playerghost") then
        return
    end

    if not BackupBody.CanSpawnBackupBody(inst) or inst.kei_backupbody_pending then
        return
    end

    -- 备份体由死亡动画结束时的 makeplayerghost/playerdied 事件生成。
    -- 提前清空 skeleton_prefab，使原版死亡产物流程不会生成骨架。
    inst.kei_backupbody_pending = true
    inst.kei_backupbody_skeleton_prefab = inst.skeleton_prefab
    inst.kei_backupbody_skeleton_saved = true
    inst.skeleton_prefab = nil
end

function BackupBody.CanSpawnBackupBody(inst)
    local experience = GetExperience(inst)
    return experience ~= nil
        and (experience.total or 0) >= (TUNING.KEI_BACKUP_BODY_TOTAL_EXPERIENCE or 1000)
        and not IsValid(inst.kei_backupbody)
        and not inst.kei_backupbody_pending
end

function BackupBody.OnPlayerRespawned(inst)
    local body = inst.kei_backupbody_pending or inst.kei_backupbody
    if not IsValid(body) then
        inst.kei_backupbody_pending = nil
        inst.kei_backupbody = nil
        RestoreSkeletonPrefab(inst)
        return
    end

    local revived_from_backup = body._kei_backupbody_revive_pending == true
    if revived_from_backup then
        local experience = GetExperience(inst)
        local cost = TUNING.KEI_BACKUP_BODY_REVIVE_EXPERIENCE or 500
        if experience ~= nil and (experience.current or 0) >= cost then
            experience:DoDelta(-cost)
        end
    end

    if body._kei_backupbody_original_prefab ~= nil then
        body.prefab = body._kei_backupbody_original_prefab
    end
    inst.kei_backupbody_pending = nil
    inst.kei_backupbody = nil
    RestoreSkeletonPrefab(inst)
    ClearOwnerLink(body)
    if revived_from_backup and inst.sg ~= nil then
        body:AddTag("NOCLICK")
        body.AnimState:PlayAnimation("revive")
        body:ListenForEvent("animover", RemoveBackupBody)
        inst.sg:GoToState("kei_remnant_rebirth")
    else
        RemoveBackupBody(body)
    end
end

function BackupBody.OnPlayerRemoved(inst)
    if IsValid(inst.kei_backupbody) then
        RemoveBackupBody(inst.kei_backupbody)
    end
    inst.kei_backupbody = nil
    inst.kei_backupbody_pending = nil
    RestoreSkeletonPrefab(inst)
end

function BackupBody.ConfigureCommon(inst)
    local function OnDeathFinished(player)
        if not player.kei_backupbody_pending then
            return
        end

        player.kei_backupbody_pending = nil
        if BackupBody.CanSpawnBackupBody(player) then
            SpawnBackupBody(player)
        end

        -- 仅在当前死亡产物事件处理完后恢复，避免原版回调看到 skeleton_prefab。
        player:DoTaskInTime(0, RestoreSkeletonPrefab)
    end

    inst:ListenForEvent("makeplayerghost", OnDeathFinished)
    inst:ListenForEvent("playerdied", OnDeathFinished)
end

function BackupBody.ConfigurePlayer(inst)
    inst.CanSpawnBackupBody = BackupBody.CanSpawnBackupBody
    inst:ListenForEvent("death", BackupBody.OnPlayerDeath)
    inst:ListenForEvent("ms_respawnedfromghost", BackupBody.OnPlayerRespawned)
    inst:ListenForEvent("onremove", BackupBody.OnPlayerRemoved)
end

function BackupBody.MakePrefab()
    local inst = CreateEntity()

    inst.entity:AddTransform()
    inst.entity:AddAnimState()
    inst.entity:AddDynamicShadow()
    local physics = inst.entity:AddPhysics()
    inst.entity:AddNetwork()

    inst:AddTag("kei_backupbody")
    inst.Transform:SetNoFaced()
    inst.AnimState:SetBank("kei_remnant")
    inst.AnimState:SetBuild("kei_remnant")
    inst.AnimState:PlayAnimation("idle", true)
    inst.AnimState:SetLightOverride(.25)
    inst.DynamicShadow:SetSize(.85, .36)

    -- Keep a click target for the ghost action without making the body block
    -- characters, items, or terrain.
    physics:SetMass(0)
    physics:SetCollisionGroup(COLLISION.CHARACTERS)
    physics:SetCollisionMask(0)
    physics:SetSphere(0.5)

    inst.entity:SetPristine()

    if not TheWorld.ismastersim then
        return inst
    end

    inst.persists = false
    inst:AddComponent("inspectable")

    local hauntable = inst:AddComponent("hauntable")
    hauntable:SetHauntValue(TUNING.HAUNT_INSTANT_REZ)
    hauntable:SetOnHauntFn(OnBackupBodyHaunt)
    hauntable:SetAnimStateGetterFn(function(body)
        return body.AnimState
    end)

    inst:ListenForEvent("onremove", OnBackupBodyRemoved)
    return inst
end

return BackupBody
