-- The reactor remains authoritative for its contents, output and rotation.
-- Only the lotus has a reversible trip between the cup and the resting point.
local Lotus = {}
local CLIPS = { "working_loop", "on", "off", "place", "insert", "withdraw",
    "working_pre", "working_pst", "park_a", "park_b", "eject_a", "eject_b" }
local STILL = { off = true, on = true, working_loop = true }
local TURN = { park_a = true, park_b = true, eject_a = true, eject_b = true }
local INSERT_LAST, LIFT_FRAMES, LOWER_LAST = 11, 30, 14

local function Queue(anim, clip, target, enabled)
    if STILL[clip] then return end
    if clip == "place" and target ~= "off" then anim:PushAnimation("insert", false) end
    if (clip == "insert" or clip == "place") and target == "working_loop" then
        anim:PushAnimation("working_pre", false)
    end
    if TURN[clip] and (enabled or target == "on") then
        anim:PushAnimation("working_pst", false)
    end
    if enabled and target == "off" and (TURN[clip] or clip == "working_pst") then
        anim:PushAnimation("withdraw", false)
    end
    anim:PushAnimation(target, true)
end

function Lotus.FinishTurn(anim, clip, target)
    Queue(anim, clip, target, true)
end

-- Preserve placement, or reverse an interrupted insertion at the same height.
-- A power pulse during the lift uses the original reactor's angle controller.
function Lotus.MoveCore(anim, target)
    local empty = target == "off"
    local clip, frame
    if anim:IsCurrentAnimation("place") then
        clip, frame = "place", anim:GetCurrentAnimationFrame()
    elseif anim:IsCurrentAnimation("insert") or anim:IsCurrentAnimation("withdraw") then
        clip = empty and "withdraw" or "insert"
        frame = anim:GetCurrentAnimationFrame()
        if not anim:IsCurrentAnimation(clip) then frame = INSERT_LAST - frame end
    elseif anim:IsCurrentAnimation("off") and not empty then
        clip = "insert"
    elseif empty and anim:IsCurrentAnimation("on") then
        clip = "withdraw"
    elseif empty and anim:IsCurrentAnimation("working_pre") then
        clip = "working_pst"
        frame = math.floor((1 - anim:GetCurrentAnimationFrame() / LIFT_FRAMES) * LOWER_LAST + .5)
    elseif target ~= "working_loop" and anim:IsCurrentAnimation("working_pst") then
        -- The shard may be replaced before the return stroke finishes.
        clip, frame = "working_pst", anim:GetCurrentAnimationFrame()
    else
        return false
    end
    anim:PlayAnimation(clip, false)
    if frame and frame > 0 then anim:SetFrame(frame) end
    Queue(anim, clip, target, true)
    return true
end

function Lotus.Swap(inst, bank, enabled)
    local anim = inst.AnimState
    local target = inst._kei_reactor_target or "off"
    local clip = target
    for _, name in ipairs(CLIPS) do
        if anim:IsCurrentAnimation(name) then
            clip = name
            break
        end
    end
    local time = anim:GetCurrentAnimationTime()
    if not enabled and clip == "withdraw" then clip, time = "off", 0 end
    anim:SetBankAndPlayAnimation(bank, clip, STILL[clip] == true)
    anim:SetBuild(bank)
    if time and time > 0 then anim:SetTime(time) end
    Queue(anim, clip, target, enabled)
end

function Lotus.UpdateLighting(inst, ambient, warmth)
    local anim = inst.AnimState
    -- Ease the silver and mint back to neutral between dusk and moonlight.
    -- The four petals and the orbital band use the same lit material.
    local daylight = math.min(1, math.max(0, (ambient - .33) * 4))
    local gold = math.min(1, warmth * 2.7)
    anim:SetSymbolLightOverride("lab", ambient)
    anim:SetSymbolMultColour("lab", 1 - .49 * daylight - .1 * gold, 1 - .08 * daylight - .32 * gold, 1, 1)
    anim:SetSymbolLightOverride("lab_glow", math.max(.79, ambient))
    anim:SetSymbolMultColour("lab_glow", 1 - .67 * daylight, 1 - .20 * gold, 1, 1)
end

return Lotus
