local PilotBody = {}

function PilotBody.GetOperator(owner)
    return owner._kei_pilot_session and owner._kei_pilot_session.body or owner
end

local function SetPilotSession(owner, session)
    owner._kei_pilot_session = session
    local light = owner.kei_personal_light
    if light and light:IsValid() then
        PilotBody.GetOperator(owner):AddChild(light)
    end
end

local function Position(session)
    if session.platform and session.platform:IsValid() then
        return session.platform.entity:LocalToWorldSpace(session.rx, session.ry, session.rz)
    end
    return session.x, session.y, session.z
end

function PilotBody.Stop(owner)
    local session = owner._kei_pilot_session
    if not session then return end
    owner:RemoveEventCallback("player_despawn", session.leave)
    owner.GetSaveRecord = session.save
    owner.Physics:Teleport(Position(session))
    owner.Transform:SetRotation(session.rotation)
    SetPilotSession(owner, nil)
    owner.components.health:SetInvincible(session.was_invincible)
    if owner.components.drownable then owner.components.drownable.enabled = session.drownable end
    for _, tag in ipairs(session.added_tags) do owner:RemoveTag(tag) end
    if owner.components.talker then
        owner.components.talker:StopIgnoringAll("kei_rotor_pilot")
    end
    owner:Show()
    if session.body:IsValid() then
        session.body:Remove()
    end
end

function PilotBody.Start(owner)
    if owner._kei_pilot_session then return true end
    local health = owner.components.health
    if not health or health:IsDead() then return false end
    local body = SpawnPrefab("kei_rotor_pilot_body")
    if not body then return false end
    local x, y, z = owner.Transform:GetWorldPosition()
    local platform = owner:GetCurrentPlatform()
    local session = { x = x, y = y, z = z, rotation = owner.Transform:GetRotation(),
        body = body, platform = platform, added_tags = {}, save = owner.GetSaveRecord,
        was_invincible = health.invincible == true }
    if platform then
        session.rx, session.ry, session.rz = platform.entity:WorldToLocalSpace(x,y,z)
        body.entity:SetParent(platform.entity)
        body.Transform:SetPosition(session.rx, session.ry, session.rz)
    else
        body.Transform:SetPosition(x, y, z)
    end
    body.Transform:SetRotation(session.rotation)
    SetPilotSession(owner, session)
    health:SetInvincible(true)
    session.leave = function() PilotBody.Stop(owner) end
    owner:ListenForEvent("player_despawn", session.leave)
    -- A snapshot taken in flight must resume where the operator was standing.
    owner.GetSaveRecord = function(player)
        local record, refs = session.save(player)
        record.x, record.y, record.z = Position(session)
        record.puid, record.rx, record.ry, record.rz = nil, nil, nil, nil
        if platform and platform:IsValid() then
            record.puid = platform.components.walkableplatform:GetUID()
            record.rx, record.ry, record.rz = session.rx, session.ry, session.rz
        end
        return record, refs
    end
    for _, tag in ipairs({ "notarget", "noattack", "NOCLICK", "NOBLOCK" }) do
        if not owner:HasTag(tag) then
            owner:AddTag(tag)
            table.insert(session.added_tags, tag)
        end
    end
    if owner.components.drownable then
        session.drownable = owner.components.drownable.enabled
        owner.components.drownable.enabled = false
    end
    if owner.components.talker then
        owner.components.talker:IgnoreAll("kei_rotor_pilot")
        owner.components.talker:ShutUp()
    end
    owner:Hide()
    owner.components.combat:SetTarget(nil)
    owner:PushEvent("transfercombattarget")
    return true
end

function PilotBody.Follow(owner, drone)
    if owner._kei_pilot_session and owner:GetDistanceSqToInst(drone) > 4 then
        local x, _, z = drone.Transform:GetWorldPosition()
        owner.Physics:Teleport(x, 0, z)
    end
end

return PilotBody
