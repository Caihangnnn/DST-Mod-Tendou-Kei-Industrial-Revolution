local Sun = { SCALE = 1.45 }

local function IsFlower(inst)
    local style = inst._kei_device_style
    return style and inst[style.FLAG]:value()
end

-- Use the full panel size at every heading, including the placement preview.
local function ApplyPose(inst, flower)
    if flower then
        inst.Transform:SetNoFaced() -- Keep the indicator on the left.
    else
        inst.Transform:SetEightFaced()
    end
    inst.AnimState:SetScale(Sun.SCALE, Sun.SCALE)
end

function Sun.AttachPlacer(inst)
    ApplyPose(inst, false)
end

function Sun.ApplyFlowerPose(inst)
    ApplyPose(inst, true)
end

local function SetSunlight(inst)
    local r, _, b = TheSim:GetAmbientColour()
    if r == inst._sun_red and b == inst._sun_blue then return end
    inst._sun_red, inst._sun_blue = r, b
    local warm = math.max(0, r - b) / 255
    inst.AnimState:SetSymbolLightOverride("symbol0", r / 255)
    inst.AnimState:SetSymbolMultColour("symbol0", 1 - .4 * warm, 1 - .2 * warm, 1, 1)
    inst.AnimState:SetSymbolLightOverride("sun_glow", math.max(r / 255, .78))
    inst.AnimState:SetSymbolMultColour("sun_glow", 1 - .48 * warm, 1 - .12 * warm, 1, 1)
    if IsFlower(inst) then
        -- Match the other plant skins in warm light without tinting the petals.
        local tint = math.min(.41, warm)
        inst.AnimState:SetSymbolLightOverride("foliage", r / 255)
        inst.AnimState:SetSymbolMultColour("foliage", 1 - 1.75 * tint, 1 - .55 * tint, 1, 1)
    end
end

local function RefreshAppearance(inst)
    ApplyPose(inst, IsFlower(inst))
    inst._sun_red = nil
    SetSunlight(inst)
end

local function SunWake(inst)
    RefreshAppearance(inst)
    if not inst._sun_task then inst._sun_task = inst:DoPeriodicTask(.2, SetSunlight) end
end

local function SunSleep(inst)
    if inst._sun_task then inst._sun_task:Cancel() inst._sun_task = nil end
end

local function OnSolarDeploy(inst)
    inst.AnimState:PlayAnimation("deploy", false)
    inst.AnimState:PushAnimation("on", true)
end

-- The flower and panel have identical clip lengths, including dusk variants.
-- Restore the pending loop as well as the current frame when reskinning.
function Sun.Swap(inst, bank)
    local anim = inst.AnimState
    local loop = inst._kei_powered:value() and inst.kei_power_work_animation or inst.kei_power_idle_animation
    local clip = loop
    if anim:IsCurrentAnimation("deploy") then
        clip = "deploy"
    elseif anim:IsCurrentAnimation(inst.kei_power_work_pre_animation) then
        clip = inst.kei_power_work_pre_animation
    elseif anim:IsCurrentAnimation(inst.kei_power_work_post_animation) then
        clip = inst.kei_power_work_post_animation
    end
    local frame = anim:GetCurrentAnimationFrame()
    anim:SetBankAndPlayAnimation(bank, clip, clip == loop)
    anim:SetBuild(bank)
    anim:SetFrame(frame)
    if clip ~= loop then anim:PushAnimation(loop, true) end
    if not TheNet:IsDedicated() and not inst:IsAsleep() then RefreshAppearance(inst) end
end

-- Select the light strip before the stock transition selector runs.
-- While switching off, retain the last live variant for the entire descent.
function Sun.Prepare(inst, powered)
    if not powered then return end
    -- A client's phase callback runs before worldstate updates isdusk.
    local dusk = TheWorld.state.phase == "dusk"
    local clip = dusk and "working_dusk" or "working_loop"
    local previous = inst.kei_power_work_animation
    if previous == clip then return end
    local previous_pre = inst.kei_power_work_pre_animation
    inst.kei_power_work_pre_animation = dusk and "dusk_pre" or "working_pre"
    inst.kei_power_work_post_animation = dusk and "dusk_pst" or "working_pst"
    inst.kei_power_work_animation = clip
    if not inst.kei_power_animation_powered then return end

    -- Both variants share frame timings. Keep the panel at the same height
    -- if the light changes partway through raising it.
    local anim = inst.AnimState
    if anim:IsCurrentAnimation(previous_pre) then
        local frame = anim:GetCurrentAnimationFrame()
        anim:PlayAnimation(inst.kei_power_work_pre_animation, false)
        anim:SetFrame(frame)
        anim:PushAnimation(clip, true)
    elseif IsFlower(inst) then
        anim:PlayAnimation(dusk and "bud_half" or "bud_full", false)
        anim:PushAnimation(clip, true)
    elseif anim:IsCurrentAnimation(previous) then
        local frame = anim:GetCurrentAnimationFrame()
        anim:PlayAnimation(clip, true)
        anim:SetFrame(frame)
    end
end

local function OnPhase(inst, phase)
    if phase ~= "night" and inst._kei_powered:value() then Sun.Prepare(inst, true) end
end

function Sun.Attach(inst)
    if not TheNet:IsDedicated() then
        inst.OnEntityWake, inst.OnEntitySleep = SunWake, SunSleep
        inst:ListenForEvent("onremove", SunSleep)
        if not inst:IsAsleep() then SunWake(inst) end
    end
    if TheWorld.ismastersim then
        inst:ListenForEvent("onbuilt", OnSolarDeploy)
    else
        inst:WatchWorldState("phase", OnPhase)
        inst:ListenForEvent(inst._kei_device_style.DIRTY, function(entity)
            if not entity:IsAsleep() then RefreshAppearance(entity) end
        end)
    end
end

return Sun
