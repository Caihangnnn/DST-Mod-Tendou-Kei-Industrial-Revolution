local Dewbell = {}

-- All seven clips match the original frame for frame. A powered building
-- can be idle, or be frozen halfway through a scan when the grid goes down.
-- Keep the analyzer's timer and animation queue separate.
function Dewbell.Swap(inst, bank)
    local anim = inst.AnimState
    local clip = anim:IsCurrentAnimation("working_pre") and "working_pre"
        or anim:IsCurrentAnimation("working_loop") and "working_loop"
        or anim:IsCurrentAnimation("working_pst") and "working_pst"
        or anim:IsCurrentAnimation("place") and "place"
        or anim:IsCurrentAnimation("off") and "off"
        or anim:IsCurrentAnimation("ui") and "ui"
        or "on"
    local next_clip = clip == "working_pre" and "working_loop"
        or (clip == "place" or clip == "working_pst") and "on"
    local frame = anim:GetCurrentAnimationFrame()
    anim:SetBank(bank)
    anim:SetBuild(bank)
    anim:PlayAnimation(clip, not next_clip)
    anim:SetFrame(frame)
    if next_clip then anim:PushAnimation(next_clip, true) end
    local analyzer = inst.components.kei_seedanalyzer
    if analyzer and analyzer.paused then anim:Pause() end
end

return Dewbell
