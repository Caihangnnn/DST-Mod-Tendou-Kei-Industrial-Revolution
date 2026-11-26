-- 便携电池充电机（kei_electrobank_charger_small）的充能进度、动画同步与供电状态逻辑。
local Power = require("kei/power/system")

local ELECTROBANK_CHARGE_TIME = 60
local ELECTROBANK_METER_SYMBOL_PREFIX = "meter_"
local ELECTROBANK_METER_LEVELS = 15
local ELECTROBANK_STOP_ANIMATION = "stop"
-- Completing a charge uses the post-working animation before entering the
-- charged idle state. Removing a battery goes directly to `off`.
local ELECTROBANK_COMPLETE_ANIMATION = "working_pst"
-- The charger consumes power continuously through the power-system tick.
-- Fifteen four-second steps line up with the fifteen authored meter layers
-- while keeping the total charge time at sixty seconds.
local ELECTROBANK_CHARGE_TICK = 4

local function GetChargerBattery(inst)
    local container = inst ~= nil and inst.components ~= nil
        and inst.components.container or nil
    return container ~= nil and container:GetItemInSlot(1) or nil
end

local function DisableChargerOpening(inst)
    local container = inst ~= nil and inst.components ~= nil
        and inst.components.container or nil
    if container == nil then
        return
    end

    -- The charger is operated through its dedicated interaction actions.
    -- Keep the internal container for server-side storage, but never expose
    -- its widget or allow the vanilla RUMMAGE/STORE actions to open it.
    container.canbeopened = false
end

local function IsEmptyElectrobank(item)
    return item ~= nil and item.prefab == "kei_emptyelectrobank"
end

local function IsFullElectrobank(item)
    return item ~= nil and item.prefab == "kei_electrobank"
end

local function SetChargerContentsState(inst, state)
    if inst ~= nil
        and inst._kei_charger_contents ~= nil
        and TheWorld ~= nil and TheWorld.ismastersim
    then
        inst._kei_charger_contents:set(state or 0)
    end
end

local function GetChargerContentsState(inst)
    local battery = GetChargerBattery(inst)
    return IsFullElectrobank(battery) and 2 or (IsEmptyElectrobank(battery) and 1 or 0)
end

local function SetChargerMeter(inst, progress)
    progress = math.max(0, math.min(1, progress or 0))
    inst.kei_electrobank_charge_progress = progress
    if inst._kei_charger_progress ~= nil
        and TheWorld ~= nil and TheWorld.ismastersim
    then
        inst._kei_charger_progress:set(progress)
    end

    if inst == nil or inst.AnimState == nil then
        return
    end

    -- Match wx78_drone_zap_overlay: the progress symbols belong to the
    -- current AnimState, so change only their visibility. Keep exactly one
    -- of meter_1..meter_15 visible instead of stacking the full set of fills.
    for level = 1, ELECTROBANK_METER_LEVELS do
        inst.AnimState:Hide(ELECTROBANK_METER_SYMBOL_PREFIX .. level)
    end

    -- Fifteen equal intervals: 0% is empty, each additional 1/15 of charge
    -- advances one image, and exactly 100% shows meter_15.
    local level = progress >= 1 and ELECTROBANK_METER_LEVELS
        or math.floor(progress * ELECTROBANK_METER_LEVELS)
    if level > 0 then
        inst.AnimState:Show(ELECTROBANK_METER_SYMBOL_PREFIX .. level)
    end
end

local function RefreshChargerMeter(inst)
    if inst == nil or inst._kei_charger_progress == nil then
        return
    end
    SetChargerMeter(inst, inst._kei_charger_progress:value())
end

local function ApplyChargerAnimation(inst, animation)
    if inst == nil or inst.AnimState == nil or animation == nil then
        return
    end

    inst.kei_electrobank_animation = animation
    if animation == "working_loop"
        and inst.AnimState:IsCurrentAnimation("working_loop")
    then
        inst.AnimState:Resume()
    else
        inst.AnimState:PlayAnimation(animation, animation == "working_loop"
            or animation == "off" or animation == "on"
            or animation == ELECTROBANK_STOP_ANIMATION)
    end

    -- Changing the charger's main animation can rebuild the shared KAnim
    -- symbol state. Re-apply the selected meter level after every animation
    -- transition so the authored layers never appear all at once.
    SetChargerMeter(inst, inst.kei_electrobank_charge_progress or 0)
end

local function QueueChargerAnimationSync(inst)
    if inst == nil or inst._kei_charger_animation_sync_task ~= nil then
        return
    end

    -- The animation string, powered bool, and net events can be delivered in
    -- different dirty-event callbacks during the same simulation tick.  Wait
    -- one tick, then reconcile from the current net values so a late state
    -- event cannot leave the charger in the wrong animation.
    inst._kei_charger_animation_sync_task = inst:DoTaskInTime(0, function(entity)
        entity._kei_charger_animation_sync_task = nil
        if not entity:IsValid() or entity.AnimState == nil
            or entity._kei_charger_animation == nil
        then
            return
        end

        local animation = entity._kei_charger_animation:value()
        -- `_kei_powered` is the authoritative circuit result.  The animation
        -- net string and the power net bool can arrive in separate dirty
        -- events; do not let an older `stop` value prevent a powered charger
        -- from resuming its working loop.
        if entity._kei_powered ~= nil and entity._kei_powered:value() then
            if not entity.AnimState:IsCurrentAnimation("working_loop") then
                ApplyChargerAnimation(entity, "working_loop")
            else
                entity.AnimState:Resume()
            end
        elseif animation == "working_loop" then
            if not entity.AnimState:IsCurrentAnimation(ELECTROBANK_STOP_ANIMATION) then
                ApplyChargerAnimation(entity, ELECTROBANK_STOP_ANIMATION)
            end
        end
    end)
end

local function ReconcileChargerAnimation(inst)
    if inst == nil or not inst:IsValid() or inst.AnimState == nil
        or inst._kei_charger_animation == nil
    then
        return
    end

    -- The animation name can remain `working_loop` while only the powered
    -- state changes.  In that case no animation-string dirty event is
    -- generated, so explicitly reconcile the state animation as well.
    local animation = inst._kei_charger_animation:value()
    if inst._kei_powered ~= nil and inst._kei_powered:value() then
        if not inst.AnimState:IsCurrentAnimation("working_loop") then
            ApplyChargerAnimation(inst, "working_loop")
        else
            inst.AnimState:Resume()
        end
    elseif animation == "working_loop" then
        if not inst.AnimState:IsCurrentAnimation(ELECTROBANK_STOP_ANIMATION) then
            ApplyChargerAnimation(inst, ELECTROBANK_STOP_ANIMATION)
        end
    end
end

local function OnChargerAnimationDirty(inst)
    local animation = inst._kei_charger_animation:value()
    if animation ~= nil and animation ~= "" then
        if animation == "working_loop"
            or animation == ELECTROBANK_STOP_ANIMATION
        then
            QueueChargerAnimationSync(inst)
        else
            ApplyChargerAnimation(inst, animation)
        end
    end
end

local function OnChargerPauseDirty(inst)
    if inst ~= nil and inst.AnimState ~= nil then
        -- The server keeps the authoritative animation state. The client
        -- receives this legacy event and reconciles to the authoritative
        -- working/stop state instead of freezing a working-loop frame.
        QueueChargerAnimationSync(inst)
    end
end

local function OnChargerResumeDirty(inst)
    if inst == nil or inst.AnimState == nil then
        return
    end

    QueueChargerAnimationSync(inst)
end

local function OnChargerProgressDirty(inst)
    RefreshChargerMeter(inst)
end

local function StopChargerTask(inst)
    if inst.kei_electrobank_charge_task ~= nil then
        inst.kei_electrobank_charge_task:Cancel()
        inst.kei_electrobank_charge_task = nil
    end
end

local function StopChargerPostTask(inst)
    if inst.kei_electrobank_post_task ~= nil then
        inst.kei_electrobank_post_task:Cancel()
        inst.kei_electrobank_post_task = nil
    end
end

local SetChargerAnimation

local function StopChargerAnimation(inst)
    if inst == nil or inst.AnimState == nil then
        return
    end

    SetChargerAnimation(inst, ELECTROBANK_STOP_ANIMATION)
end

local function PlayChargerCompleteAnimation(inst)
    if inst == nil or not inst:IsValid() then
        return
    end

    StopChargerPostTask(inst)
    SetChargerAnimation(inst, ELECTROBANK_COMPLETE_ANIMATION)
    inst.kei_electrobank_post_task = inst:DoTaskInTime(
        math.max(FRAMES, inst.AnimState:GetCurrentAnimationLength()),
        function(entity)
            entity.kei_electrobank_post_task = nil
            if not entity:IsValid() then
                return
            end

            -- The converted full battery remains in the charger while this
            -- animation plays. If it was removed or the charger was reset,
            -- the item-loss path has already selected `off`.
            if IsFullElectrobank(GetChargerBattery(entity))
            then
                SetChargerAnimation(entity, "on")
            end
        end
    )
end

SetChargerAnimation = function(inst, animation)
    ApplyChargerAnimation(inst, animation)
    if inst._kei_charger_animation ~= nil
        and TheWorld ~= nil and TheWorld.ismastersim
    then
        inst._kei_charger_animation:set(animation)
    end
    if animation == "on" then
        SetChargerMeter(inst, 1)
    end
end

local function ResumeChargerAnimation(inst)
    if inst == nil or inst.AnimState == nil then
        return
    end

    if not inst.AnimState:IsCurrentAnimation("working_loop") then
        SetChargerAnimation(inst, "working_loop")
    else
        inst.AnimState:Resume()
        if inst._kei_charger_resume ~= nil
            and TheWorld ~= nil and TheWorld.ismastersim
        then
            inst._kei_charger_resume:push()
        end
    end
end

local function UpdateChargerPowerDemand(inst)
    local battery = GetChargerBattery(inst)
    inst.kei_power_consumption = IsEmptyElectrobank(battery)
        and inst.kei_electrobank_pre_done
        and (inst.kei_electrobank_power or Power.ELECTROBANK_CHARGER_POWER)
        or 0
end

local function StartElectrobankCharging(inst)
    if not IsEmptyElectrobank(GetChargerBattery(inst))
        or not inst.kei_electrobank_pre_done
        or not inst.kei_electrobank_powered
    then
        return
    end

    if inst.kei_electrobank_charge_task == nil then
        if inst.AnimState:IsCurrentAnimation("working_loop") then
            ResumeChargerAnimation(inst)
        else
            SetChargerAnimation(inst, "working_loop")
        end
        inst.kei_electrobank_charge_task = inst:DoPeriodicTask(
            ELECTROBANK_CHARGE_TICK,
            function(entity)
                if not entity:IsValid() then
                    return
                end
                if not entity.kei_electrobank_powered
                    or not IsEmptyElectrobank(GetChargerBattery(entity))
                then
                    return
                end

                -- DoPeriodicTask callbacks receive the entity and the extra
                -- arguments supplied at registration, not a frame delta.
                -- The power system itself ticks at the same fixed interval.
                SetChargerMeter(
                    entity,
                    (entity.kei_electrobank_charge_progress or 0)
                        + ELECTROBANK_CHARGE_TICK / ELECTROBANK_CHARGE_TIME
                )
                if entity.kei_electrobank_charge_progress >= 1 then
                    StopChargerTask(entity)
                    local container = entity.components.container
                    -- Replacing the internal empty battery with the charged
                    -- output is one atomic machine operation.  Suppress the
                    -- normal player insert/remove animation callbacks while
                    -- the container emits its item events.
                    entity.kei_electrobank_converting = true
                    local empty = container ~= nil
                        and container:RemoveItemBySlot(1) or nil
                    if empty ~= nil then
                        empty:Remove()
                    end

                    local full = SpawnPrefab("kei_electrobank")
                    local stored = false
                    if full ~= nil and container ~= nil then
                        entity.kei_electrobank_inserting_output = true
                        stored = container:GiveItem(full, 1, nil, false)
                        entity.kei_electrobank_inserting_output = nil
                        if not stored and full:IsValid() then
                            full.Transform:SetPosition(entity.Transform:GetWorldPosition())
                            full.components.inventoryitem:OnDropped(true, 0.5)
                        end
                    end
                    SetChargerContentsState(entity, stored and 2 or 0)
                    entity.kei_electrobank_converting = nil

                    entity.kei_electrobank_pre_done = false
                    entity.kei_electrobank_powered = false
                    entity.kei_power_consumption = 0
                    DisableChargerOpening(entity)
                    -- A completed charge transitions through working_pst;
                    -- after it finishes, PlayChargerCompleteAnimation moves
                    -- the charger into its charged `on` state.
                    PlayChargerCompleteAnimation(entity)
                    Power.RefreshAll(0)
                end
            end,
            ELECTROBANK_CHARGE_TICK
        )
    else
        -- The task can survive a transient power-state refresh while the
        -- delayed power-loss callback is pending. Explicitly resume the
        -- animation when power is available again.
        ResumeChargerAnimation(inst)
    end
end

-- The battery insertion and power-system callbacks are independent events.
-- Keep the actual work/stop decision in one place so either event can
-- re-evaluate the charger, including a charger that is already showing stop
-- when its power node becomes available again.
local function ReevaluateChargerWorkState(inst)
    if inst == nil or not inst:IsValid() then
        return false
    end

    local battery = GetChargerBattery(inst)
    if not IsEmptyElectrobank(battery) or not inst.kei_electrobank_pre_done then
        return false
    end

    UpdateChargerPowerDemand(inst)
    if inst.kei_electrobank_powered then
        StartElectrobankCharging(inst)
        return true
    end

    -- A charger can enter stop before a charge task has ever been created
    -- (for example, when a battery is inserted into an unpowered circuit).
    -- Always clear any stale task and make the stop state authoritative.
    StopChargerTask(inst)
    if not inst.AnimState:IsCurrentAnimation(ELECTROBANK_STOP_ANIMATION) then
        StopChargerAnimation(inst)
    end
    return false
end

local function OnChargerPreDone(inst)
    inst.kei_electrobank_pre_task = nil
    if not inst:IsValid() or not IsEmptyElectrobank(GetChargerBattery(inst)) then
        return
    end
    inst.kei_electrobank_pre_done = true
    UpdateChargerPowerDemand(inst)
    Power.RefreshAll(0)
    ReevaluateChargerWorkState(inst)
end

local function OnChargerItemGet(inst, data)
    if inst.kei_electrobank_converting then
        return
    end
    local item = data ~= nil and data.item or nil
    if not IsEmptyElectrobank(item) then
        return
    end

    SetChargerContentsState(inst, 1)

    StopChargerPostTask(inst)
    -- Once a battery is accepted, close and lock the machine. The slot stays
    -- unavailable until the charger has produced the full battery.
    DisableChargerOpening(inst)
    if inst.components.container ~= nil and inst.components.container:IsOpen() then
        inst.components.container:Close()
    end
    StopChargerTask(inst)
    if inst.kei_electrobank_pre_task ~= nil then
        inst.kei_electrobank_pre_task:Cancel()
        inst.kei_electrobank_pre_task = nil
    end
    if not inst.kei_electrobank_loading then
        SetChargerMeter(inst, 0)
    end
    -- Insertion enters the working loop immediately. There is no separate
    -- working_pre phase: the loop is either allowed to run by the power
    -- system or switches to the authored stop state when power is unavailable.
    inst.kei_electrobank_pre_done = true
    inst.kei_electrobank_powered = false
    UpdateChargerPowerDemand(inst)
    SetChargerAnimation(inst, "working_loop")
    Power.RefreshAll(0)
    ReevaluateChargerWorkState(inst)
end

local function OnChargerItemLose(inst, data)
    if inst.kei_electrobank_converting then
        return
    end
    -- Container:itemlose uses `prev_item` (unlike itemget, which uses
    -- `item`). Accept both names so taking a battery always tears down the
    -- charging state.
    local item = data ~= nil and (data.item or data.prev_item) or nil
    if not IsEmptyElectrobank(item) and not IsFullElectrobank(item) then
        return
    end

    SetChargerContentsState(inst, 0)

    StopChargerPostTask(inst)
    StopChargerTask(inst)
    if inst.kei_electrobank_pre_task ~= nil then
        inst.kei_electrobank_pre_task:Cancel()
        inst.kei_electrobank_pre_task = nil
    end
    if not inst.kei_electrobank_loading then
        SetChargerMeter(inst, 0)
    end
    inst.kei_electrobank_pre_done = false
    inst.kei_electrobank_powered = false
    inst.kei_power_consumption = 0
    -- A completed battery may be removed, after which the empty charger is
    -- available for the next battery. Removal has no separate animation.
    DisableChargerOpening(inst)
    SetChargerAnimation(inst, "off")
    Power.RefreshAll(0)
end

local function SetChargerPowered(inst, powered)
    powered = powered == true
    inst._kei_powered:set(powered)
    inst.kei_electrobank_powered = powered
    if powered then
        if inst.kei_electrobank_power_loss_task ~= nil then
            inst.kei_electrobank_power_loss_task:Cancel()
            inst.kei_electrobank_power_loss_task = nil
        end
        -- Do not require an existing charge task here.  The normal recovery
        -- path is stop -> node powered -> start a fresh task and working loop.
        ReevaluateChargerWorkState(inst)
    else
        -- RefreshCircuit may update several endpoints in one pass. Defer the
        -- final stop check by one tick so a charger that is immediately
        -- powered again is not left in stop by an intermediate state.
        if inst.kei_electrobank_power_loss_task == nil then
            inst.kei_electrobank_power_loss_task = inst:DoTaskInTime(0, function(entity)
                entity.kei_electrobank_power_loss_task = nil
                if entity:IsValid() and not entity.kei_electrobank_powered then
                    ReevaluateChargerWorkState(entity)
                end
            end)
        end
    end
end

return {
    GetChargerBattery = GetChargerBattery,
    DisableChargerOpening = DisableChargerOpening,
    IsEmptyElectrobank = IsEmptyElectrobank,
    IsFullElectrobank = IsFullElectrobank,
    SetChargerContentsState = SetChargerContentsState,
    GetChargerContentsState = GetChargerContentsState,
    SetChargerMeter = SetChargerMeter,
    RefreshChargerMeter = RefreshChargerMeter,
    QueueChargerAnimationSync = QueueChargerAnimationSync,
    ReconcileChargerAnimation = ReconcileChargerAnimation,
    OnChargerAnimationDirty = OnChargerAnimationDirty,
    OnChargerPauseDirty = OnChargerPauseDirty,
    OnChargerResumeDirty = OnChargerResumeDirty,
    OnChargerProgressDirty = OnChargerProgressDirty,
    StopChargerTask = StopChargerTask,
    StopChargerPostTask = StopChargerPostTask,
    SetChargerAnimation = SetChargerAnimation,
    UpdateChargerPowerDemand = UpdateChargerPowerDemand,
    ReevaluateChargerWorkState = ReevaluateChargerWorkState,
    OnChargerItemGet = OnChargerItemGet,
    OnChargerItemLose = OnChargerItemLose,
    SetChargerPowered = SetChargerPowered,
}