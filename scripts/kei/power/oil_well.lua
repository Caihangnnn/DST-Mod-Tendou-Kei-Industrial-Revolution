local OutputSlot = require("kei/power/output_slot")
local Power = require("kei/power/system")
local SECONDS_PER_OIL = 120
local METER_STEPS = 30
local SNAP_DISTANCE = 1.8
local FISSURE_TAGS = { "kei_oil_fissure" }
local OilWell = {}

-- Closed fissures can blend completely into the cave floor. Use the
-- vanilla, local-only placement helper and remove it with the preview.
local function ShowSiteMarker(site, enabled)
    if enabled then
        local mark = CreateEntity()
        mark.entity:AddTransform()
        mark.entity:AddAnimState()
        mark.entity:SetParent(site.entity)
        mark:AddTag("FX")
        mark:AddTag("NOCLICK")
        mark.persists = false
        mark.AnimState:SetBank("kei_geyser_oil_cap")
        mark.AnimState:SetBuild("kei_geyser_oil_cap")
        mark.AnimState:PlayAnimation("site_hint", true)
        mark.AnimState:SetOrientation(ANIM_ORIENTATION.OnGround)
        mark.AnimState:SetLightOverride(1)
        mark.AnimState:SetAddColour(.24, .12, 0, 0)
        mark.AnimState:SetFinalOffset(2)
        site._kei_oil_marker = mark
    elseif site._kei_oil_marker then
        site._kei_oil_marker:Remove()
        site._kei_oil_marker = nil
    end
end

local function UpdateSiteMarker(site, _, placer)
    local mark = site._kei_oil_marker
    if not mark then return end
    if placer:IsNear(site, .05) then mark:Hide() else mark:Show() end
end

local function IsUncapped(site)
    return site:HasTag("kei_oil_fissure") and not site:HasTag("kei_oil_capped")
end

-- Dreadstone is a mining state on the fissure itself. Leave the shadow
-- thrall manager, its shared cooldown and the nightmare cycle untouched.
function OilWell.PrepareFissure(site)
    if not TheWorld or not TheWorld:HasTag("cave") then return end
    if not TheNet:IsDedicated() and not site.components.deployhelper then
        local helper = site:AddComponent("deployhelper")
        helper:AddKeyFilter("kei_oil_well")
        helper.canenablehelper = IsUncapped
        helper.onenablehelper = ShowSiteMarker
        helper.onstarthelper = UpdateSiteMarker
    end
    if not TheWorld.ismastersim then return end

    site:AddTag("kei_oil_fissure")
    local make_temp = site.MakeTempFissure
    site.MakeTempFissure = function(inst, ...)
        inst:RemoveTag("kei_oil_fissure")
        return make_temp(inst, ...)
    end

    local grow = site.OnDreadstoneMineCooldown
    site.OnDreadstoneMineCooldown = function(inst, fromload)
        if inst._kei_well then
            -- A new growth cycle replaces any saved partial work, but must
            -- not set the MINE_workable tag. SetWorkLeft re-enables mining.
            if not fromload then inst.components.workable.workleft = TUNING.FISSURE_DREADSTONE_WORK end
            inst._kei_stack_due = true
            return
        end
        return grow(inst, fromload)
    end

    local release = site.OnReleasedFromControl
    site.OnReleasedFromControl = function(inst, ...)
        inst._kei_stack_due = nil
        return release(inst, ...)
    end
end

local function NearestFissure(pt)
    if not pt or not TheWorld:HasTag("cave") then return end
    local nearest, d2
    for _, site in ipairs(TheSim:FindEntities(pt.x, 0, pt.z, SNAP_DISTANCE, FISSURE_TAGS)) do
        local distance = site:GetDistanceSqToPoint(pt)
        if not d2 or distance < d2 then
            nearest, d2 = site, distance
        end
    end
    return nearest
end

function OilWell.FindSite(pt)
    local site = NearestFissure(pt)
    if not site or site:HasTag("kei_oil_capped") then return end
    local pos = site:GetPosition()
    if not Power.IsDeviceTileOccupied(pos)
        and TheWorld.Map:IsDeployPointClear(pos, site, 1.35) then
        return pos, site
    end
end

-- Clicking the actual crack would otherwise ask for a USEITEM action
-- without a point. Keep normal picking and mining for all other items.
function OilWell.AttachPicker(picker)
    if not TheWorld or not TheWorld:HasTag("cave") then return end
    local get_actions = picker.GetUseItemActions
    picker.GetUseItemActions = function(self, target, item, right, ...)
        if right and item and item.prefab == "kei_oil_well_item"
            and target and target:HasTag("kei_oil_fissure") then
            return self:GetPointActions(target:GetPosition(), item, true)
        end
        return get_actions(self, target, item, right, ...)
    end
end

function OilWell.AttachPlacer(ghost)
    ghost.AnimState:SetFinalOffset(4)
    ghost.deployhelper_key = "kei_oil_well"
    local placer = ghost.components.placer
    placer.snaptogrid = false
    placer.onupdatetransform = function(inst)
        local site = NearestFissure(inst:GetPosition())
        if site then inst.Transform:SetPosition(site.Transform:GetWorldPosition()) end
    end
    placer.override_build_point_fn = function(inst) return inst:GetPosition() end
    placer.override_testfn = function(inst)
        local pt = inst:GetPosition()
        if not placer.testfn then return OilWell.FindSite(pt) ~= nil, false end
        local can_build, blocked = placer.testfn(pt, inst:GetRotation())
        if blocked and TheInput:GetHUDEntityUnderMouse() == nil then
            local target = TheInput:GetWorldEntityUnderMouse()
            if target and target:HasTag("kei_oil_fissure") then blocked = false end
        end
        return can_build, blocked
    end
end

local function HideOutcrop(site)
    site.components.workable:SetWorkable(false)
    if site.components.inspectable then site:RemoveComponent("inspectable") end
    site:SetPrefabNameOverride(nil)
    for _, symbol in ipairs({ "stack_under", "stack_over", "stack_red" }) do
        site.AnimState:HideSymbol(symbol)
    end
end

local function ReleaseSite(well)
    local site = well._kei_fissure
    if not site or not site:IsValid() or site._kei_well ~= well then return end
    site._kei_well = nil
    site:RemoveTag("kei_oil_capped")
    local due = site._kei_stack_due
    site._kei_stack_due = nil
    local manager = TheWorld.components.shadowthrallmanager
    if due and manager and manager:GetControlledFissure() == site then
        -- Resume the existing outcrop (including partially mined work), or
        -- regrow normally if the cooldown expired while the well was here.
        -- GetWorkLeft() reports zero whenever mining is disabled.
        site:OnDreadstoneMineCooldown(site.components.workable.workleft > 0)
    end
end

function OilWell.Bind(well, site)
    well._kei_fissure = site
    site._kei_well = well
    site:AddTag("kei_oil_capped")
    well:ListenForEvent("onremove", ReleaseSite)
    well:ListenForEvent("onremove", function()
        well._kei_fissure = nil
        well.components.container:DropEverything()
        well:Remove()
    end, site)

    -- Covers both an already visible stack and a save whose world manager
    -- restored the stack before the well's OnLoadPostPass.
    if site.components.workable.workable or site.components.inspectable then
        site._kei_stack_due = true
        HideOutcrop(site)
        -- Vanilla shows the symbols seven frames after the mining flag.
        well:DoTaskInTime(8 * FRAMES, function()
            if site._kei_well == well and site.components.inspectable then HideOutcrop(site) end
        end)
    end
end

local function UpdateMeter(inst, new_build)
    local level = math.min(METER_STEPS - 1, math.floor(inst.kei_oil_progress * METER_STEPS / SECONDS_PER_OIL))
    if not new_build and level == inst.kei_oil_meter_level then return end
    inst.kei_oil_meter_level = level
    if level == 0 then
        inst.AnimState:ClearOverrideSymbol("meter_fill")
    else
        inst.AnimState:OverrideSymbol("meter_fill", new_build or inst.AnimState:GetBuild(),
            string.format("oil_fill_%02d", level))
    end
end

local function OnPowerTick(inst, dt)
    if not inst._kei_fissure then return end
    inst.kei_oil_progress = inst.kei_oil_progress + dt
    local units = math.floor(inst.kei_oil_progress / SECONDS_PER_OIL)
    if units > 0 and OutputSlot.Store(inst, "kei_crude_oil", units) then
        inst.kei_oil_progress = inst.kei_oil_progress - units * SECONDS_PER_OIL
    end
    UpdateMeter(inst)
end

-- The crank turns once in 59 frames. Start and brake share the same
-- angles as the uninterrupted loop, including rapid changes of supply.
local TURN, BRAKE = 59, 15
local function CurrentPhase(anim)
    local i = anim:GetCurrentAnimationFrame()
    if anim:IsCurrentAnimation("working_loop") then return TURN / 2 + i end
    if anim:IsCurrentAnimation("working_pre") then return i * i / (2 * TURN) end
    if anim:IsCurrentAnimation("coast") then return i - BRAKE / 2 end
    if anim:IsCurrentAnimation("working_pst") then return -(BRAKE - i) ^ 2 / (2 * BRAKE) end
end

local function PlayState(inst, powered)
    local anim = inst.AnimState
    local phase = CurrentPhase(anim)
    if POPULATING then
        anim:PlayAnimation(powered and "working_loop" or "off", true)
    elseif powered then
        if phase then
            anim:PlayAnimation("working_loop", true)
            anim:SetFrame(math.floor(phase - TURN / 2 + .5) % TURN)
        else
            anim:PlayAnimation("working_pre")
            anim:PushAnimation("working_loop", true)
        end
    elseif phase then
        anim:PlayAnimation("coast")
        anim:SetFrame(math.floor(phase + BRAKE / 2 + .5) % TURN)
        anim:PushAnimation("working_pst", false)
        anim:PushAnimation("off", true)
    else
        anim:PlayAnimation("off", true)
    end
end

-- Both banks share a crank cycle. Restore the pending transition as well
-- as the visible frame, including the two-part stop after a power cut.
function OilWell.Swap(inst, bank)
    local anim = inst.AnimState
    local time = anim:GetCurrentAnimationTime()
    local clip = "off"
    for _, name in ipairs({ "deploy", "working_pre", "working_loop", "coast", "working_pst", "on" }) do
        if anim:IsCurrentAnimation(name) then
            clip = name
            break
        end
    end
    anim:SetBankAndPlayAnimation(bank, clip, clip == "off" or clip == "on" or clip == "working_loop")
    anim:SetBuild(bank)
    if time and time > 0 then anim:SetTime(time) end
    if clip == "working_pre" then
        anim:PushAnimation("working_loop", true)
    elseif clip == "coast" or clip == "working_pst" then
        if clip == "coast" then anim:PushAnimation("working_pst", false) end
        anim:PushAnimation("off", true)
    end
    -- The existing deployment task owns the transition out of deploy.
    UpdateMeter(inst, bank)
end

function OilWell.SetPowered(inst, powered)
    if inst.kei_power_animation_powered == powered then return end
    inst.kei_power_animation_powered = powered
    if TheWorld.ismastersim and not inst._kei_pump_assembling then
        PlayState(inst, powered)
    end
end

local function FinishDeploy(inst)
    inst._kei_pump_assembling = nil
    PlayState(inst, inst._kei_powered:value())
end

function OilWell.SetUp(inst, save_device, load_device, hammer_device)
    OutputSlot.SetUp(inst, "kei_oil_well")
    inst.OnPowerTick = OnPowerTick
    inst.kei_oil_progress = 0
    UpdateMeter(inst)
    inst:ListenForEvent("onbuilt", function(well)
        if not well._kei_fissure then
            local _, site = OilWell.FindSite(well:GetPosition())
            if site then OilWell.Bind(well, site) end
        end
        well.AnimState:PlayAnimation("deploy")
        well._kei_pump_assembling = well:DoTaskInTime(45 * FRAMES, FinishDeploy)
    end)
    inst.OnSave = function(entity, data)
        local refs = save_device(entity, data) or {}
        data.oil_progress = entity.kei_oil_progress
        if entity._kei_fissure then
            data.oil_fissure = entity._kei_fissure.GUID
            table.insert(refs, data.oil_fissure)
        end
        return refs
    end
    inst.OnLoad = function(entity, data)
        load_device(entity, data)
        entity.kei_oil_progress = data and data.oil_progress or 0
        UpdateMeter(entity)
    end
    inst.OnLoadPostPass = function(well, newents, data)
        local record = data and newents[data.oil_fissure]
        local site = record and record.entity
        if not site or not site:IsValid() or site._kei_well
            or not site:HasTag("kei_oil_fissure") or not well:IsNear(site, .1) then
            well:Remove()
            return
        end
        OilWell.Bind(well, site)
        Power.LoadConnections(well, newents, data)
    end
    inst.components.workable:SetOnFinishCallback(function(entity)
        entity.components.container:DropEverything()
        hammer_device(entity)
    end)
end

return OilWell
