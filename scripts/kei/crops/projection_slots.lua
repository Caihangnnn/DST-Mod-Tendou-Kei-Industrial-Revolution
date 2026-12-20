local Plants = require("kei/crops/projection_plants")
local Slots = { OUTPUTS = 6, MAX_PLANTS = 40 }

function Slots.ItemTest(container, item, slot)
    if not item then return false end
    if container._restoring or slot and slot > 1 then
        return container._restoring == true or container._output == item
            or (container._returning == slot and slot > 1)
    end
    if container.inst._projection_count:value() > 0 or not Plants.Get(item.prefab) then return false end
    local stack = item.replica.stackable
    if not stack then return true end
    if stack:IsOverStacked() or stack:StackSize() > Slots.MAX_PLANTS then return false end
    local input = container:GetItemInSlot(1)
    local current = input and input.replica.stackable
    return not current or not current:CanStackWith(item)
        or current:StackSize() + stack:StackSize() <= Slots.MAX_PLANTS
end

local function NotSplittable() return false end

function Slots.Lock(item)
    local stack = item.components.stackable
    item.components.inventoryitem.islockedinslot = true
    item._projection_nocrafting = item:HasTag("nocrafting")
    item:AddTag("nocrafting")
    if stack then
        -- A locked stack is still eligible for single-item drops in Inventory:DropItem.
        item._projection_isstack = rawget(stack, "IsStack")
        stack.IsStack = NotSplittable
    end
end

function Slots.Unlock(item)
    item.components.inventoryitem.islockedinslot = false
    if not item._projection_nocrafting then item:RemoveTag("nocrafting") end
    if item.components.stackable then item.components.stackable.IsStack = item._projection_isstack end
    item._projection_isstack, item._projection_nocrafting = nil, nil
end

local function FindOutput(container, product)
    local empty
    for slot = 2, container:GetNumSlots() do
        local stored = container:GetItemInSlot(slot)
        if not stored then
            empty = empty or slot
        elseif stored.prefab == product and stored.components.stackable and not stored.skinname then
            return slot
        end
    end
    return empty
end

-- Remove each delivered entry from the pending harvest. A full tray, save or
-- failed transfer cannot roll a second bonus or duplicate the delivered part.
function Slots.Store(container, pending)
    for name, count in pairs(pending) do
        while count > 0 and Prefabs[name] do
            local slot = FindOutput(container, name)
            if not slot then break end
            local item = SpawnPrefab(name)
            if not item then break end
            local stack = item.components.stackable
            if stack then stack:SetStackSize(count) end
            container._output = item
            local stored = container:GiveItem(item, slot, nil, false)
            container._output = nil
            if not stored then
                item:Remove()
                break
            end
            count = stack and 0 or count - 1
            pending[name] = count > 0 and count or nil
        end
    end
    return not next(pending)
end

function Slots.SetUp(inst)
    local container = inst.components.container
    container:WidgetSetup("kei_plant_projector")
    container:EnableInfiniteStackSize(true)
    local load = container.OnLoad
    function container:OnLoad(...)
        self._restoring = true
        load(self, ...)
        self._restoring = nil
    end
    function container:CanAcceptCount(item, maxcount)
        if not self:CanTakeItemInSlot(item) then return 0 end
        local stack, input = item.components.stackable, self:GetItemInSlot(1)
        local count = maxcount or (stack and stack:StackSize() or 1)
        if not input then return math.min(count, stack and stack.maxsize or 1, Slots.MAX_PLANTS) end
        local current = input.components.stackable
        if not current or not current:CanStackWith(item) then return 0 end
        return math.min(count, current:RoomLeft(), Slots.MAX_PLANTS - current:StackSize())
    end

    -- Vanilla half/count withdrawals can call Stackable:Get without RemoveItem.
    for _, method in ipairs({
        "TakeActiveItemFromAllOfSlot", "TakeActiveItemFromHalfOfSlot", "TakeActiveItemFromCountOfSlot",
        "MoveItemFromAllOfSlot", "MoveItemFromHalfOfSlot", "MoveItemFromCountOfSlot",
    }) do
        local original = container[method]
        container[method] = function(self, slot, ...)
            if slot == 1 and inst._projection_count:value() > 0 then return end
            self._returning = slot -- give back a failed transfer to its original slot
            original(self, slot, ...)
            self._returning = nil
        end
    end
    local remove = container.RemoveItem_Internal
    function container:RemoveItem_Internal(item, slot, ...)
        if slot ~= 1 or inst._projection_count:value() == 0 then
            return remove(self, item, slot, ...)
        end
    end
    local consume = container.ConsumeByName
    function container:ConsumeByName(name, ...)
        local input = self:GetItemInSlot(1)
        if inst._projection_count:value() == 0 or not input or input.prefab ~= name then
            return consume(self, name, ...)
        end
    end

    -- Perishable:Perish replaces an item by calling GiveItem after its removal.
    -- Allow just that replacement and merge rot into the existing output stack.
    local function OnPerished(item)
        container._replacement = item.components.perishable.onperishreplacement
        container._replace_slot = container:GetItemSlot(item)
    end
    local give = container.GiveItem
    function container:GiveItem(item, slot, ...)
        if item and slot and slot == self._replace_slot and item.prefab == self._replacement then
            self._replacement, self._replace_slot = nil, nil
            self._output = item
            local ok = give(self, item, FindOutput(self, item.prefab) or slot, ...)
            self._output = nil
            return ok
        end
        return give(self, item, slot, ...)
    end
    inst:ListenForEvent("itemget", function(_, data)
        if data.slot == 1 then
            local stack = data.item.components.stackable
            if stack then stack:SetIgnoreMaxSize(false) end
        elseif data.item.components.perishable then
            inst:ListenForEvent("perished", OnPerished, data.item)
        end
    end)
    inst:ListenForEvent("itemlose", function(_, data)
        if data.slot ~= 1 then
            inst:RemoveEventCallback("perished", OnPerished, data.prev_item)
            local projector = inst.components.kei_plantprojector
            if projector and projector.pending then
                inst:DoTaskInTime(0, function() projector:Collect() end)
            end
        end
    end)
end

return Slots
