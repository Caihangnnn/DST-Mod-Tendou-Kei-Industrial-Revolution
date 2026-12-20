-- Present the station state with a perched butterfly and four flower bells. The power grid and research component
-- still decide when the lab is working. Frame numbers are zero-based at 30 Hz.
local Chime = {}
local LOOP, SEGMENT, INTRO = 56, 4, 16
local routes = {}
local gold = { "nectar", "wings", "butterfly" }
for i = 0, LOOP / SEGMENT - 1 do
    routes[i] = {
        lift = string.format("lift_%02d", i),
        fold = string.format("fold_%02d", i),
        land = string.format("land_%02d", i),
        start = i * SEGMENT,
    }
end

local function Play(a, clip, frame, loop)
    a:PlayAnimation(clip, loop == true)
    if frame and frame > 0 then a:SetFrame(frame) end
end

local function CurrentRoute(a)
    for i = 0, LOOP / SEGMENT - 1 do
        local route = routes[i]
        if a:IsCurrentAnimation(route.lift) then return route, "lift" end
        if a:IsCurrentAnimation(route.fold) then return route, "fold" end
        if a:IsCurrentAnimation(route.land) then return route, "land" end
    end
end

-- Keep the original red bark and the brighter bells separate. Compensate
-- for warm daylight without lighting up the whole plant after dark.
function Chime.UpdateLighting(inst, ambient, warmth)
    local a = inst.AnimState
    local warm = math.min(.41, warmth)
    a:SetSymbolLightOverride("lab", ambient)
    a:SetSymbolMultColour("lab", 1 - 2.06 * warm, 1 - .57 * warm, 1, 1)
    a:SetSymbolLightOverride("winewood", ambient)
    a:SetSymbolMultColour("winewood", 1 - .98 * warm, 1 - 1.53 * warm, 1, 1)
    a:SetSymbolLightOverride("bellpetal", ambient)
    a:SetSymbolMultColour("bellpetal", 1 - 1.48 * warm, 1 - 1.56 * warm, 1, 1)
    a:SetSymbolLightOverride("florets", ambient)
    a:SetSymbolMultColour("florets", 1 - 1.72 * warm, 1 - 1.53 * warm, 1, 1)
    for _, part in ipairs(gold) do
        a:SetSymbolLightOverride(part, ambient)
        a:SetSymbolMultColour(part, 1 - .56 * warm, 1 - .53 * warm, 1 - .30 * warm, 1)
    end
    a:SetSymbolLightOverride("lab_glow", math.max(.7, ambient))
end

function Chime.SetWorking(inst, active)
    local a = inst.AnimState
    local loop = active and "kei_working_loop" or "on"
    local f = a:GetCurrentAnimationFrame()
    if POPULATING then
        Play(a, loop, 0, true)
        return
    elseif a:IsCurrentAnimation(loop) then
        return
    elseif a:IsCurrentAnimation(active and "on" or "kei_working_loop") then
        -- Each transition shares its first four frames with the current sway
        -- or wingbeat, so a change of state can happen on any of the 56 poses.
        f = f % LOOP
        local route = routes[math.floor(f / SEGMENT)]
        Play(a, active and route.lift or route.land, f % SEGMENT)
    elseif a:IsCurrentAnimation(active and "working_pst" or "working_pre") then
        Play(a, active and "working_pre" or "working_pst", math.max(0, INTRO - 1 - f))
    else
        local route, kind = CurrentRoute(a)
        if (kind == "lift" or kind == "land") and f < SEGMENT then
            Play(a, loop, route.start + f, true)
            return
        elseif kind == "lift" or (kind == "fold" and f < INTRO) then
            -- Reverse an interrupted start without jumping to a new bell angle.
            Play(a, active and route.lift or route.fold, SEGMENT + INTRO - 1 - f)
        else
            -- Finish placement or let the bells settle. A second toggle
            -- replaces queued animations while keeping the current frame.
            if route or a:IsCurrentAnimation("place") then
                Play(a, route and route[kind] or "place", f)
                if active then a:PushAnimation("working_pre", false) end
            elseif active then
                Play(a, "working_pre")
            else
                Play(a, "on", 0, true)
                return
            end
        end
    end
    a:PushAnimation(loop, true)
end

function Chime.Swap(inst, bank, enabled)
    local a = inst.AnimState
    local active = inst._kei_powered:value()
    local loop = active and "kei_working_loop" or "on"
    local clip = a:IsCurrentAnimation("place") and "place"
        or active and a:IsCurrentAnimation("working_pre") and "working_pre"
        or not active and a:IsCurrentAnimation("working_pst") and "working_pst"
    local f = a:GetCurrentAnimationFrame()
    if clip ~= "place" then
        if clip or (active and a:IsCurrentAnimation(loop)) then
            local frames = clip and (enabled and INTRO or 24) or (enabled and LOOP or 120)
            local phase = f * FRAMES / a:GetCurrentAnimationLength()
            f = math.min(frames - 1, math.floor(phase * frames + .5))
        elseif active and not enabled then
            -- Map a skin-specific transition to the original station start.
            local _, kind = CurrentRoute(a)
            clip = "working_pre"
            f = kind == "lift" and math.min(23, math.floor(math.max(0, f - SEGMENT) * 24 / INTRO)) or 0
        else
            f = 0
        end
    end
    a:SetBank(bank)
    a:SetBuild(bank)
    Play(a, clip or loop, f, not clip)
    if clip then a:PushAnimation(loop, true) end
end

return Chime
