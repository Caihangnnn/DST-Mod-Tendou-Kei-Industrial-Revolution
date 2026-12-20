-- 巡风每格 50 W，三叶听风以花灯表示同一台风机的实际出力。
local Wind = { MAX_WATTS = 500 }
local BANK = "kei_wind_turbine"
local SEASONS = {
    spring = { watts = 400, rate = 0.91, name = "春季" },
    summer = { watts = 150, rate = 0.43, name = "夏季" },
    autumn = { watts = 300, rate = 0.72, name = "秋季" },
    winter = { watts = 500, rate = 1.10, name = "冬季" },
}

local function CurrentWind()
    return SEASONS[TheWorld.state.season] or SEASONS.autumn
end

local function Availability(inst)
    return inst._wind_erecting and 0 or CurrentWind().watts / Wind.MAX_WATTS
end

function Wind.Describe(inst)
    local season = CurrentWind()
    return string.format("%s风力 %d W | 本机输出 %d W",
        season.name, season.watts, inst._kei_powered:value() and season.watts or 0)
end

-- Both builds share the "wind_meter" slot. Refresh when only the skin changes,
-- too. A remote client's power, season and skin events can arrive in any order.
local function CurrentBank(inst)
    local style = inst._kei_device_style
    return style and inst[style.FLAG]:value() and style.BUILD or BANK
end

local function Refresh(inst)
    local season, bank = CurrentWind(), CurrentBank(inst)
    local watts = inst._kei_powered:value() and season.watts or 0
    if inst._wind_watts == watts and inst._wind_build == bank then return end
    inst._wind_watts, inst._wind_build = watts, bank
    local anim = inst.AnimState
    if watts > 0 then
        anim:OverrideSymbol("wind_meter", bank, "wind_" .. watts)
        anim:SetDeltaTimeMultiplier(season.rate)
    else
        anim:ClearOverrideSymbol("wind_meter")
        anim:SetDeltaTimeMultiplier(1)
    end
end

-- The leaves need more compensation for amber daylight than the timber.
-- The power indicator retains its own light channel and never casts light.
function Wind.UpdateLighting(inst, ambient, warmth)
    local a, warm = inst.AnimState, math.min(.41, warmth)
    a:SetSymbolLightOverride("lab", ambient)
    a:SetSymbolMultColour("lab", 1 - 1.21 * warm, 1 - .89 * warm, 1 - .08 * warm, 1)
    a:SetSymbolLightOverride("foliage", ambient)
    a:SetSymbolMultColour("foliage", 1 - 1.69 * warm, 1 - .68 * warm, 1, 1)
    a:SetSymbolLightOverride("rosette", ambient)
    a:SetSymbolMultColour("rosette", 1 - 1.94 * warm, 1 - .73 * warm, 1, 1)
    a:SetSymbolLightOverride("seed", ambient)
    a:SetSymbolMultColour("seed", 1 - .81 * warm, 1 - .65 * warm, 1, 1)
    a:SetSymbolLightOverride("lab_glow", math.max(.7, ambient))
end

-- Use the original 30 Hz curve as a common time unit, not the denser
-- sample index in anim.bin. The loop, launch and brake have different rates.
-- The metal arms repeat after 120 degrees. The leaves have individual veins,
-- so they turn through all three sectors before the same leaf is on top.
local SWEEP, RAMP, BRAKE = 33, 22, 66
local SUFFIX = { [0] = "", "_b", "_c" }
local CLIPS = { "working_loop", "working_pre", "working_pst", "idle" }

local function ReadClip(anim)
    if anim:IsCurrentAnimation("deploy") then return "deploy", 0 end
    for sector = 0, 2 do
        for _, clip in ipairs(CLIPS) do
            if anim:IsCurrentAnimation(clip .. SUFFIX[sector]) then return clip, sector end
        end
    end
    return "idle", 0
end

-- After braking, the next leaf rests at the top. Keep that pose for the next
-- start. Only the server queues animations, including when changing banks.
local function Play(inst, clip, sector, frame, swap)
    local anim = inst.AnimState
    local count = CurrentBank(inst) == BANK and 1 or 3
    local suffix = SUFFIX[sector % count]
    local loop = clip == "working_loop" or clip == "idle"
    if swap then
        anim:SetBankAndPlayAnimation(swap, clip .. suffix, loop)
        anim:SetBuild(swap)
    else
        anim:PlayAnimation(clip .. suffix, loop)
    end
    if frame then
        if clip == "working_loop" then frame = frame % (SWEEP * count) end
        anim:SetTime(frame * FRAMES)
    end
    if clip == "working_pre" then
        anim:PushAnimation("working_loop" .. suffix, true)
    elseif clip == "working_pst" then
        anim:PushAnimation("idle" .. SUFFIX[(sector + 1) % count], true)
    elseif clip == "deploy" then
        anim:PushAnimation("idle", true)
    end
end

function Wind.Swap(inst, bank)
    local anim = inst.AnimState
    local clip, sector = ReadClip(anim)
    Play(inst, clip, sector, anim:GetCurrentAnimationTime() / FRAMES, bank)
    inst.MiniMapEntity:SetIcon(bank .. ".tex")
    Refresh(inst)
end

local function BladePhase(clip, frame)
    if clip == "working_loop" then
        return frame + RAMP / 2
    elseif clip == "working_pre" then
        return frame * frame / (2 * RAMP)
    elseif clip == "working_pst" then
        return SWEEP - math.max(0, BRAKE - frame)^2 / (2 * BRAKE)
    end
end

function Wind.SetPowered(inst, powered)
    Refresh(inst)
    if inst.kei_power_animation_powered == powered then return end
    inst.kei_power_animation_powered = powered
    if not TheWorld.ismastersim then return end
    local anim = inst.AnimState
    local clip, sector = ReadClip(anim)
    local phase = BladePhase(clip, anim:GetCurrentAnimationTime() / FRAMES)
    if powered then
        if phase then
            Play(inst, "working_loop", sector, phase - RAMP / 2)
        else
            Play(inst, "working_pre", sector)
        end
    elseif phase then
        local start = BRAKE * (1 - math.sqrt(1 - phase % SWEEP / SWEEP))
        Play(inst, "working_pst", sector + math.floor(phase / SWEEP), start)
    else
        Play(inst, "idle", sector)
    end
end

local function OnBuilt(inst)
    inst._wind_erecting = true
    inst.AnimState:PlayAnimation("deploy")
    inst.AnimState:PushAnimation("idle", true)
    inst:DoTaskInTime(46 * FRAMES, function(entity)
        entity._wind_erecting = nil
    end)
end

function Wind.Attach(inst)
    inst.entity:AddMiniMapEntity()
    inst.MiniMapEntity:SetIcon(BANK .. ".tex")
    if not TheNet:IsDedicated() then
        -- The housing and lens use the existing industrial station lighting.
        inst.AnimState:SetSymbolLightOverride("wind_meter", 0.95)
    end
    inst:WatchWorldState("season", Refresh)
    if not TheWorld.ismastersim and inst._kei_device_style then
        inst:ListenForEvent(inst._kei_device_style.DIRTY, Refresh)
        inst:DoTaskInTime(0, Refresh)
    end
    if TheWorld.ismastersim then
        inst.GetGenerationAvailability = Availability
        inst:ListenForEvent("onbuilt", OnBuilt)
    end
end

function Wind.AttachPlacer(inst)
    inst.components.placer.snaptogrid = false
    inst.components.placer.snap_to_tile = true
end

return Wind
