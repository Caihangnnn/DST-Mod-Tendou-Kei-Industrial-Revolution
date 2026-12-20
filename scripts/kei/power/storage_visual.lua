-- The grid owns stored joules and the smart battery latch. Each appearance
-- supplies the same meter and signal slots from its own build.
local Storage = {}

-- The five vein frames use one signal slot, so their colours always change together.
-- Only live signal edges blend. Loading a save or swapping a skin snaps to its state.
local function SetSignal(inst, high)
    if TheNet:IsDedicated() or inst._storage_high == high then return end
    local previous, anim = inst._storage_high, inst.AnimState
    inst._storage_high = high
    if inst._storage_fade then
        inst._storage_fade:Cancel()
        inst._storage_fade = nil
        anim:SetSymbolAddColour("signal_lens", 0, 0, 0, 0)
    end
    if high then
        anim:ClearOverrideSymbol("signal_lens")
    else
        anim:OverrideSymbol("signal_lens", inst._storage_build, "red_signal")
    end
    if inst._storage_build == inst.prefab then return end

    local r, g, b = high and .27 or 1, high and 1 or .61, high and 1 or .76
    if previous == nil or inst:IsAsleep() then
        anim:SetSymbolMultColour("signal_lens", r, g, b, 1)
        return
    end
    -- Fade the previous hue off the same moving vein mask over eight frames.
    local step = 0
    local function blend()
        local t = step / 8
        t = t * t * (3 - 2 * t)
        local old = 1 - t
        anim:SetSymbolMultColour("signal_lens", r * t, g * t, b * t, 1)
        anim:SetSymbolAddColour("signal_lens", old * (previous and .15 or 1),
            old * (previous and 1 or .15), old * (previous and .74 or .12), 0)
        if step == 8 then
            inst._storage_fade:Cancel()
            inst._storage_fade = nil
        end
        step = step + 1
    end
    blend()
    inst._storage_fade = inst:DoPeriodicTask(FRAMES, blend, FRAMES)
end

function Storage.Refresh(inst)
    if TheNet:IsDedicated() then return end
    local joules, capacity = inst._kei_battery_level:value(), inst.kei_power_battery_capacity
    local percent = joules <= 0 and 0 or joules >= capacity and 100
        or math.clamp(math.floor(100 * joules / capacity + 0.5), 1, 99)
    if inst._storage_percent == percent then return end
    inst._storage_percent = percent
    local anim = inst.AnimState
    if percent == 0 then
        anim:HideSymbol("meter_fill")
        anim:ClearOverrideSymbol("meter_fill")
    else
        anim:OverrideSymbol("meter_fill", inst._storage_build, string.format("charge_%03d", percent))
        anim:ShowSymbol("meter_fill")
    end
end

-- A skin can change while both values stay constant. Rebind both slots
-- without restarting the animation replicated by the server.
local function RefreshAppearance(inst)
    if TheNet:IsDedicated() then return end
    local style = inst._kei_device_style
    local enabled = style and inst[style.FLAG]:value()
    inst._storage_build = enabled and style.BUILD or inst.prefab
    local anim = inst.AnimState
    anim:SetSymbolMultColour("meter_fill", 1, 1, 1, 1)
    if not enabled and inst.kei_signal_type == "battery" then
        anim:SetSymbolMultColour("signal_lens", 1, 1, 1, 1)
    end
    inst._storage_percent, inst._storage_high = nil, nil
    Storage.Refresh(inst)
    if inst.kei_signal_type == "battery" then
        SetSignal(inst, inst._kei_signal_high:value())
    end
end

function Storage.UpdateLighting(inst, ambient, warmth)
    local anim, warm = inst.AnimState, math.min(.41, warmth)
    -- A faint reflection keeps the clear facets readable at night, below the gold fill.
    local crystal = inst.kei_signal_type == "battery" or inst._storage_build ~= inst.prefab
    anim:SetSymbolLightOverride("lab", crystal and math.max(.31, ambient) or ambient)
    anim:SetSymbolMultColour("lab", 1 - 1.34 * warm, 1 - .85 * warm, 1 - .05 * warm, 1)
    anim:SetSymbolLightOverride("foliage", ambient)
    anim:SetSymbolMultColour("foliage", 1 - 2.03 * warm, 1 - .65 * warm, 1, 1)
    anim:SetSymbolLightOverride("lab_glow", math.max(.7, ambient))
end

local function TransferClip(flow)
    return flow < 0 and "discharge_loop" or "working_loop"
end

-- The default and skin builds share all non-idle timings. Keep the
-- current frame, the queued loop and the original assembly callback.
function Storage.Swap(inst, bank, enabled)
    local anim, flow = inst.AnimState, inst._storage_flow or 0
    local idle = enabled and "rest" or "on"
    local clip, queued
    if anim:IsCurrentAnimation("deploy") then
        clip, queued = "deploy", idle
    elseif anim:IsCurrentAnimation("working_pst") then
        clip, queued = "working_pst", idle
    elseif flow ~= 0 then
        clip = TransferClip(flow)
        if anim:IsCurrentAnimation("working_pre") then
            clip, queued = "working_pre", clip
        end
    end
    local frame = clip and anim:GetCurrentAnimationFrame()
    inst._storage_idle = idle
    -- Only the skin has "rest". Change the bank and clip together so a
    -- dedicated server never looks for that pose in the original bank.
    anim:SetBankAndPlayAnimation(bank, clip or idle, queued == nil)
    anim:SetBuild(bank)
    if frame then anim:SetFrame(frame) end
    if queued then anim:PushAnimation(queued, true) end
    inst.MiniMapEntity:SetIcon(enabled and (bank .. ".tex") or (inst.prefab .. "_map.tex"))
    RefreshAppearance(inst)
end

-- The server plays the clips, including for a client joining midway.
function Storage.SetFlow(inst, powered)
    Storage.Refresh(inst)
    if not TheWorld.ismastersim or inst._storage_assembling then return end
    local flow = not powered and 0 or inst.kei_power_discharging and -1 or 1
    local previous = inst._storage_flow or 0
    if flow == previous then return end
    inst._storage_flow = flow
    inst.kei_power_animation_powered = powered
    local anim = inst.AnimState
    if flow == 0 then
        anim:PlayAnimation("working_pst")
        anim:PushAnimation(inst._storage_idle, true)
    else
        local clip = TransferClip(flow)
        if previous == 0 then
            anim:PlayAnimation("working_pre")
            anim:PushAnimation(clip, true)
        else
            anim:PlayAnimation(clip, true)
        end
    end
end

local function OnBuilt(inst)
    inst._storage_assembling = true
    inst._storage_flow = 0
    inst.AnimState:PlayAnimation("deploy")
    inst.AnimState:PushAnimation(inst._storage_idle, true)
    -- A cable can be connected before the top beam has landed.
    inst:DoTaskInTime(inst._storage_frames * FRAMES, function(entity)
        entity._storage_assembling = nil
        Storage.SetFlow(entity, entity._kei_powered:value())
    end)
end

function Storage.Attach(inst, frames, build)
    inst._storage_frames = frames
    inst._storage_build, inst._storage_idle = build, "on"
    inst.entity:AddMiniMapEntity()
    inst.MiniMapEntity:SetIcon(build .. "_map.tex")
    if inst.kei_signal_type == "battery" then
        inst.ApplySignalColour = SetSignal
    end
    if not TheNet:IsDedicated() then
        inst.AnimState:SetSymbolLightOverride("meter_fill", 0.93)
        if inst.kei_signal_type == "battery" then
            inst.AnimState:SetSymbolLightOverride("signal_lens", 0.93)
        end
        if not TheWorld.ismastersim and inst._kei_device_style then
            inst:ListenForEvent(inst._kei_device_style.DIRTY, RefreshAppearance)
        end
        inst:DoTaskInTime(0, RefreshAppearance)
    end
    if TheWorld.ismastersim then
        inst:ListenForEvent("onbuilt", OnBuilt)
    end
end

return Storage

