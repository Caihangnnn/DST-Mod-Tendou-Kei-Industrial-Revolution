local Power = require("kei/power/system")
local OutputSlot = require("kei/power/output_slot")
local Synth = { WATTS = 200, SECONDS = 30, ITEMS = { "nitre", "goldnugget", "kei_battery" } }

function Synth.ItemTest(container, item, slot)
    if not item then return false end
    if slot == 3 then
        return container.kei_storing_output == true and item.prefab == Synth.ITEMS[3]
    end
    return (slot == nil or slot == 1) and item.prefab == Synth.ITEMS[1]
        or (slot == nil or slot == 2) and item.prefab == Synth.ITEMS[2]
end

local function PlayOnce(inst, clip)
    if inst._synth_motion then inst._synth_motion:Cancel() end
    inst.AnimState:PlayAnimation(clip)
    inst._synth_motion = inst:DoTaskInTime(inst.AnimState:GetCurrentAnimationLength(), function(machine)
        machine._synth_motion = nil
        machine.AnimState:PlayAnimation(machine._kei_powered:value() and "working_loop" or "off", true)
    end)
end

function Synth.SetPowered(inst, powered)
    if not TheWorld.ismastersim or inst.kei_power_animation_powered == powered then return end
    inst.kei_power_animation_powered = powered
    if not inst._synth_motion then
        PlayOnce(inst, powered and "working_pre" or "working_pst")
    end
end

local function Ready(container)
    local product = container:GetItemInSlot(3)
    return container:GetItemInSlot(1) and container:GetItemInSlot(2)
        and not (product and product.components.stackable:IsFull())
end

local function Finish(inst, container)
    local cell = SpawnPrefab(Synth.ITEMS[3])
    if not cell then return false end
    container.kei_storing_output = true
    local stored = container:GiveItem(cell, 3, nil, false)
    container.kei_storing_output = nil
    if not stored then
        cell:Remove()
        return false
    end
    -- Only consume the two reagents after the output has been accepted.
    for slot = 1, 2 do
        container:RemoveItem(container:GetItemInSlot(slot), false):Remove()
    end
    inst._synth_seconds = 0
    PlayOnce(inst, "release")
    return true
end

local function Refresh(inst)
    if inst._synth_busy then return end
    local container = inst.components.container
    if Ready(container) and inst._synth_seconds >= Synth.SECONDS and not container.kei_storing_output then
        inst._synth_busy = true
        Finish(inst, container)
        inst._synth_busy = nil
    end
    local demand = Ready(container) and inst._synth_seconds < Synth.SECONDS and Synth.WATTS or 0
    if inst.kei_power_consumption ~= demand then
        inst.kei_power_consumption = demand
        Power.RefreshAll(0)
    end
end

function Synth.SetUp(inst)
    OutputSlot.SetUp(inst, "kei_battery_synth", true)
    local container = inst.components.container
    function container:CanAcceptCount(item, count)
        if not self:CanTakeItemInSlot(item, nil) then return 0 end
        local input = self:GetItemInSlot(item.prefab == Synth.ITEMS[1] and 1 or 2)
        local stack = item.components.stackable
        if input and not input.components.stackable:CanStackWith(item) then return 0 end
        local room = input and input.components.stackable:RoomLeft() or stack.originalmaxsize or stack.maxsize
        return math.min(count or stack:StackSize(), room)
    end
    inst._synth_seconds = 0
    function inst:GetPowerWorkRemaining()
        return Synth.SECONDS - self._synth_seconds
    end
    function inst:OnPowerTick(dt)
        self._synth_seconds = self._synth_seconds + dt
        if self:GetPowerWorkRemaining() <= 1e-8 then
            self._synth_seconds = Synth.SECONDS
            Refresh(self)
        end
    end
    local function changed() Refresh(inst) end
    inst:ListenForEvent("itemget", function(_, data)
        inst:ListenForEvent("stacksizechange", changed, data.item)
        Refresh(inst)
    end)
    inst:ListenForEvent("itemlose", function(_, data)
        inst:RemoveEventCallback("stacksizechange", changed, data.prev_item)
        Refresh(inst)
    end)
    inst:ListenForEvent("onbuilt", function(machine) PlayOnce(machine, "place") end)
end

function Synth.Load(inst, data)
    inst._synth_seconds = math.clamp(tonumber(data.synth_seconds) or 0, 0, Synth.SECONDS)
    Refresh(inst)
end

function Synth.Describe(inst)
    local container = inst.components.container
    local status = "等待供电"
    if not container:GetItemInSlot(1) or not container:GetItemInSlot(2) then
        status = "请放入硝石和金块"
    elseif not Ready(container) then
        status = "成品格已满"
    elseif inst._kei_powered:value() then
        status = "正在合成便携电池"
    end
    return string.format("%s · %d W\n合成进度 %d%%，还需通电 %d 秒。", status, Synth.WATTS,
        math.floor(inst._synth_seconds * 100 / Synth.SECONDS), math.ceil(inst:GetPowerWorkRemaining()))
end

return Synth
