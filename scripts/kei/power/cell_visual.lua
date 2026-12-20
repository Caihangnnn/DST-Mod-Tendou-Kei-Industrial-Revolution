-- Display of the two cell stations. The existing action flags describe a
-- FULL input stack. A single inserted cell must already be visible here.
local Cell = {}
local TICKS = 12
Cell.CHARGE_LEVELS = 15

local function Show(anim, symbol, visible)
    if visible then
        anim:ShowSymbol(symbol)
    else
        anim:HideSymbol(symbol)
    end
end

local function Refresh(inst)
    local value = inst._kei_cell_display:value()
    local pickup = value % 4 >= 2
    local anim = inst.AnimState
    Show(anim, "cell_feed", value % 2 == 1)
    Show(anim, "cell_pickup", pickup)
    Show(anim, "output_lamp", pickup)
    if inst.kei_power_cell_seconds then
        local tick = math.floor(value / 4)
        -- Re-sample dial illumination even if ambient light has not changed.
        inst._kei_lab_red = nil
        Show(anim, "in_store", tick > 0)
        Show(anim, "reserve_lit", tick > 0)
        for i = 0, TICKS do
            local layer = "remaining_" .. i
            if i == tick then anim:Show(layer) else anim:Hide(layer) end
        end
    end
end

function Cell.ShowCharge(inst, level)
    inst._kei_meter_level = level
    for i = 1, Cell.CHARGE_LEVELS do
        local layer = "meter_" .. i
        if i <= level then inst.AnimState:Show(layer) else inst.AnimState:Hide(layer) end
    end
end

-- Reapply visibility locally when swapping banks, including on replicas.
-- Never write the rounded net progress back into the charging timer.
function Cell.RefreshAppearance(inst)
    if TheNet:IsDedicated() or not inst._kei_cell_display then return end
    inst._kei_lab_red = nil
    Refresh(inst)
    if inst.kei_power_is_charger then Cell.ShowCharge(inst, inst._kei_meter_level or 0) end
    local red, _, blue = TheSim:GetAmbientColour()
    Cell.UpdateLighting(inst, red / 255, math.max(0, red - blue) / 255)
end

-- The inventory replica is only available to a player with the box open.
-- Low two bits are slot occupancy. The remaining bits carry the fuel dial.
function Cell.UpdateContents(inst)
    local box = inst.components.container
    local value = (box:GetItemInSlot(1) and 1 or 0) + (box:GetItemInSlot(2) and 2 or 0)
    if inst.kei_power_cell_seconds then
        local fuel = inst.components.fueled
        local tick = math.ceil(TICKS * fuel.currentfuel / fuel.maxfuel - 1e-8)
        value = value + 4 * math.clamp(tick, 0, TICKS)
    end
    if inst._kei_cell_display:value() ~= value then
        inst._kei_cell_display:set(value)
        if not TheNet:IsDedicated() then Refresh(inst) end
    end
end

local function LotusEnabled(inst)
    local style = inst._kei_device_style
    return style and inst[style.FLAG]:value()
end

-- Choose a native transition once. Start at the current sway angle, or
-- finish the two airborne drops at the closest three-frame interval.
local function Transition(inst, clip)
    local anim = inst.AnimState
    local phase
    if LotusEnabled(inst) then
        if clip == "working_pre" and (anim:IsCurrentAnimation("off") or anim:IsCurrentAnimation("on")) then
            local length = math.max(FRAMES, anim:GetCurrentAnimationLength())
            phase = math.floor(16 * anim:GetCurrentAnimationFrame() * FRAMES / length + .5) % 16
        elseif (clip == "brake" or clip == "working_pst") and inst.kei_power_is_charger
            and anim:IsCurrentAnimation("working_loop") then
            phase = math.floor((anim:GetCurrentAnimationFrame() + 1) / 3) % 14
        end
    end
    inst._kei_lotus_clip = phase and phase > 0 and (clip .. "_" .. phase) or nil
    return inst._kei_lotus_clip or clip
end

local function Current(inst, clip)
    local variant = inst._kei_lotus_clip
    return inst.AnimState:IsCurrentAnimation(clip) or (variant and string.sub(variant, 1, #clip + 1) == clip .. "_"
        and inst.AnimState:IsCurrentAnimation(variant))
end

-- The server already owns the deployment/completion timers. Recreate only
-- the current clip and its queued successor. A bank swap cannot restart work.
function Cell.Swap(inst, bank)
    local anim = inst.AnimState
    local clip, nextclip, loop = "off", nil, true
    if anim:IsCurrentAnimation("deploy") then
        clip, nextclip, loop = "deploy", "off", false
    elseif Current(inst, "working_pre") then
        clip, nextclip, loop = "working_pre", "working_loop", false
    elseif anim:IsCurrentAnimation("working_loop") then
        clip = "working_loop"
    elseif Current(inst, "working_pst") then
        clip, loop = "working_pst", false
        if not inst.kei_power_is_charger then nextclip = "off" end
    elseif inst.kei_power_is_charger and Current(inst, "brake") then
        clip, nextclip, loop = "brake", "off", false
    elseif anim:IsCurrentAnimation("on") then
        clip = "on"
    end
    local frame = anim:GetCurrentAnimationFrame()
    local length = anim:GetCurrentAnimationLength()
    -- SetBank immediately resolves the playing name in the new bank.
    -- Leave any phase-specific transition on its shared clip first.
    if inst._kei_lotus_clip and anim:IsCurrentAnimation(inst._kei_lotus_clip) then
        anim:PlayAnimation(clip, false)
    end
    inst._kei_lotus_clip = nil
    anim:SetBank(bank)
    anim:SetBuild(bank)
    anim:PlayAnimation(clip, loop)
    if length > 0 and frame > 0 then
        local duration = anim:GetCurrentAnimationLength()
        local mapped = math.floor(frame * duration / length + .5)
        anim:SetFrame(math.clamp(mapped, 0, math.max(0, math.floor(duration / FRAMES + .5) - 1)))
    end
    if nextclip then anim:PushAnimation(nextclip, true) end
    Cell.RefreshAppearance(inst)
end

-- Only the authority queues clips. Replaying a loop on a joining client
-- would cut the assembly or the release of a finished cell short.
function Cell.Play(inst, state)
    if not TheWorld.ismastersim or inst._cell_assembling then return end
    local anim = inst.AnimState
    local stopping = inst.kei_power_is_charger and "brake" or "working_pst"
    local target = state == "stop" and "off" or state
    local clip
    if not POPULATING then
        if state == "working_loop" then
            if Current(inst, "working_pre") or anim:IsCurrentAnimation(state) then return end
            clip = "working_pre"
        elseif state == "stop" and (Current(inst, "working_pre") or anim:IsCurrentAnimation("working_loop")) then
            clip = stopping
        end
    end
    if clip then
        -- A brief loss of power can reverse the motion of a half-closed jaw.
        local frame = 0
        local starting = clip == "working_pre"
        if Current(inst, starting and stopping or "working_pre") then
            local last = inst.kei_power_is_charger and (starting and 25 or 13) or 15
            local n = anim:GetCurrentAnimationLength() / FRAMES - 1
            frame = math.max(0, last - math.floor(last * anim:GetCurrentAnimationFrame() / n + .5))
        end
        anim:PlayAnimation(Transition(inst, clip))
        if frame > 0 then anim:SetFrame(frame) end
        anim:PushAnimation(target, true)
    else
        -- Taking a completed battery changes the sockets, not the sway phase.
        local keep = LotusEnabled(inst) and (target == "off" or target == "on")
            and (anim:IsCurrentAnimation("off") or anim:IsCurrentAnimation("on"))
        local frame = keep and anim:GetCurrentAnimationFrame() or 0
        anim:PlayAnimation(Transition(inst, target), target ~= "working_pst")
        if frame > 0 then anim:SetFrame(frame) end
    end
end

local function OnBuilt(inst)
    inst._cell_assembling = true
    inst.AnimState:PlayAnimation("deploy")
    inst.AnimState:PushAnimation("off", true)
    inst:DoTaskInTime(inst.AnimState:GetCurrentAnimationLength(), function(entity)
        entity._cell_assembling = nil
        -- Items and circuit state may have changed while parts were moving.
        local state = entity.kei_electrobank_animation or (entity.kei_power_animation_powered and "working_loop" or "off")
        Cell.Play(entity, state)
    end)
end

function Cell.Attach(inst)
    inst._kei_cell_display = net_byte(inst.GUID, "kei.cell_display", "keicelldisplaydirty")
    if TheWorld.ismastersim then
        inst:ListenForEvent("onbuilt", OnBuilt)
    else
        inst:ListenForEvent("keicelldisplaydirty", Refresh)
        inst:DoTaskInTime(0, Refresh)
    end
    if not TheNet:IsDedicated() then Refresh(inst) end
end

local function Tint(anim, symbol, ambient, warmth)
    anim:SetSymbolLightOverride(symbol, ambient)
    anim:SetSymbolMultColour(symbol, 1 - .55 * warmth, 1 - .32 * warmth, 1, 1)
end

function Cell.UpdateLighting(inst, ambient, warmth)
    local anim = inst.AnimState
    Tint(anim, "symbol0", ambient, warmth)
    Tint(anim, "cell_pickup", ambient, warmth)
    anim:SetSymbolLightOverride("cell_lit", math.max(.86, ambient))
    anim:SetSymbolLightOverride("output_lamp", math.max(.78, ambient))
    if inst.kei_power_is_charger then
        Tint(anim, "cell_feed", ambient, warmth)
    else
        Tint(anim, "in_store", ambient, warmth)
        local stored = inst._kei_cell_display:value() >= 4
        Tint(anim, "dial_face", stored and math.max(.38, ambient) or ambient, warmth)
        Tint(anim, "dial_marker", stored and math.max(.78, ambient) or ambient, warmth)
        anim:SetSymbolLightOverride("reserve_lit", math.max(.82, ambient))
        anim:SetSymbolLightOverride("cell_feed", math.max(.78, ambient))
    end
    if LotusEnabled(inst) then
        -- Counter the warm daylight grade separately on water, foliage and petals.
        local sun = math.min(1, warmth / .38)
        local gold = inst.kei_power_is_charger
        anim:SetSymbolMultColour("symbol0", 1 - (gold and .26 or .55) * sun, 1 - (gold and .13 or .25) * sun, 1, 1)
        anim:SetSymbolLightOverride("lotus_flower", ambient)
        anim:SetSymbolMultColour("lotus_flower", 1 - (gold and .16 or .55) * sun, 1 - .27 * sun, 1, 1)
        anim:SetSymbolLightOverride("lotus_water", math.max(.86, ambient))
        anim:SetSymbolMultColour("lotus_water", .78 - .45 * sun, .97 - .25 * sun, 1, 1)
        if not gold then
            anim:SetSymbolMultColour("dial_marker", .64 - .28 * sun, 1 - .06 * sun, 1, 1)
        end
    end
end

return Cell
