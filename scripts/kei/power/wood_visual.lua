-- The existing fuel component and grid remain the only sources of state.
local Wood = {}
local BUILD, START, STOP = 46, 44, 23
local MARKS = 48 -- Six segments with eight fill steps each.

local function UpdateFuelMeter(inst)
    local fuel = inst.components.fueled
    local mark = math.clamp(math.ceil(MARKS * fuel.currentfuel / fuel.maxfuel - 1e-8), 0, MARKS)
    if inst.kei_wood_meter_level == mark then return end
    inst.kei_wood_meter_level = mark
    if mark > 0 then
        inst.AnimState:OverrideSymbol("wood_meter", inst.AnimState:GetBuild(), string.format("wood_meter_mark_%02d", mark))
    else
        inst.AnimState:ClearOverrideSymbol("wood_meter")
    end
end

-- Match the single-facing placement preview, with the resin gauge always
-- on the right. Keep the sap distinct against the pale shell in warm light.
function Wood.ApplyAppearance(inst, enabled)
    if enabled then
        inst.Transform:SetNoFaced()
    else
        inst.Transform:SetEightFaced()
    end
    if not TheNet:IsDedicated() then
        inst.AnimState:SetSymbolMultColour("symbol0", enabled and .94 or 1, enabled and .88 or 1, 1, 1)
        inst.AnimState:SetSymbolMultColour("wood_meter", 1, enabled and .76 or 1, enabled and .87 or 1, 1)
    end
end

-- The cap releases three puffs every 133 frames. Each 23-frame stop starts
-- at a different point along the plume, then lets the existing smoke drift out.
local stops = { "working_pst" }
for i = 1, 15 do stops[i + 1] = "coolcap_" .. i end

local function IsStopping(anim)
    for _, name in ipairs(stops) do
        if anim:IsCurrentAnimation(name) then return true end
    end
    return false
end

local function StopClip(inst)
    local anim, style = inst.AnimState, inst._kei_device_style
    if style and inst[style.FLAG]:value() and anim:IsCurrentAnimation("working_loop") then
        local phase = math.floor(anim:GetCurrentAnimationTime() / FRAMES * 3 * #stops / 133 + .5)
        return stops[phase % #stops + 1]
    end
    return stops[1]
end

-- The two banks share the build timer, warm-up and working loop. The default
-- bank has just one stop. Keep the playhead and requeue its destination.
function Wood.Swap(inst, bank)
    local anim = inst.AnimState
    local time = anim:GetCurrentAnimationTime()
    local clip, nextclip = "on", nil
    if anim:IsCurrentAnimation("deploy") then
        clip = "deploy" -- FinishAssembly already owns the transition.
    elseif anim:IsCurrentAnimation("working_pre") then
        clip, nextclip = "working_pre", "working_loop"
    elseif anim:IsCurrentAnimation("working_loop") then
        clip = "working_loop"
    elseif IsStopping(anim) then
        clip, nextclip = "working_pst", "on"
    end
    anim:SetBankAndPlayAnimation(bank, clip, clip == "on" or clip == "working_loop")
    anim:SetBuild(bank)
    if time and time > 0 then anim:SetTime(time) end
    if nextclip then anim:PushAnimation(nextclip, true) end

    -- Same fuel level, different backing symbol and UVs.
    inst.kei_wood_meter_level = nil
    UpdateFuelMeter(inst)
end

local function Play(inst, powered)
    local anim = inst.AnimState
    local loop = powered and "working_loop" or "on"
    if POPULATING then
        anim:PlayAnimation(loop, true)
        return
    end

    -- Reverse the heat in the sight glass at its current height after a short pulse.
    local frame
    if powered and IsStopping(anim) then
        frame = START * (1 - anim:GetCurrentAnimationFrame() / STOP)
    elseif not powered and anim:IsCurrentAnimation("working_pre") then
        frame = STOP * (1 - anim:GetCurrentAnimationFrame() / START)
    end
    local length = powered and START or STOP
    if frame and frame >= length - .5 then
        anim:PlayAnimation(loop, true)
    else
        anim:PlayAnimation(powered and "working_pre" or StopClip(inst))
        if frame then anim:SetFrame(math.floor(frame + .5)) end
        anim:PushAnimation(loop, true)
    end
end

function Wood.SetPowered(inst, powered)
    if inst.kei_power_animation_powered == powered then return end
    inst.kei_power_animation_powered = powered
    if TheWorld.ismastersim and not inst._kei_wood_assembling then
        if not powered and inst.AnimState:IsCurrentAnimation("on") then return end
        Play(inst, powered)
    end
end

local function FinishAssembly(inst)
    inst._kei_wood_assembling = nil
    if inst._kei_powered:value() then
        Play(inst, true)
    else
        inst.AnimState:PlayAnimation("on", true)
    end
end

local function OnBuilt(inst)
    inst.AnimState:PlayAnimation("deploy")
    inst._kei_wood_assembling = inst:DoTaskInTime(BUILD * FRAMES, FinishAssembly)
end

function Wood.SetUp(inst)
    inst.AnimState:SetSymbolLightOverride("wood_fire", 1)
    inst.AnimState:SetSymbolLightOverride("wood_meter", .7)
    if TheWorld.ismastersim then
        inst.UpdateFuelMeter = UpdateFuelMeter
        inst:ListenForEvent("onbuilt", OnBuilt)
    end
end

return Wood
