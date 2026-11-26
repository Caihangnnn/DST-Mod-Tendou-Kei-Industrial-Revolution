local TargetLock = {
    BANK = "kei_rotor_target_lock",
}

-- 接受鼠标能点到的联网实体，包括玩家、建筑和地上的物品。
function TargetLock.IsSelectable(target)
    return type(target) == "table" and target.Network ~= nil and target.Transform ~= nil
        and target:IsValid() and not target:HasTag("INLIMBO") and target.entity:IsVisible()
        and not target:HasTag("NOCLICK")
end

function TargetLock.Clear(drone, return_to_owner)
    local lock = drone._kei_target_lock
    if lock == nil then return end

    if lock.marker ~= nil and lock.marker:IsValid() then
        lock.marker:Remove()
    end
    if return_to_owner then
        -- 返航只持续到主人身旁，不开启轮盘的跟随模式。
        lock.target, lock.marker = nil, nil
    else
        drone._kei_target_lock = nil
    end
    drone:StopRotorMovement()
end

function TargetLock.Set(drone, target)
    local lock = drone._kei_target_lock
    if lock ~= nil and lock.target == target then return true end

    local marker = SpawnPrefab("kei_rotor_target_lock_fx")
    if marker == nil then return false end
    TargetLock.Clear(drone)
    drone:SetSurveyTarget(nil)
    target:AddChild(marker)
    drone._kei_target_lock = { target = target, marker = marker }
    return true
end

function TargetLock.GetDestination(drone, stop_distance)
    local lock = drone._kei_target_lock
    local owner = drone._kei_drone_owner
    if owner == nil or not owner:IsValid() or owner:HasTag("playerghost") then
        TargetLock.Clear(drone)
        return nil
    end

    local owner_distance_sq = drone:GetDistanceSqToInst(owner)
    if lock.target ~= nil then
        local range = TUNING.KEI_ROTOR_TARGET_LOCK_RANGE
        if owner_distance_sq <= range * range and TargetLock.IsSelectable(lock.target) then
            return lock.target
        end
        TargetLock.Clear(drone, true)
    end
    if owner_distance_sq > stop_distance * stop_distance then
        return owner
    end
    TargetLock.Clear(drone)
end

return TargetLock
