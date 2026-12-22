local OutputSlot = {}

function OutputSlot.ItemTest(product)
    return function(container, item, slot)
        return slot == 1 and item.prefab == product and container.kei_storing_output == true
    end
end

function OutputSlot.SetUp(inst, widget, bounded)
    inst:AddComponent("container")
    local container = inst.components.container
    container:WidgetSetup(widget)
    if not bounded then container:EnableInfiniteStackSize(true) end
    container.CanAcceptCount = function() return 0 end

    OutputSlot.AllowInternalWrites(container)
end

function OutputSlot.AllowInternalWrites(container)
    -- Loading restores items via GiveItem. A failed outgoing transfer also gives
    -- its remainder back to the source slot. Both are internal writes.
    for _, method in ipairs({ "OnLoad", "MoveItemFromAllOfSlot", "MoveItemFromHalfOfSlot", "MoveItemFromCountOfSlot" }) do
        local original = container[method]
        container[method] = function(self, ...)
            local previous = self.kei_storing_output
            self.kei_storing_output = true
            original(self, ...)
            self.kei_storing_output = previous
        end
    end
end

function OutputSlot.Store(inst, product, count)
    local container = inst.components.container
    local item = container:GetItemInSlot(1)
    if item then
        local stack = item.components.stackable
        stack:SetStackSize(stack:StackSize() + count)
        return true
    end
    item = SpawnPrefab(product)
    if not item then return false end
    item.components.stackable:SetStackSize(count)
    container.kei_storing_output = true
    local stored = container:GiveItem(item, 1, nil, false)
    container.kei_storing_output = nil
    if not stored then item:Remove() end
    return stored
end

return OutputSlot
