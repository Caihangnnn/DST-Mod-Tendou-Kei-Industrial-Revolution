-- Slot 1 accepts data disks. Each sealed gift has a withdrawal-only output.
local Power = require("kei/power/system")
local OutputSlot = require("kei/power/output_slot")
local Press = { WATTS = 800, SECONDS = 120 }
Press.ITEMS = {
    "kei_data_disk",
    "kei_blank_cd_random",
    "kei_combat_cd_blue_random",
    "kei_combat_cd_golden_random",
    "kei_combat_cd_purple_random",
}

-- Relative frequency of the four task rewards (every 5, 10, 15, 30 tasks).
local function RollSlot()
    local roll = math.random(12)
    return roll <= 6 and 2 or roll <= 9 and 3 or roll <= 11 and 4 or 5
end

function Press.ItemTest(container, item, slot)
    if not item then return false end
    if slot == nil or slot == 1 then
        if item.prefab ~= Press.ITEMS[1] or not item.replica.stackable then return false end
        local input = container:GetItemInSlot(1)
        if input then
            return not input.replica.stackable:IsFull() and input.replica.stackable:CanStackWith(item)
        end
        return slot == nil or container.kei_storing_output or not item.replica.stackable:IsOverStacked()
    end
    return container.kei_storing_output == true and item.prefab == Press.ITEMS[slot]
end

-- A miner may offer an infinite stack. Advertise only the real input capacity.
local function CanAcceptCount(container, item, count)
    if not container:CanTakeItemInSlot(item, nil) then return 0 end
    local input = container:GetItemInSlot(1)
    local stack = item.components.stackable
    local room = input and input.components.stackable:RoomLeft() or stack.originalmaxsize or stack.maxsize
    return math.max(0, math.min(room, count or stack:StackSize()))
end

local function SetMotion(inst, powered)
    local anim = inst.AnimState
    local loop = powered and "working_loop" or "off"
    if POPULATING then
        anim:PlayAnimation(loop, true)
    else
        anim:PlayAnimation(powered and "working_pre" or "working_pst")
        anim:PushAnimation(loop, true)
    end
end

-- The server owns the animation queue. Finish the sweep under the cover even
-- if the last disk was consumed or the grid switches while the ring is lit.
local function PlayOnce(inst, clip)
    if inst._press_motion then inst._press_motion:Cancel() end
    inst.AnimState:PlayAnimation(clip)
    inst._press_motion = inst:DoTaskInTime(inst.AnimState:GetCurrentAnimationLength(), function(entity)
        entity._press_motion = nil
        if entity._kei_powered:value() then
            SetMotion(entity, true)
        else
            entity.AnimState:PlayAnimation("off", true)
        end
    end)
end

function Press.SetPowered(inst, powered)
    if not TheWorld.ismastersim or inst.kei_power_animation_powered == powered then return end
    inst.kei_power_animation_powered = powered
    if not inst._press_motion then SetMotion(inst, powered) end
end

local function Remaining(inst)
    return Press.SECONDS - inst._press_seconds
end

local function Blocked(inst)
    local slot = inst._press_target
    local item = slot and inst.components.container:GetItemInSlot(slot)
    return item and (item.prefab ~= Press.ITEMS[slot] or item.components.stackable:IsFull())
end

local function Finish(inst, input, slot)
    local container = inst.components.container
    local gift = SpawnPrefab(Press.ITEMS[slot])
    if not gift then return false end
    container.kei_storing_output = true
    local stored = container:GiveItem(gift, slot, nil, false)
    container.kei_storing_output = nil
    if not stored then
        gift:Remove()
        return false
    end
    -- Debit exactly one disk only after the sealed reward has a place to go.
    container:RemoveItem(input, false):Remove()
    inst._press_seconds, inst._press_target = 0, nil
    PlayOnce(inst, "release_" .. slot)
    return true
end

local function Refresh(inst)
    if inst._press_busy then return end
    local container = inst.components.container
    local input = container:GetItemInSlot(1)
    -- Removing a disk, losing power or saving must not reroll the next colour.
    if input and not inst._press_target and not container.kei_storing_output then
        inst._press_target = RollSlot()
    end

    local ready = input and inst._press_target and not Blocked(inst)
    if ready and inst._press_seconds >= Press.SECONDS and not container.kei_storing_output then
        -- Retry a paid batch after inventory changes without buying another tick.
        inst._press_busy = true
        local stored = Finish(inst, input, inst._press_target)
        inst._press_busy = nil
        if stored then return Refresh(inst) end
    end

    local demand = ready and inst._press_seconds < Press.SECONDS and Press.WATTS or 0
    if demand ~= inst.kei_power_consumption then
        inst.kei_power_consumption = demand
        if inst.SetPowerState then Power.RefreshAll(0) end
    end
end

local function Advance(inst, dt)
    -- The grid splits elapsed time at GetPowerWorkRemaining.
    inst._press_seconds = inst._press_seconds + dt
    if inst._press_seconds >= Press.SECONDS - 1e-8 then
        inst._press_seconds = Press.SECONDS
        Refresh(inst)
    end
end

function Press.SetUp(inst)
    OutputSlot.SetUp(inst, "kei_disc_press", true)
    inst.components.container.CanAcceptCount = CanAcceptCount
    inst._press_seconds = 0
    inst.OnPowerTick, inst.GetPowerWorkRemaining = Advance, Remaining
    local function changed() Refresh(inst) end
    inst:ListenForEvent("itemget", function(_, data)
        inst:ListenForEvent("stacksizechange", changed, data.item)
        changed()
    end)
    inst:ListenForEvent("itemlose", function(_, data)
        inst:RemoveEventCallback("stacksizechange", changed, data.prev_item)
        changed()
    end)
    inst:ListenForEvent("onbuilt", function(entity) PlayOnce(entity, "place") end)
    Refresh(inst)
end

function Press.Load(inst, data)
    inst._press_seconds = math.clamp(tonumber(data.press_seconds) or 0, 0, Press.SECONDS)
    local slot = data.press_target
    inst._press_target = type(slot) == "number" and slot ~= 1 and Press.ITEMS[slot] and slot or nil
    Refresh(inst)
end

function Press.Describe(inst)
    local status
    if not inst.components.container:GetItemInSlot(1) then
        status = "放入数据磁盘，自动刻录随机协议礼盒。"
    elseif Blocked(inst) then
        local name = STRINGS.NAMES[string.upper(Press.ITEMS[inst._press_target])]
        status = name .. "格已满，取走后继续。"
    elseif inst._press_seconds >= Press.SECONDS then
        status = "礼盒暂时无法存入，请整理格子。"
    else
        status = inst._kei_powered:value() and "刻录中" or "等待供电"
        status = status .. " · " .. Press.WATTS .. " W"
    end
    return string.format("%s\n刻录进度 %d%%，还需通电 %d 秒。", status,
        math.floor(inst._press_seconds * 100 / Press.SECONDS), math.ceil(Remaining(inst) - 1e-8))
end

return Press
