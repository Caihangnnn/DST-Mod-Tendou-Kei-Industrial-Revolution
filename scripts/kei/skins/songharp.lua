-- The lab owns progress and power. This module only changes presentation.
-- Frame indices are zero-based at 30 Hz and match the authored songharp bank.
local Harp = {}
local LOOP, SEGMENT, INTRO = 56, 4, 16
local routes = {}
for i = 0, LOOP / SEGMENT - 1 do
    routes[i] = string.format("perch_%02d", i)
end

local function Play(a, clip, frame, loop)
    a:PlayAnimation(clip, loop == true)
    if frame and frame > 0 then a:SetFrame(frame) end
end

local function CurrentRoute(a)
    for i = 0, LOOP / SEGMENT - 1 do
        if a:IsCurrentAnimation(routes[i]) then return i end
    end
end

-- Calibrate the wood independently so it stays as warm as the daylight
-- reference while the leaves and petals keep their cool hues.
function Harp.UpdateLighting(inst, ambient, warmth)
    local a = inst.AnimState
    local warm = math.min(.41, warmth)
    a:SetSymbolLightOverride("lab", ambient)
    a:SetSymbolMultColour("lab", 1 - 1.65 * warm, 1 - 1.04 * warm, 1, 1)
    a:SetSymbolLightOverride("harp_wood", ambient)
    a:SetSymbolMultColour("harp_wood", 1 - .72 * warm, 1 - .45 * warm, 1 - .06 * warm, 1)
    a:SetSymbolLightOverride("harp_iris", ambient)
    a:SetSymbolMultColour("harp_iris", 1 - 1.98 * warm, 1 - 1.36 * warm, 1, 1)
    a:SetSymbolLightOverride("harp_bird", ambient)
    a:SetSymbolMultColour("harp_bird", 1 - .61 * warm, 1 - .33 * warm, 1, 1)
    a:SetSymbolLightOverride("lab_glow", math.max(.7, ambient))
end

function Harp.SetWorking(inst, active)
    local a = inst.AnimState
    local loop = active and "working_loop" or "on"
    local f = a:GetCurrentAnimationFrame()
    local route = CurrentRoute(a)
    if POPULATING then
        Play(a, loop, 0, true)
    elseif a:IsCurrentAnimation("place") or (route and f >= SEGMENT) then
        -- Once the bird has committed to landing, finish before taking off.
        Play(a, route and routes[route] or "place", f)
        if active then a:PushAnimation("working_pre", false) end
        a:PushAnimation(loop, true)
    elseif active and route then
        Play(a, loop, route * SEGMENT + f, true)
    elseif not active and a:IsCurrentAnimation("working_loop") then
        -- Each return shares its opening poses with a slice of the orbit.
        f = f % LOOP
        Play(a, routes[math.floor(f / SEGMENT)], f % SEGMENT)
        a:PushAnimation(loop, true)
    elseif a:IsCurrentAnimation(active and "working_pst" or "working_pre") then
        Play(a, active and "working_pre" or "working_pst", math.max(0, INTRO - 1 - f))
        a:PushAnimation(loop, true)
    elseif active then
        Play(a, "working_pre")
        a:PushAnimation(loop, true)
    else
        Play(a, loop, 0, true)
    end
end

function Harp.Swap(inst, bank, enabled)
    local a = inst.AnimState
    local active = inst._kei_powered:value()
    local loop = active and "working_loop" or "on"
    local clip = a:IsCurrentAnimation("place") and "place"
        or active and a:IsCurrentAnimation("working_pre") and "working_pre"
        or not active and a:IsCurrentAnimation("working_pst") and "working_pst"
    local f = a:GetCurrentAnimationFrame()
    -- Keep the placement frame. Other clips have different lengths in the
    -- default laboratory and the harp, so preserve their relative phase.
    if clip ~= "place" then
        if clip or (active and a:IsCurrentAnimation(loop)) then
            local frames = clip and (enabled and INTRO or 24) or (enabled and LOOP or 120)
            local phase = f * FRAMES / a:GetCurrentAnimationLength()
            f = math.min(frames - 1, math.floor(phase * frames + .5))
        else
            f = 0
        end
    end
    a:SetBank(bank)
    a:SetBuild(bank)
    Play(a, clip or loop, f, not clip)
    if clip then a:PushAnimation(loop, true) end
end

return Harp
