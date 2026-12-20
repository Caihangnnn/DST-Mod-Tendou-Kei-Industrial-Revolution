-- Both battery stations accept one input stack and expose one withdrawal-only output.
local BatterySlots = {}

BatterySlots.devices = {
    kei_electrobank_charger_small = { input = "kei_emptyelectrobank", output = "kei_electrobank" },
    kei_electrobank_discharger_large = { input = "kei_electrobank", output = "kei_emptyelectrobank" },
}

function BatterySlots.ItemTest(container, item, slot)
    local inst = container.inst
    local device = BatterySlots.devices[inst.prefab]
    if slot == 2 then
        return item ~= nil and item.prefab == device.output
            and (inst.kei_electrobank_loading == true or inst.kei_electrobank_converting == true
                or inst.kei_charger_transferring == true)
    end
    if (slot ~= nil and slot ~= 1) or item == nil or item.prefab ~= device.input then return false end
    local input = container:GetItemInSlot(1)
    if input then return not input.replica.stackable:IsFull() and input.replica.stackable:CanStackWith(item) end
    return slot == nil or inst.kei_electrobank_loading == true or not item.replica.stackable:IsOverStacked()
end

function BatterySlots.UpdateState(inst)
    local container = inst.components.container
    local input, output = container:GetItemInSlot(1), container:GetItemInSlot(2)
    inst._kei_charger_contents:set((input and input.components.stackable:IsFull() and 1 or 0) + (output and 2 or 0))
end

function BatterySlots.ConvertOne(inst)
    local container = inst.components.container
    local input, output = container:GetItemInSlot(1), container:GetItemInSlot(2)
    if input == nil or (output and output.components.stackable:IsFull()) then return false end
    local product = SpawnPrefab(BatterySlots.devices[inst.prefab].output)
    if product == nil then return false end
    -- Commit the input only after its matching output fits.
    inst.kei_electrobank_converting = true
    local stored = container:GiveItem(product, 2, nil, false)
    if not stored then
        product:Remove()
    elseif input.components.stackable:IsStack() then
        input.components.stackable:SetStackSize(input.components.stackable:StackSize() - 1)
    else
        container:RemoveItemBySlot(1):Remove()
    end
    inst.kei_electrobank_converting = nil
    return stored
end

function BatterySlots.SetUp(inst, prefab, refresh)
    local container = inst.components.container
    container:WidgetSetup(prefab)
    function container:CanAcceptCount(item, maxcount)
        if not self:CanTakeItemInSlot(item, nil) then return 0 end
        local stack = item.components.stackable
        local input = self:GetItemInSlot(1)
        local room = input and input.components.stackable:RoomLeft() or (stack.originalmaxsize or stack.maxsize)
        return math.max(0, math.min(room, maxcount or stack:StackSize()))
    end
    -- Vanilla permits splitting some locked stacks. Restrict both withdrawal paths.
    for _, method in ipairs({ "TakeActiveItemFromAllOfSlot", "TakeActiveItemFromHalfOfSlot", "TakeActiveItemFromCountOfSlot" }) do
        local take = container[method]
        container[method] = function(self, slot, ...)
            if slot == 2 then return take(self, slot, ...) end
        end
    end
    local function changed()
        if not (inst.kei_electrobank_converting or inst.kei_electrobank_loading or inst.kei_charger_transferring) then
            refresh(inst)
        end
    end
    for _, method in ipairs({ "MoveItemFromAllOfSlot", "MoveItemFromHalfOfSlot", "MoveItemFromCountOfSlot" }) do
        local move = container[method]
        container[method] = function(self, slot, ...)
            if slot == 2 then
                -- Allow a failed transfer to put the remainder back in the output.
                inst.kei_charger_transferring = true
                move(self, slot, ...)
                inst.kei_charger_transferring = nil
                changed()
            end
        end
    end
    local function lockInput(item, locked)
        item.components.inventoryitem.islockedinslot = locked
        local edible = item.components.edible
        if locked then
            item:AddTag("nocrafting")
            if edible then item:RemoveTag("edible_" .. edible.foodtype) end
        else
            item:RemoveTag("nocrafting")
            if edible then item:AddTag("edible_" .. edible.foodtype) end
        end
    end
    inst:ListenForEvent("itemget", function(_, data)
        inst:ListenForEvent("stacksizechange", changed, data.item)
        if data.slot == 1 then lockInput(data.item, true) end
        changed()
    end)
    inst:ListenForEvent("itemlose", function(_, data)
        inst:RemoveEventCallback("stacksizechange", changed, data.prev_item)
        if data.slot == 1 then lockInput(data.prev_item, false) end
        changed()
    end)
end

return BatterySlots
