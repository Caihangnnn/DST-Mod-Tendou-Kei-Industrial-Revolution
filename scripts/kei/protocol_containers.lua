-- Protocol containers belong to the player, but do not occupy main inventory slots.
local ProtocolContainers = {}

function ProtocolContainers.Get(owner, slot)
    if owner == nil then return nil end
    local slots = owner.components ~= nil and owner.components.kei_protocolslots or nil
    local container = slots ~= nil and slots.protocol_containers ~= nil and slots.protocol_containers[slot] or nil
    if container == nil then
        local ref = owner._kei_protocol_containers ~= nil and owner._kei_protocol_containers[slot] or nil
        container = ref ~= nil and ref:value() or nil
    end
    return container ~= nil and container:IsValid() and container or nil
end

function ProtocolContainers.Set(slots, slot, container)
    slots.protocol_containers[slot] = container
    if container ~= nil then
        -- Saved by kei_protocolslots. Keeping a second world save would duplicate CDs.
        container.persists = false
        container.kei_protocol_slot_index = slot
        local inventoryitem = container.components.inventoryitem
        if inventoryitem.owner ~= slots.inst then
            inventoryitem:OnPutInInventory(slots.inst)
        end
        if container._kei_private_owner_cleanup == nil then
            container._kei_private_owner_cleanup = function(item)
                local item_inventory = item.components.inventoryitem
                if item_inventory.owner ~= nil then
                    item_inventory:OnRemoved()
                end
            end
            container:ListenForEvent("onremove", container._kei_private_owner_cleanup)
        end
    end
    local ref = slots.inst._kei_protocol_containers ~= nil and slots.inst._kei_protocol_containers[slot] or nil
    if ref ~= nil and ref:value() ~= container then
        ref:set(container)
    end
end

function ProtocolContainers.Remove(slots, slot)
    local container = slots.protocol_containers[slot]
    ProtocolContainers.Set(slots, slot, nil)
    if container ~= nil and container:IsValid() then
        container.components.container:Close()
        -- Detach before Remove so inventoryitem does not search the player's
        -- unrelated main inventory/overflow for this private item.
        container.components.inventoryitem:OnRemoved()
        container:Remove()
    end
end

function ProtocolContainers.Restore(slots, records, newents)
    if records == nil then return end
    slots._protocol_containers_loaded = true
    for slot = 1, TUNING.KEI_PROTOCOL_SLOT_HARD_MAX or 7 do
        local record = records[slot]
        if record ~= nil and record.prefab == "kei_protocol_container" then
            local container = SpawnSaveRecord(record, newents)
            if container ~= nil then
                ProtocolContainers.Remove(slots, slot)
                ProtocolContainers.Set(slots, slot, container)
            end
        end
    end
end

function ProtocolContainers.Save(slots)
    local records, references = {}, {}
    for slot, container in pairs(slots.protocol_containers) do
        if container:IsValid() then
            local record, refs = container:GetSaveRecord()
            records[slot] = record
            for _, ref in ipairs(refs or {}) do
                references[#references + 1] = ref
            end
        end
    end
    return records, references
end

return ProtocolContainers
