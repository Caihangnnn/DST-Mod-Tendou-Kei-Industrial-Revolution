-- Petrol engine presentation only. Fuel consumption and output remain in the grid.
local Petrol = {}
local TURN, START, BRAKE, BUILD = 23, 25, 20, 42

local function CurrentPhase(anim)
    -- Flywheel position measured in full-speed frames. The loop has two turns.
    local i = anim:GetCurrentAnimationFrame()
    if anim:IsCurrentAnimation("working_pre") then return i * i / (2 * START) end
    if anim:IsCurrentAnimation("working_loop") then return START / 2 + i end
    if anim:IsCurrentAnimation("coast") then return i - BRAKE / 2 end
    if anim:IsCurrentAnimation("working_pst") then return -(BRAKE - i) ^ 2 / (2 * BRAKE) end
end

-- The oil indicator stays on the left when the camera turns. Match the
-- placement preview, and restore the default flywheel's facing on removal.
function Petrol.ApplyAppearance(inst, enabled)
    if enabled then
        inst.Transform:SetNoFaced()
    else
        inst.Transform:SetEightFaced()
    end
    if not TheNet:IsDedicated() then
        local anim = inst.AnimState
        anim:SetSymbolMultColour("symbol0", enabled and .66 or 1, enabled and .96 or 1, 1, 1)
        anim:SetSymbolMultColour("petrol_lit", 1, enabled and .88 or 1, enabled and .97 or 1, 1)
        anim:SetSymbolMultColour("energy_meter_fill", 1, enabled and .82 or 1, enabled and .89 or 1, 1)
        -- A narrow slit needs a brighter fill at night than the stock tank.
        anim:SetSymbolLightOverride("energy_meter_fill", enabled and .84 or .46)
    end
end

-- Pick the closest authored trail. No per-tick tasks or particle entities.
local function StopBamboo(inst)
    local anim = inst.AnimState
    local frame = anim:GetCurrentAnimationFrame()
    local clip
    if anim:IsCurrentAnimation("working_loop") then
        local index = math.floor(frame / 2 + .5) % TURN
        clip = index == 0 and "coast" or "drift_" .. index
    elseif anim:IsCurrentAnimation("working_pre") and frame > 1 then
        local index = math.floor(frame / 3 + .5)
        clip = index == 8 and "coast" or "quench_" .. index
    end
    inst._kei_petrol_trail = clip
    if clip then
        anim:PlayAnimation(clip)
        anim:PushAnimation("working_pst", false)
        anim:PushAnimation("on", true)
    else
        anim:PlayAnimation("on", true)
    end
end

local function StartBamboo(inst)
    local anim, trail = inst.AnimState, inst._kei_petrol_trail
    inst._kei_petrol_trail = nil
    -- A short pulse can reconnect while the fire is still bright.
    if trail and anim:IsCurrentAnimation(trail) and anim:GetCurrentAnimationFrame() < 4 then
        local frame = anim:GetCurrentAnimationFrame()
        local warm = trail:match("^quench_(%d+)$")
        if not warm then
            local phase = tonumber(trail:match("^drift_(%d+)$")) or 0
            anim:PlayAnimation("working_loop", true)
            anim:SetFrame((2 * phase + frame) % (2 * TURN))
            return
        end
        anim:PlayAnimation("working_pre")
        anim:SetFrame(3 * tonumber(warm))
    else
        anim:PlayAnimation("working_pre")
    end
    anim:PushAnimation("working_loop", true)
end

-- All shared clips use the same frame counts. Keep the original assembly
-- task, then restore any queued clips and redraw the gauge in the new bank.
function Petrol.Swap(inst, bank)
    local anim, trail = inst.AnimState, inst._kei_petrol_trail
    local time = anim:GetCurrentAnimationTime()
    local clip = "on"
    if anim:IsCurrentAnimation("deploy") then
        clip = "deploy"
    elseif anim:IsCurrentAnimation("working_pre") then
        clip = "working_pre"
    elseif anim:IsCurrentAnimation("working_loop") then
        clip = "working_loop"
    elseif anim:IsCurrentAnimation("coast") or (trail and anim:IsCurrentAnimation(trail)) then
        clip = "coast"
    elseif anim:IsCurrentAnimation("working_pst") then
        clip = "working_pst"
    end
    inst._kei_petrol_trail = nil
    anim:SetBankAndPlayAnimation(bank, clip, clip == "on" or clip == "working_loop")
    anim:SetBuild(bank)
    if time and time > 0 then anim:SetTime(time) end
    if clip == "working_pre" then
        anim:PushAnimation("working_loop", true)
    elseif clip == "coast" or clip == "working_pst" then
        if clip == "coast" then anim:PushAnimation("working_pst", false) end
        anim:PushAnimation("on", true)
    end
    inst.kei_petrol_meter_level = nil
    inst:UpdateFuelMeter()
end

local function Play(inst, powered)
    local style = inst._kei_device_style
    if not POPULATING and style and inst[style.FLAG]:value() then
        if powered then return StartBamboo(inst) end
        return StopBamboo(inst)
    end
    local anim = inst.AnimState
    local phase = CurrentPhase(anim)
    if POPULATING then
        anim:PlayAnimation(powered and "working_loop" or "on", true)
    elseif powered then
        if phase then
            anim:PlayAnimation("working_loop", true)
            anim:SetFrame(math.floor(phase - START / 2 + .5) % TURN)
        else
            anim:PlayAnimation("working_pre")
            anim:PushAnimation("working_loop", true)
        end
    elseif phase then
        -- Cut the ignition and lamp immediately, then brake at the next stop.
        anim:PlayAnimation("coast")
        anim:SetFrame(math.floor(phase + BRAKE / 2 + .5) % TURN)
        anim:PushAnimation("working_pst", false)
        anim:PushAnimation("on", true)
    else
        anim:PlayAnimation("on", true)
    end
end

function Petrol.SetPowered(inst, powered)
    if inst.kei_power_animation_powered == powered then return end
    inst.kei_power_animation_powered = powered
    if TheWorld.ismastersim and not inst._kei_petrol_assembling then
        Play(inst, powered)
    end
end

local function FinishAssembly(inst)
    inst._kei_petrol_assembling = nil
    Play(inst, inst._kei_powered:value())
end

local function OnBuilt(inst)
    inst.AnimState:PlayAnimation("deploy")
    inst._kei_petrol_assembling = inst:DoTaskInTime(BUILD * FRAMES, FinishAssembly)
end

function Petrol.SetUp(inst)
    inst.AnimState:SetSymbolLightOverride("petrol_lit", 1)
    inst.AnimState:SetSymbolLightOverride("energy_meter_fill", .46)
    if TheWorld.ismastersim then inst:ListenForEvent("onbuilt", OnBuilt) end
end

return Petrol
