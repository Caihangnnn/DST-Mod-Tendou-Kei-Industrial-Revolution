-- Both tidal designs use a local immersed section below the ocean surface.
local Power = require("kei/power/system")
local Tide = { MAX_WATTS = 600, RADIUS = 1.35 }
local BANK = "kei_turbine_reef"
local DEPLOY_FRAMES = 42

-- The land test adds one unit to this radius. The boat clearance must include
-- both floats, even on an ocean tile directly beside the coast.
local CLEARANCE = { radius = 0.85, boat = Tide.RADIUS - 0.85 }
local BASE = { day = 100, dusk = 300, night = 500 }
local MOON = { new = 0, quarter = 1, half = 2, threequarter = 3, full = 4 }

function Tide.FindSite(pt)
    local center = Power.GetDeviceTileCenter(pt)
    if center == nil or TheWorld:HasTag("cave") then return end
    local map = TheWorld.Map
    if map:IsOceanAtPoint(center.x, 0, center.z)
        and not Power.IsDeviceTileOccupied(center)
        and map:CanDeployAtPointInWater(center, nil, nil, CLEARANCE) then
        return center
    end
end

-- MakePlacer's "snap" flag is a one-unit grid. Use the same tile centre
-- as the server. A controller must be able to aim past the shore or boat.
local function AimFromShore(ghost)
    if TheInput:ControllerAttached() then
        local x, _, z = ThePlayer.entity:LocalToWorldSpace(TILE_SCALE, 0, 0)
        ghost.Transform:SetPosition(TheWorld.Map:GetTileCenterPoint(x, 0, z))
    end
end

function Tide.AttachPlacer(ghost)
    local placer = ghost.components.placer
    placer.snaptogrid = false
    placer.snap_to_tile = true
    placer.onupdatetransform = AimFromShore
end

local function Watts()
    local state = TheWorld.state
    return (BASE[state.phase] or BASE.day) + 25 * (MOON[state.moonphase] or 0)
end

function Tide.Availability(inst)
    local x, _, z = inst.Transform:GetWorldPosition()
    if TheWorld:HasTag("cave") or not TheWorld.Map:IsOceanAtPoint(x, 0, z, true) then return 0 end
    return Watts() / Tide.MAX_WATTS
end

function Tide.Describe(inst)
    local potential = math.floor(Tide.Availability(inst) * Tide.MAX_WATTS + 0.5)
    return string.format("本机输出 %d W / 当前可发 %d W",
        inst._kei_powered:value() and potential or 0, potential)
end

local function CreateHulls(inst)
    local fx = CreateEntity()
    fx.entity:AddTransform()
    fx.entity:AddAnimState()
    fx:AddTag("FX")
    fx:AddTag("NOCLICK")
    fx:AddTag("NOBLOCK")
    fx.persists = false
    fx.entity:SetParent(inst.entity)
    local anim = fx.AnimState
    anim:SetLayer(LAYER_WIP_BELOW_OCEAN)
    anim:SetSortOrder(ANIM_SORT_ORDER_BELOW_GROUND.UNDERWATER)
    anim:SetOceanBlendParams(TUNING.OCEAN_SHADER.EFFECT_TINT_AMOUNT)
    anim:SetInheritsSortKey(false)
    anim:SetMultColour(0.79, 0.95, 1, 0.43)
    anim:SetLightOverride(0.12)
    return fx
end

-- Liquid depth and the original wheel's strip use the same fifteen
-- readings. A skin change also invalidates the meter, even at steady power.
local function CurrentBank(inst)
    local style = inst._kei_device_style
    return style and inst[style.FLAG]:value() and style.BUILD or BANK
end

-- This FX is local, so it must follow the skin flag even on a remote peer.
-- Preserve immersion time if the Clean Sweeper is used during the splash.
local function MoveHulls(inst, bank, lowering)
    local fx = inst._tide_hulls
    if fx == nil then return end
    local anim = fx.AnimState
    local time = lowering and inst._tide_deploying and anim:GetCurrentAnimationTime() or 0
    anim:SetBank(bank)
    anim:SetBuild(bank)
    anim:PlayAnimation(lowering and "sink" or "under", false)
    if time > 0 then anim:SetTime(time) end
end

-- Warm daylight and the ocean colour cube otherwise turn blue glass yellow.
-- Only an awake lotus needs colour correction. These are symbol tints, not
-- a world light or an extra source of light for the player.
local function Pigment(anim, id, light, red, green, blue)
    anim:SetSymbolLightOverride(id, light)
    anim:SetSymbolMultColour(id, red, green, blue, 1)
end

local function UpdateColours(inst)
    local red, _, blue = TheSim:GetAmbientColour()
    if inst._tide_red == red and inst._tide_blue == blue then return end
    inst._tide_red, inst._tide_blue = red, blue
    local a, light = inst.AnimState, red / 255
    local warm = math.clamp((red - blue) / 255, 0, .42)
    Pigment(a, "kelp", math.max(.11, light), .94 - 2.02 * warm, 1 - .78 * warm, 1)
    Pigment(a, "sprout", math.max(.23, light), .94 - 2.02 * warm, 1 - .61 * warm, 1)
    Pigment(a, "petals", math.max(.16, light), 1 - .18 * warm, 1 - 1.10 * warm, 1)
    Pigment(a, "vessel", math.max(.23, light), .95 - 2.05 * warm, 1 - .90 * warm, 1)
    Pigment(a, "wake", math.max(.04, .83 * light), .93 - 1.30 * warm, 1 - .67 * warm, 1)
    Pigment(a, "lacing", math.max(.16, .96 * light), .89 - 1.27 * warm, 1 - .62 * warm, 1)
    Pigment(a, "pulse", .95, .77 - 1.07 * warm, 1 - .56 * warm, 1)
    Pigment(a, "reflection", .84, 1 - .50 * warm, 1 - .42 * warm, 1)
    Pigment(a, "tide_light", .94, .47 - .51 * warm, .974 - .16 * warm, 1)
end

function Tide.AttachLotusPlacer(ghost)
    Tide.AttachPlacer(ghost)
    UpdateColours(ghost)
end

local function StopColours(inst)
    if inst._tide_colour_task then
        inst._tide_colour_task:Cancel()
        inst._tide_colour_task = nil
    end
    inst._tide_red, inst._tide_blue = nil, nil
end

local function StartColours(inst)
    if inst._tide_bank ~= BANK and not inst._tide_colour_task then
        UpdateColours(inst)
        -- On peers the replicated build can replace symbol colours later
        -- in this tick. Reapply once next tick even in steady daylight.
        if not TheWorld.ismastersim then inst._tide_red = nil end
        inst._tide_colour_task = inst:DoPeriodicTask(.25, UpdateColours, 0)
    end
end

function Tide.Refresh(inst)
    local anim, bank = inst.AnimState, CurrentBank(inst)
    local watts = inst._kei_powered:value() and Watts() or 0
    local lowering = inst._tide_lowering:value()
    local swap = inst._tide_bank ~= bank
    if not swap and inst._tide_deploying == lowering and inst._tide_watts == watts then return end

    if swap or inst._tide_deploying ~= lowering then MoveHulls(inst, bank, lowering) end
    if watts == 0 then
        anim:Hide("meter")
        anim:ClearOverrideSymbol("tide_light")
    else
        anim:OverrideSymbol("tide_light", bank, "watts_" .. math.floor(watts / 25))
        anim:Show("meter")
    end
    -- Keep the 42-frame landing in step with its submerged half. Phase and
    -- moon changes should retime a running cycle without restarting it.
    anim:SetDeltaTimeMultiplier(not lowering and watts > 0 and 0.55 + 0.8 * watts / Tide.MAX_WATTS or 1)
    inst._tide_bank, inst._tide_watts, inst._tide_deploying = bank, watts, lowering
    if swap and not TheNet:IsDedicated() then
        if bank == BANK then
            StopColours(inst)
            Pigment(anim, "tide_light", .9, 1, 1, 1)
            anim:SetSymbolLightOverride("symbol0", .08)
        elseif not inst:IsAsleep() then
            StartColours(inst)
        end
    end
end

local NEXT = { deploy = "idle", exhale_pre = "exhale_loop", exhale_pst = "idle" }
local function Play(inst, name, time, bank)
    local anim = inst.AnimState
    local loop = NEXT[name] == nil
    if bank then
        anim:SetBankAndPlayAnimation(bank, name, loop)
        anim:SetBuild(bank)
    else
        anim:PlayAnimation(name, loop)
    end
    if time and time > 0 then anim:SetTime(time) end
    if not loop then anim:PushAnimation(NEXT[name], true) end
end

function Tide.Swap(inst, bank)
    local anim = inst.AnimState
    local name = anim:IsCurrentAnimation("exhale_loop") and "exhale_loop" or "idle"
    for clip in pairs(NEXT) do
        if anim:IsCurrentAnimation(clip) then name = clip break end
    end
    Play(inst, name, anim:GetCurrentAnimationTime(), bank)
    inst.MiniMapEntity:SetIcon(bank .. ".tex")
    -- The smaller flower would otherwise disappear behind an adjacent wheel.
    inst.MiniMapEntity:SetPriority(bank == BANK and 0 or 1)
    Tide.Refresh(inst)
end

-- The lotus breathes twice in the 145-frame working loop. Both 27-frame
-- ramps follow the same cosine from opposite ends. Match their opening
-- when power is interrupted so the pearl does not jump to full size.
local function MatchingTime(anim, powered)
    local frame = anim:GetCurrentAnimationTime() / FRAMES
    if not powered and anim:IsCurrentAnimation("exhale_loop") then
        local cycle = (2 * frame / 145) % 1
        return 52 * math.min(cycle, 1 - cycle) * FRAMES
    elseif anim:IsCurrentAnimation(powered and "exhale_pst" or "exhale_pre") then
        return math.max(0, 26 - frame) * FRAMES
    end
end

function Tide.Transition(inst, powered)
    Tide.Refresh(inst)
    if not TheWorld.ismastersim or inst._tide_deploying then return end
    if POPULATING then
        Play(inst, powered and "exhale_loop" or "idle")
    else
        local time = inst._tide_bank ~= BANK and MatchingTime(inst.AnimState, powered) or nil
        Play(inst, powered and "exhale_pre" or "exhale_pst", time)
    end
end

local function OnBuilt(inst)
    inst._tide_lowering:set(true)
    Play(inst, "deploy")
    Tide.Refresh(inst)
    inst:DoTaskInTime(DEPLOY_FRAMES * FRAMES, function(entity)
        entity._tide_lowering:set(false)
        if entity._kei_powered:value() then
            Tide.Transition(entity, true)
        else
            Tide.Refresh(entity)
        end
    end)
end

function Tide.Attach(inst)
    inst.entity:AddMiniMapEntity()
    inst.MiniMapEntity:SetIcon(BANK .. ".tex")
    inst._tide_lowering = net_bool(inst.GUID, BANK .. "._lowering", "keitideloweringdirty")
    if not TheNet:IsDedicated() then
        inst._tide_hulls = CreateHulls(inst)
        inst.OnEntityWake, inst.OnEntitySleep = StartColours, StopColours
    end
    inst:WatchWorldState("phase", Tide.Refresh)
    inst:WatchWorldState("moonphase", Tide.Refresh)
    Tide.Refresh(inst)
    if TheWorld.ismastersim then
        inst.GetGenerationAvailability = Tide.Availability
        inst:ListenForEvent("onbuilt", OnBuilt)
    else
        inst:ListenForEvent("keitideloweringdirty", Tide.Refresh)
        inst:ListenForEvent(inst._kei_device_style.DIRTY, Tide.Refresh)
        inst:DoTaskInTime(0, Tide.Refresh)
    end
end

return Tide
