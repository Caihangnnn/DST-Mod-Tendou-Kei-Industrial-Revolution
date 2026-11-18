local PilotEquipment = {}

function PilotEquipment.Equip(controller, player)
    local inventory = player.components.inventory
    local hand = inventory:GetEquippedItem(EQUIPSLOTS.HANDS)
    if inventory:IsHeavyLifting() then return false end

    if hand ~= controller then
        -- 虚拟手持物由协议系统卸下和恢复。拿出控制器不能迫使玩家丢下其他物品。
        local previous = hand
        if hand ~= nil and hand:HasTag("kei_virtual_hand_equipment") then
            previous = nil
        elseif hand ~= nil and not hand.components.inventoryitem.cangoincontainer then
            return false
        end
        -- 用控制器腾出的格子收好原物品，避免吹箭等手持物并入其他堆叠。
        local old_slot, old_container
        if previous ~= nil then
            old_slot, old_container = previous.prevslot, previous.prevcontainer
            previous.prevslot, previous.prevcontainer = inventory:GetItemSlot(controller), nil
        end
        if not inventory:Equip(controller, nil, true) then
            if previous ~= nil then
                previous.prevslot, previous.prevcontainer = old_slot, old_container
            end
            return false
        end
        controller._kei_pilot_equipment = { previous = previous }
    else
        controller._kei_pilot_equipment = controller._kei_pilot_equipment or {}
    end
    return true
end

function PilotEquipment.Return(controller, player, stow_if_held)
    local swap = controller._kei_pilot_equipment or (stow_if_held and {})
    local inventory = player.components.inventory
    if not swap or inventory:GetEquippedItem(EQUIPSLOTS.HANDS) ~= controller then return end
    controller._kei_pilot_equipment = nil

    local previous = swap.previous
    local has_room = inventory:GetNextAvailableSlot(controller) ~= nil
    local cursor_free = inventory:GetActiveItem() == nil
    if previous ~= nil and previous:IsValid()
        and previous.components.inventoryitem:GetGrandOwner() == player
        and not player.components.health:IsDead() then
        local stack = previous.components.stackable
        local frees_slot = inventory:GetItemSlot(previous) ~= nil
            and (stack == nil or not stack:IsStack() or previous.components.equippable.equipstack)
        local to_cursor = not has_room and not frees_slot
        if (not to_cursor or cursor_free or inventory:GetActiveItem() == previous)
            and inventory:Equip(previous, to_cursor, true) then
            return
        end
    end

    if has_room then
        inventory:GiveItem(controller)
    elseif cursor_free then
        inventory:Unequip(EQUIPSLOTS.HANDS)
        inventory:GiveActiveItem(controller)
    else
        -- 驾驶期间新拾取的物品可能填满空位。等有位置再收起，避免把控制器丢在地上。
        controller._kei_pilot_equipment = swap
        if not swap.waiting then
            swap.waiting = true
            controller:DoTaskInTime(1, function(inst)
                swap.waiting = nil
                if inst._kei_pilot_equipment == swap and player:IsValid() and not inst._kei_pilot_active_net:value() then
                    PilotEquipment.Return(inst, player)
                end
            end)
        end
    end
end

-- 无人机不会跨存档保留，随控制器记录原手持物在这次快照里的位置。
function PilotEquipment.OnSave(controller)
    local swap = controller._kei_pilot_equipment
    if swap == nil then return end
    local saved = {}
    local item = swap.previous
    local owner = controller.components.inventoryitem.owner
    if owner ~= nil and item ~= nil and item:IsValid() then
        local inventory = owner.components.inventory
        saved.slot = inventory:GetItemSlot(item)
        if saved.slot == nil then
            local backpack = inventory:GetOverflowContainer()
            saved.backpack = backpack ~= nil and backpack:GetItemSlot(item) or nil
            saved.cursor = inventory:GetActiveItem() == item or nil
        end
        saved.prefab = item.prefab
    end
    return saved
end

function PilotEquipment.OnLoad(controller, saved)
    local owner = controller.components.inventoryitem.owner
    local inventory = owner ~= nil and owner.components.inventory or nil
    if inventory == nil or inventory:GetEquippedItem(EQUIPSLOTS.HANDS) ~= controller
        or controller._kei_pilot_active_net:value() then return end
    if saved == nil then
        -- 老存档可能还拿着上一次开轮盘时装备的控制器。
        PilotEquipment.Return(controller, owner, true)
        return
    end

    local previous
    if saved.slot ~= nil then
        previous = inventory:GetItemInSlot(saved.slot)
    elseif saved.backpack ~= nil then
        local backpack = inventory:GetOverflowContainer()
        previous = backpack ~= nil and backpack:GetItemInSlot(saved.backpack) or nil
    elseif saved.cursor then
        previous = inventory:GetActiveItem()
    end
    controller._kei_pilot_equipment = {}
    if previous ~= nil and previous.prefab == saved.prefab then
        controller._kei_pilot_equipment.previous = previous
    end
    PilotEquipment.Return(controller, owner)
end

return PilotEquipment
