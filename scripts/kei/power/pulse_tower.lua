-- Electric field emitted by the powered pulse tower. All hits run on the server.
local Pulse = { WATTS = 600, PERIOD = 5, RADIUS = 6 * TILE_SCALE, STUN = 1 }
local BANK = "kei_pulse_tower"
local WAVE = "kei_pulse_wave_fx"
local DEPLOY, START, STOP, SWEEP, FADE = 48, 15, 19, 40, 5 -- native 30 fps
local STEP = 2
-- The ground clips are drawn with a radius of 32 world units at scale 1.
local GROUND_SCALE = Pulse.RADIUS / 32
local CYCLE = math.floor(Pulse.PERIOD / FRAMES + .5)
local NEED = { "_health", "_combat" }
local ALLY = {
    "player", "playerghost", "ghostlyfriend", "companion", "pet", "critter", "player_aligned",
    "domesticated", "saltlicker_salted", "shadowminion", "kei_rotor_surveyor", "kei_record_drone",
    -- Some companions can lose their leader tag while their item is being rebound.
    "glommer", "friendlyfruitfly",
}
local EXCLUDE = {
    "INLIMBO", "FX", "DECOR", "creaturecorpse", "electricdamageimmune", "NOCLICK",
    "notarget", "noattack", "wall", "structure",
}
for _, tag in ipairs(ALLY) do table.insert(EXCLUDE, tag) end

-- A spider following a wild queen is still wild. A pig following a player,
-- or a pet bound to a carried item, is friendly, including in PvP worlds.
function Pulse.IsFriendly(target)
    local who = target
    for _ = 1, 8 do
        if who.isplayer or who.bedazzled or who:HasOneOfTags(ALLY) then return true end
        local c = who.components
        if c.domesticatable and c.domesticatable:IsDomesticated() then return true end
        if c.rideable and c.rideable:GetRider() then return true end
        local leader = c.follower and c.follower:GetLeader()
        if not leader or not leader:IsValid() then return false end
        if leader == who or leader.components.inventoryitem then return true end
        who = leader
    end
    return true -- malformed follower cycle
end

-- Only used for creatures without a native shock animation. Stop the current
-- action through their stategraph so death or a normal state change can end it.
local still = State{
    name = "kei_pulse_still",
    tags = { "busy", "hit", "electrocute", "noelectrocute", "nosleep" },
    onenter = function(target)
        target.components.locomotor:Stop()
        if target.Physics then target.Physics:Stop() end
        target.AnimState:Pause()
        target.sg:SetTimeout(Pulse.STUN)
        local fx = SpawnPrefab("electrocute_fx")
        if fx then fx:SetFxTarget(target, Pulse.STUN) end
    end,
    ontimeout = function(target) target.sg:GoToState("idle") end,
    onexit = function(target) target.AnimState:Resume() end,
}

local function Touch(target)
    local sg, c = target.sg, target.components
    if not sg or not c.health or c.health:IsDead() or target:IsInLimbo()
        or Pulse.IsFriendly(target) or sg.mem.noelectrocute
        or sg:HasAnyStateTag("dead", "electrocute", "frozen", "trapped")
        or (sg:HasAnyStateTag("nointerrupt", "noelectrocute") and not sg:HasStateTag("canelectrocute")) then
        return
    end
    if sg:HasState("electrocute") then
        -- No attacker or attackdata. This pulse ignores recovery delay, but
        -- vanilla electrocute still records a cooldown for ordinary hits.
        target:PushEventImmediate("electrocute", {
            duration = Pulse.STUN, noresist = true, noburn = true, numforks = 0,
        })
    elseif c.locomotor and target.AnimState and sg:HasState("idle") and not sg:HasStateTag("sleeping") then
        if not sg:HasState(still.name) then sg.sg.states[still.name] = still end
        sg:GoToState(still.name)
    end
end

-- The leading edge traverses the configured radius in 40 frames. Keep the previous side
-- of each moving target, so a fast animal crossing inward cannot skip the edge.
-- Never hit twice or keep applying the effect inside the cleared disk.
local function Sweep(wave)
    local x, _, z = wave.Transform:GetWorldPosition()
    local f = wave._frame
    local inner, outer = Pulse.RADIUS * f / SWEEP, Pulse.RADIUS * (f + STEP) / SWEEP
    local innersq, outersq = inner * inner, outer * outer
    local touched, ahead = wave._touched, wave._ahead
    for _, target in ipairs(TheSim:FindEntities(x, 0, z, Pulse.RADIUS + .001, NEED, EXCLUDE)) do
        if not touched[target] and target:IsValid() then
            local tx, _, tz = target.Transform:GetWorldPosition()
            local dsq = (tx-x)*(tx-x) + (tz-z)*(tz-z)
            if dsq <= outersq then
                if dsq >= innersq or ahead[target] then
                    touched[target] = true
                    Touch(target)
                end
                ahead[target] = nil
            else
                ahead[target] = true
            end
        end
    end
    wave._frame = f + STEP
    if wave._frame >= SWEEP then
        wave._scan:Cancel()
        wave._scan, wave._touched, wave._ahead = nil, nil, nil
    end
end

local function Ground(anim, clip)
    anim:SetBank(BANK)
    anim:SetBuild(BANK)
    anim:SetOrientation(ANIM_ORIENTATION.OnGround)
    anim:SetScale(GROUND_SCALE, GROUND_SCALE)
    anim:SetLayer(LAYER_WORLD_BACKGROUND)
    anim:SetSortOrder(4)
    anim:SetLightOverride(1)
    anim:PlayAnimation(clip, clip == "range")
end

local function WaveFn()
    local inst = CreateEntity()
    inst.entity:AddTransform()
    inst.entity:AddAnimState()
    inst.entity:AddNetwork()
    inst:AddTag("FX")
    inst:AddTag("NOCLICK")
    Ground(inst.AnimState, "wave")
    inst.entity:SetPristine()
    if not TheWorld.ismastersim then return inst end
    inst.persists = false
    inst._frame, inst._touched, inst._ahead = 0, {}, {}
    inst._scan = inst:DoPeriodicTask(STEP * FRAMES, Sweep, STEP * FRAMES)
    inst:DoTaskInTime((SWEEP + FADE) * FRAMES, inst.Remove)
    return inst
end

function Pulse.WavePrefab()
    return Prefab(WAVE, WaveFn, { Asset("ANIM", "anim/" .. BANK .. ".zip") }, { "electrocute_fx" })
end

function Pulse.ShowRange(inst, radius)
    local reticle = CreateEntity()
    reticle.entity:AddTransform()
    reticle.entity:AddAnimState()
    reticle.entity:SetCanSleep(false)
    reticle:AddTag("CLASSIFIED")
    reticle:AddTag("placer")
    reticle:AddTag("NOCLICK")
    reticle.persists = false
    Ground(reticle.AnimState, "range")
    if radius then
        local scale = GROUND_SCALE * radius / Pulse.RADIUS
        reticle.AnimState:SetScale(scale, scale)
    end
    reticle.entity:SetParent(inst.entity)
    inst.components.placer:LinkEntity(reticle)
end

local function Charge(inst)
    local a = inst.AnimState
    local f = math.min(CYCLE - 1, math.floor(inst._pulse_charge / FRAMES + .5))
    if f < START then
        a:PlayAnimation("working_pre")
        if f > 0 then a:SetFrame(f) end
        a:PushAnimation("working_loop", false)
    else
        a:PlayAnimation("working_loop")
        a:SetFrame(f - START)
    end
end

local function ResumeDisplay(inst)
    inst._pulse_transition = nil
    if inst._kei_powered:value() then
        Charge(inst)
    else
        inst.AnimState:PlayAnimation("off", true)
    end
end

local function Deploy(inst)
    inst.AnimState:PlayAnimation("deploy")
    inst._pulse_transition = inst:DoTaskInTime(DEPLOY * FRAMES, ResumeDisplay)
end

function Pulse.SetPowered(inst, powered)
    if not TheWorld.ismastersim or inst.kei_power_animation_powered == powered then return end
    inst.kei_power_animation_powered = powered
    if inst._pulse_transition then return end
    if inst.AnimState:IsCurrentAnimation("discharge") then
        -- Spending the last joule can switch the grid off in this same update.
        -- Let the paid-for arc reach the ground before settling back to idle.
        local left = math.max(1, START - inst.AnimState:GetCurrentAnimationFrame())
        inst._pulse_transition = inst:DoTaskInTime(left * FRAMES, ResumeDisplay)
    elseif powered then
        Charge(inst)
    elseif not POPULATING then
        -- Start at the current coil, even when disconnected midway through a cycle.
        local frame = math.floor((STOP - 1) * (1 - inst._pulse_charge / Pulse.PERIOD) + .5)
        inst.AnimState:PlayAnimation("working_pst")
        inst.AnimState:SetFrame(frame)
        inst.AnimState:PushAnimation("off", true)
    else
        inst.AnimState:PlayAnimation("off", true)
    end
end

-- Only time paid for by the grid lights the coils from bottom to top. No
-- firing on the many zero-time recomputations caused by changing a wire.
local function PowerTick(inst, dt)
    local t = inst._pulse_charge + dt
    if t + 1e-7 < Pulse.PERIOD then
        inst._pulse_charge = t
        return
    end
    inst._pulse_charge = math.max(0, t - Pulse.PERIOD * math.floor((t + 1e-7) / Pulse.PERIOD))
    inst.AnimState:PlayAnimation("discharge")
    inst.AnimState:PushAnimation("working_loop", false)
    local fx = SpawnPrefab(WAVE)
    if fx then fx.Transform:SetPosition(inst.Transform:GetWorldPosition()) end
    inst.SoundEmitter:PlaySound("dontstarve/common/together/electricity/electrocute_sml", nil, .34)
end

function Pulse.Attach(inst)
    inst.entity:AddMiniMapEntity()
    inst.MiniMapEntity:SetIcon(BANK .. ".tex")
    inst.AnimState:SetSymbolLightOverride("plasma", 1)
    if TheWorld.ismastersim then
        inst._pulse_charge = 0
        inst.OnPowerTick = PowerTick
        inst:ListenForEvent("onbuilt", Deploy)
    end
end

function Pulse.Describe(inst)
    local state = inst._kei_powered:value() and "蓄能中" or "暂停蓄能"
    return string.format("%s，距放电还需通电 %.1f 秒。\n半径 %d 块地皮，麻痹野生生物 1 秒，不造成伤害。",
        state, Pulse.PERIOD - inst._pulse_charge, Pulse.RADIUS / TILE_SCALE)
end

return Pulse

