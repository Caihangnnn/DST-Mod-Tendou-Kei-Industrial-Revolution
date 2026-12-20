local DroneAnimation = require("kei/drone/animation")
local HOVER_HEIGHT = 7

local function GetDroneSide(inst)
    local side = DroneAnimation.GetSide(inst, inst.sg.mem.drone_side)
    inst.sg.mem.drone_side = side
    return side
end

local function PlayDroneAnimation(inst, prefix, loop, paired, force, directional)
    return DroneAnimation.Play(inst, prefix, loop, GetDroneSide(inst), paired, force, directional)
end

local function ForceVisible(inst)
    inst:Show()
end

local function UpdateHoverMotion(inst, dt)
    if inst:IsAsleep() then
        return
    end

    local x, y, z = inst.Transform:GetWorldPosition()
    local t = inst.sg.statemem.t
    local target_height = HOVER_HEIGHT

    if t == nil and y < 2 then
        if y <= 0 then
            y = 0.01
            inst.Physics:Teleport(x, y, z)
        end
        t = math.asin((y - target_height) / target_height) * 3 * 1.2 / TWOPI
    end

    if t ~= nil and t < 0 then
        t = math.min(0, t + dt)
        target_height = target_height + math.sin(t * TWOPI / (3 * 1.2)) * target_height
        inst.sg.statemem.t = t
    end

    local vy = (target_height - y) * 15
    local auto_speed
    if inst._kei_rotor_follow_owner ~= nil or inst._kei_survey_target ~= nil or inst._kei_target_lock ~= nil then
        auto_speed = inst:UpdateAutoHeading(x, z)
    end
    local vx, old_vy, vz = inst.Physics:GetMotorVel()
    if auto_speed ~= nil then
        if vx == auto_speed and vz == 0 and old_vy == vy then
            return
        end
        vx, vz = auto_speed, 0
    end
    inst.Physics:SetMotorVel(vx, vy, vz)
end

local function UpdateHover(inst, dt)
    UpdateHoverMotion(inst, dt)
    ForceVisible(inst)
end

local function UpdateTakeoff(inst, dt)
    UpdateHover(inst, dt)
    local _, height = inst.Transform:GetWorldPosition()
    if height >= HOVER_HEIGHT - .25 then
        inst.sg:GoToState("flight")
    end
end

local LANDING_HEIGHT = 1.5
local LANDING_SPEED = 6

local function UpdateLanding(inst)
    if inst:IsAsleep() then
        return
    end

    local x, y, z = inst.Transform:GetWorldPosition()
    if y <= LANDING_HEIGHT then
        inst.Physics:Stop()
        inst.Physics:Teleport(x, 0.01, z)
        inst.sg:GoToState("land_pst")
        return
    end

    ForceVisible(inst)
    inst.Physics:SetMotorVel(0, -LANDING_SPEED, 0)
end

local function UpdateGround(inst)
    ForceVisible(inst)
end

local function SetAnimationTimeout(inst)
    local length = inst.AnimState:GetCurrentAnimationLength()
    inst.sg:SetTimeout(math.max(FRAMES, (length or 0) + FRAMES))
end

local states =
{
    State{
        name = "dormant",
        tags = { "idle", "dormant" },

        onenter = function(inst)
            ForceVisible(inst)
            local x, _, z = inst.Transform:GetWorldPosition()
            inst.Physics:Stop()
            inst.Physics:Teleport(x, 0.01, z)
            PlayDroneAnimation(inst, "idle_ground", true, false, true, true)
            if inst.is_ground_standby ~= nil then
                inst.is_ground_standby:set(true)
            end
        end,

        onexit = function(inst)
            if inst.is_ground_standby ~= nil then
                inst.is_ground_standby:set(false)
            end
        end,

        onupdate = UpdateGround,
    },

    State{
        name = "takeoff",
        tags = { "busy", "takeoff" },

        onenter = function(inst)
            PlayDroneAnimation(inst, "fly_loop", true, false, true, true)
            inst.Physics:Stop()
            inst.sg.mem.vel = Vector3(0, 0, 0)
            UpdateHover(inst, FRAMES)
        end,

        onupdate = UpdateTakeoff,
    },

    State{
        name = "flight",
        tags = { "idle", "airborne", "air_standby" },

        onenter = function(inst)
            ForceVisible(inst)
            inst.AnimState:SetBank("kei_drone")
            inst.AnimState:SetBuild("kei_drone")
            PlayDroneAnimation(inst, "fly_loop", true, false, true, true)
        end,

        onupdate = UpdateHover,
    },

    State{
        name = "landing_wait",
        tags = { "busy", "landing" },
        onenter = function(inst)
            inst.sg:SetTimeout(math.max(FRAMES, inst.projection_close_at - GetTime()))
        end,
        onupdate = UpdateHover,
        ontimeout = function(inst) inst.sg:GoToState("landing") end,
    },

    State{
        name = "landing",
        tags = { "busy", "landing" },

        onenter = function(inst)
            ForceVisible(inst)
            PlayDroneAnimation(inst, "fly_loop", true, false, true, true)
            inst.Physics:SetMotorVel(0, -LANDING_SPEED, 0)
        end,

        onupdate = UpdateLanding,
    },

    State{
        name = "land_pst",
        tags = { "busy", "landing" },

        onenter = function(inst)
            ForceVisible(inst)
            inst.Physics:Stop()
            PlayDroneAnimation(inst, "fly_pst", false, true, true)
            SetAnimationTimeout(inst)
        end,

        events =
        {
            EventHandler("animover", function(inst)
                if inst.AnimState:AnimDone() then
                    inst.sg:GoToState("dormant")
                end
            end),
        },

        ontimeout = function(inst)
            if inst.sg.currentstate ~= nil
                and inst.sg.currentstate.name == "land_pst"
            then
                inst.sg:GoToState("dormant")
            end
        end,
    },
}

return StateGraph("kei_rotor_surveyor", states, {}, "dormant")
