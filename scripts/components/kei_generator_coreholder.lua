local Cores = require("kei/power/generator_cores")

-- 一枚普通宝石可供两天的基础燃料量，只有实际充能才扣除。
local CAPACITY = TUNING.TOTAL_DAY_TIME * 2
local CoreHolder = Class(function(self, inst)
    self.inst = inst
    self.charge = 0
end)

function CoreHolder:Refresh()
    self.inst._kei_core_id:set(Cores.GetID(self.name))
    self.inst:RefreshKeiGenerator()
end

function CoreHolder:GetPercent()
    return self.charge / CAPACITY
end

function CoreHolder:Insert(item)
    if self.name ~= nil or not Cores.IsInsertable(item.prefab) then return false end
    self.name = item.prefab
    self.charge = CAPACITY
    if Cores.IsPermanent(self.name) then
        self.item = item
        item.components.inventoryitem:OnPutInInventory(self.inst)
    else
        item:Remove()
    end
    self:Refresh()
    return true
end

function CoreHolder:Consume(amount)
    if amount <= 0 or self.name == nil or Cores.IsPermanent(self.name) then return end
    self.charge = math.max(0, self.charge - amount)
    if self.charge == 0 then self.name = nil end
    self:Refresh()
end

function CoreHolder:TransferTo(other)
    other.name, other.charge, other.item = self.name, self.charge, self.item
    self.name, self.charge, self.item = nil, 0, nil
    if other.item ~= nil then
        other.item.components.inventoryitem:OnPutInInventory(other.inst)
    end
    other:Refresh()
end

function CoreHolder:Release(receiver)
    local item = self.item
    if item == nil or not item:IsValid() then return false end
    self.item, self.name, self.charge = nil, nil, 0
    if receiver ~= nil and receiver.components.inventory ~= nil then
        item.components.inventoryitem:OnRemoved()
        receiver.components.inventory:GiveItem(item, nil, self.inst:GetPosition())
    else
        item.components.inventoryitem:OnDropped()
    end
    return true
end

function CoreHolder:OnSave()
    if self.name == nil then return end
    if self.item ~= nil then
        local record, refs = self.item:GetSaveRecord()
        return { item = record }, refs
    end
    return { gem = self.name, charge = self.charge }
end

function CoreHolder:OnLoad(data, newents)
    if data.item ~= nil then
        local item = SpawnSaveRecord(data.item, newents)
        if item ~= nil then self:Insert(item) end
    elseif Cores.IsInsertable(data.gem) and data.charge ~= nil and data.charge > 0 then
        self.name = data.gem
        self.charge = math.min(CAPACITY, data.charge)
        self:Refresh()
    end
end

CoreHolder.OnRemoveEntity = CoreHolder.Release

return CoreHolder
