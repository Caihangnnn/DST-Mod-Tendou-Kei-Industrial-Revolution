-- Power, temperature and the ice timer remain live while the housing assembles.
-- Only the server queues animation clips. Clients receive the same animation
-- time even if they enter the area in the middle of a sweep.
local Thermal = {}

local function ShowContents(inst)
    local flags = inst._kei_ice_contents:value()
    if flags % 2 == 1 then
        inst.AnimState:ShowSymbol("frozen_blocks")
    else
        inst.AnimState:HideSymbol("frozen_blocks")
    end
    if flags >= 2 then
        inst.AnimState:ShowSymbol("frozen_fish")
    else
        inst.AnimState:HideSymbol("frozen_fish")
    end
end

-- The container replicates its inventory only to an opener. Publish just the
-- two occupied slots so a closed cooler looks the same to everyone.
local function UpdateContents(inst)
    local box = inst.components.container
    local flags = (box:GetItemInSlot(1) and 1 or 0) + (box:GetItemInSlot(2) and 2 or 0)
    inst._kei_ice_contents:set(flags)
    if not TheNet:IsDedicated() then ShowContents(inst) end
end

function Thermal.BindContainer(inst)
    inst:ListenForEvent("itemget", UpdateContents)
    inst:ListenForEvent("itemlose", UpdateContents)
    inst:DoTaskInTime(0, UpdateContents)
end

-- Five stopping angles, plus a common tail once the swivel reaches home.
local stops = { "working_pst", "working_pst1", "working_pst2", "working_pst3", "working_pst4" }

-- Both appearances have the same frame counts. Rebuild the queue after a
-- bank change, including the shared tail of the four angled stop tracks.
local fan_next = { deploy = "off", working_pre = "working_loop", coast = "off" }
for i, name in ipairs(stops) do
    fan_next[name] = i == 1 and "off" or "coast"
end

local function RefreshFan(inst)
    inst._kei_lab_red = nil
    inst.AnimState:SetSymbolMultColour("thermal_lit", 1, 1, 1, 1)
    ShowContents(inst)
end

function Thermal.SwapFan(inst, bank)
    local anim = inst.AnimState
    local clip = inst.kei_power_idle_animation
    if anim:IsCurrentAnimation("working_loop") then
        clip = "working_loop"
    elseif anim:IsCurrentAnimation("on") then
        clip = "on"
    end
    for name in pairs(fan_next) do
        if anim:IsCurrentAnimation(name) then clip = name break end
    end
    local time = anim:GetCurrentAnimationTime()
    anim:SetBankAndPlayAnimation(bank, clip, fan_next[clip] == nil)
    anim:SetBuild(bank)
    if time and time > 0 then anim:SetTime(time) end
    while fan_next[clip] do
        clip = fan_next[clip]
        anim:PushAnimation(clip, fan_next[clip] == nil)
    end
    if not TheNet:IsDedicated() then RefreshFan(inst) end
end

local function FanStop(anim)
    local frame = anim:GetCurrentAnimationFrame()
    local track = 1
    if anim:IsCurrentAnimation("working_loop") then
        track = math.floor(3.5 - 2 * math.cos(2 * math.pi * frame / 91))
    elseif anim:IsCurrentAnimation("working_pre") then
        if frame < 4 then return nil end
        if frame < 14 then return stops[1], 30 - frame end
        frame = (frame * frame / 29 - 29) * .5
    end
    -- Three turns in 91 frames, five identical blades. The first six frames
    -- of each track match one full blade pitch before slowing down.
    return stops[track], math.floor(frame * 90 / 91 + .5) % 6
end

-- When power bounces back during a stop, pick the nearest point of the
-- returning sweep, then align a blade to the coasting impeller.
local function ResumeFan(anim)
    local frame = anim:GetCurrentAnimationFrame()
    if frame >= 22 then return false end
    for i, name in ipairs(stops) do
        if anim:IsCurrentAnimation(name) then
            local t = math.max(0, frame - 6) / 21
            local travel = (i - 1) * (1 - t * t * (3 - 2 * t)) * .5
            local centre = -math.acos(1 - travel) * 91 / (2 * math.pi)
            local phase = frame - math.max(0, frame - 6) ^ 2 / 84
            local pitch = 91 / 15
            local match = phase + math.floor((centre - phase) / pitch + .5) * pitch
            anim:PlayAnimation("working_loop", true)
            anim:SetFrame(math.floor(match + .5) % 91)
            return true
        end
    end
    return false
end

-- Emberbloom has twelve 15-frame tails sampled around its 61-frame loop.
-- The first tail is also the standard heater's only power-down clip.
local cooling = { "working_pst", "cool1", "cool2", "cool3", "cool4", "cool5",
    "cool6", "cool7", "cool8", "cool9", "cool10", "cool11" }

local function IsEmberbloom(inst)
    local style = inst._kei_device_style
    return style ~= nil and inst[style.FLAG]:value()
end

local function IsCooling(anim)
    for _, name in ipairs(cooling) do
        if anim:IsCurrentAnimation(name) then return true end
    end
    return false
end

-- Both heater banks use the same timing. Restore the queued loop as well
-- as the playhead, including the remainder of an interrupted transition.
function Thermal.SwapHeater(inst, bank)
    local anim = inst.AnimState
    local time = anim:GetCurrentAnimationTime()
    local idle = inst.kei_power_idle_animation
    local clip, nextclip = idle, nil
    if anim:IsCurrentAnimation("deploy") then
        clip, nextclip = "deploy", idle
    elseif anim:IsCurrentAnimation("working_pre") then
        clip, nextclip = "working_pre", "working_loop"
    elseif anim:IsCurrentAnimation("working_loop") then
        clip = "working_loop"
    elseif IsCooling(anim) then
        clip, nextclip = "working_pst", idle
    elseif anim:IsCurrentAnimation("off") then
        clip = "off"
    end
    anim:SetBankAndPlayAnimation(bank, clip, nextclip == nil)
    anim:SetBuild(bank)
    if time and time > 0 then anim:SetTime(time) end
    if nextclip then anim:PushAnimation(nextclip, true) end
end

function Thermal.Play(inst, powered)
    -- Refresh the glass illumination on the next ambient light sample.
    if inst.kei_power_is_fan_ice then inst._kei_lab_red = nil end
    if not TheWorld.ismastersim or inst._thermal_assembling then return end
    local anim = inst.AnimState
    local target = powered and inst.kei_power_work_animation or inst.kei_power_idle_animation
    local clip = powered and inst.kei_power_work_pre_animation or inst.kei_power_work_post_animation
    local offset = 0
    if POPULATING then
        clip = nil
    elseif inst.kei_power_is_fan_ice then
        if powered and ResumeFan(anim) then return end
        if not powered then clip, offset = FanStop(anim) end
    elseif not powered and anim:IsCurrentAnimation("working_loop") and IsEmberbloom(inst) then
        local phase = math.floor(anim:GetCurrentAnimationFrame() * #cooling / 61 + .5)
        clip = cooling[phase % #cooling + 1]
    elseif powered and IsCooling(anim) then
        offset = math.max(0, 27 - math.floor(anim:GetCurrentAnimationFrame() * 27 / 14 + .5))
    elseif not powered and anim:IsCurrentAnimation("working_pre") then
        offset = math.max(0, 14 - math.floor(anim:GetCurrentAnimationFrame() * 14 / 27 + .5))
    end
    if clip then
        anim:PlayAnimation(clip)
        if offset > 0 then anim:SetFrame(offset) end
        if not powered and inst.kei_power_is_fan_ice and clip ~= stops[1] then
            anim:PushAnimation("coast", false)
        end
        anim:PushAnimation(target, true)
    else
        anim:PlayAnimation(target, true)
    end
end

local function OnBuilt(inst)
    inst._thermal_assembling = true
    inst.AnimState:PlayAnimation("deploy")
    inst.AnimState:PushAnimation(inst.kei_power_idle_animation, true)
    inst:DoTaskInTime(inst._thermal_frames * FRAMES, function(entity)
        entity._thermal_assembling = nil
        if entity._kei_powered:value() then Thermal.Play(entity, true) end
    end)
end

function Thermal.Attach(inst, frames)
    inst._thermal_frames = frames
    if inst.kei_power_is_fan_ice then
        inst._kei_ice_contents = net_tinybyte(inst.GUID, "kei.icecontents", "keiicecontentsdirty")
        if not TheNet:IsDedicated() then
            ShowContents(inst)
            if not TheWorld.ismastersim then
                inst:ListenForEvent("keiicecontentsdirty", ShowContents)
                inst:ListenForEvent(inst._kei_device_style.DIRTY, RefreshFan)
                inst:DoTaskInTime(0, ShowContents)
            end
        end
    end
    if TheWorld.ismastersim then inst:ListenForEvent("onbuilt", OnBuilt) end
end

-- Compensate for the warm daylight tint with the same ambient sample as
-- nearby stations. Only active effects and the powered cooler have a light floor.
local function Tint(anim, symbol, ambient, warmth)
    anim:SetSymbolLightOverride(symbol, ambient)
    anim:SetSymbolMultColour(symbol, 1 - .55 * warmth, 1 - .32 * warmth, 1, 1)
end

function Thermal.UpdateLighting(inst, ambient, warmth)
    local anim = inst.AnimState
    -- The daylight colour cube turns pale blue ice yellow. Keep the petals
    -- near white and give the single fish crystal a deeper tint than the pair.
    local style = inst._kei_device_style
    if inst.kei_power_is_fan_ice and style and inst[style.FLAG]:value() then
        local warm = math.min(.42, warmth)
        local cold = inst.kei_power_animation_powered and math.max(.34, ambient) or ambient
        local cyan = .45 - .24 * ambient
        anim:SetSymbolLightOverride("symbol0", ambient)
        anim:SetSymbolMultColour("symbol0", .77 - .30 * ambient, .98 - .76 * warm, 1, 1)
        anim:SetSymbolLightOverride("frozen_blocks", cold)
        anim:SetSymbolMultColour("frozen_blocks", cyan + .07, .98 - .55 * warm, 1, 1)
        anim:SetSymbolLightOverride("frozen_fish", cold)
        anim:SetSymbolMultColour("frozen_fish", cyan * .65, .88 - .60 * warm, 1, 1)
        anim:SetSymbolLightOverride("thermal_lit", math.max(.92, ambient))
        anim:SetSymbolMultColour("thermal_lit", cyan, .99 - .60 * warm, 1, 1)
        return
    end
    Tint(anim, "symbol0", ambient, warmth)
    if inst.kei_power_is_fan_ice then
        local cold = inst.kei_power_animation_powered and math.max(.34, ambient) or ambient
        Tint(anim, "frozen_blocks", cold, warmth)
        Tint(anim, "frozen_fish", cold, warmth)
    else
        -- Moonlight maps most of the amber facets to blue. Lift just the
        -- emissive layer in proportion to the blue cast (69 at full moon).
        -- Clearing the tint also covers a mid-cycle swap to the metal bank.
        local cast = (inst._kei_lab_blue or 0) - (inst._kei_lab_red or 0)
        local moon = IsEmberbloom(inst) and math.clamp(cast / 69, 0, 1) or 0
        anim:SetSymbolAddColour("thermal_lit", .04 * moon, .23 * moon, .34 * moon, 0)
    end
    anim:SetSymbolLightOverride("thermal_lit", math.max(0.92, ambient))
end

function Thermal.Placer(inst)
    inst.components.placer.snaptogrid = false
    inst.components.placer.snap_to_tile = true
end

return Thermal
