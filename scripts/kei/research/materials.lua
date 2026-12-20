local Alice = require("kei/mini_alice")
local Materials = {}

function Materials.Describe(cost)
    local parts = {}
    for prefab, count in pairs(cost) do
        table.insert(parts, string.format("%s ×%d", STRINGS.NAMES[prefab:upper()] or prefab, count))
    end
    table.sort(parts)
    return table.concat(parts, "、")
end

local function Quantity(item)
    local stack = item.components.stackable
    return stack and stack:StackSize() or 1
end

-- Plan the entire bill before splitting any stack. Closed Alice pages remain
-- available, while pages above the player's unlock limit are never touched.
function Materials.Pay(player, def, use_disk)
    local cost = def.materials
    if use_disk then
        if not def.disk_cost then return false, "此研究没有磁盘替代价格。" end
        cost = { kei_data_disk = def.disk_cost }
    end
    if not cost or not next(cost) then
        return true
    end
    local bag = Alice.GetContainer(player)
    if not bag or bag.readonlycontainer then return false, "需要随身携带娇小爱丽丝。" end

    local missing, plan = {}, {}
    for name, amount in pairs(cost) do missing[name] = amount end
    for slot = 1, math.min(Alice.GetAccessibleSlotCount(player), bag:GetNumSlots()) do
        local item = bag:GetItemInSlot(slot)
        local needed = item and missing[item.prefab]
        if needed and not item.components.inventoryitem.islockedinslot and not item:HasTag("nocrafting") then
            local take = math.min(needed, Quantity(item))
            plan[#plan+1] = { slot = slot, item = item, count = take }
            missing[item.prefab] = needed > take and needed - take or nil
            if not next(missing) then break end
        end
    end
    if next(missing) then return false, "娇小爱丽丝缺少 " .. Materials.Describe(missing) end

    local held = {}
    for _, entry in ipairs(plan) do
        local item = bag:GetItemInSlot(entry.slot)
        local piece
        if item == entry.item and Quantity(item) >= entry.count then
            if Quantity(item) == entry.count then
                piece = bag:RemoveItemBySlot(entry.slot)
            else
                piece = item.components.stackable:Get(entry.count)
            end
        end
        if not piece then
            -- Item callbacks may have moved a later stack. Restore anything
            -- already reserved, even if its original slot became occupied.
            for index, reserved in ipairs(held) do
                if not bag:GiveItem(reserved, plan[index].slot, nil, false) then
                    player.components.inventory:GiveItem(reserved, nil, player:GetPosition())
                end
            end
            return false, "娇小爱丽丝里的物品已变动，请重试。"
        end
        held[#held+1] = piece
    end
    for _, item in ipairs(held) do item:Remove() end
    return true
end

return Materials
