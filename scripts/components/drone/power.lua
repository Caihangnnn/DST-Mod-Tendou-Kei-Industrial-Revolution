-- 旋翼调查仪控制器的电量组件。

local RotorUpgrades = require("kei/drone/upgrades")
local TargetLock = require("kei/drone/target_lock")

local KeiRotorPower = Class(function(self, inst)
    self.inst = inst
    self.base_max_power = TUNING.KEI_ROTOR_CONTROLLER_MAX_POWER or 240
    self.max_power = self.base_max_power
    self.power = self.max_power
    self.skill_drain_rate = 0
    self.follow_drain_rate = 0
    self.task = nil

    self:SyncPerishable()
    self:Start()
end)

local function GetOwner(inst)
    if inst ~= nil and inst._kei_controller_owner ~= nil
        and inst._kei_controller_owner:IsValid()
    then
        return inst._kei_controller_owner
    end

    local inventoryitem = inst ~= nil
        and inst.components ~= nil
        and inst.components.inventoryitem
        or nil
    return inventoryitem ~= nil and inventoryitem.owner
        or nil
end

local function SyncOwnerPower(self)
    local owner = GetOwner(self.inst)
    if owner ~= nil and owner.userid ~= nil then
        owner._kei_rotor_controller_power = self.power
    end
end

function KeiRotorPower:IsEquipped()
    local owner = GetOwner(self.inst)
    if owner == nil then
        return false
    end

    if owner.components ~= nil and owner.components.inventory ~= nil then
        return owner.components.inventory:GetEquippedItem(EQUIPSLOTS.HANDS) == self.inst
    end

    return self.inst.components ~= nil
        and self.inst.components.equippable ~= nil
        and self.inst.components.equippable:IsEquipped()
end

function KeiRotorPower:SyncPerishable()
    local perishable = self.inst.components ~= nil and self.inst.components.perishable or nil
    if perishable ~= nil then
        perishable:SetPercent(self:GetPercent())
    end
end

function KeiRotorPower:GetPower()
    return self.power
end

function KeiRotorPower:GetMaxPower()
    return self.max_power
end

-- OnLoad can run before the owner's rotor upgrades have been restored. Keep
-- the serialized value separately so a refresh against the base capacity
-- cannot permanently truncate a battery-expanded controller.
function KeiRotorPower:GetLoadedPower()
    return self._loaded_power
end

function KeiRotorPower:ClearLoadedPower()
    self._loaded_power = nil
end

function KeiRotorPower:GetPercent()
    return self.max_power > 0 and self.power / self.max_power or 0
end

function KeiRotorPower:SetPower(value)
    value = tonumber(value) or 0
    self.power = math.max(0, math.min(self.max_power, value))
    self:SyncPerishable()
    SyncOwnerPower(self)
end

function KeiRotorPower:RefreshMaxPower(owner)
    owner = owner or GetOwner(self.inst)
    local desired = RotorUpgrades.GetControllerMaxPower(owner)
    if desired == self.max_power then
        return
    end

    self.max_power = desired
    local perishable = self.inst.components ~= nil and self.inst.components.perishable or nil
    if perishable ~= nil and perishable.SetPerishTime ~= nil then
        perishable:SetPerishTime(desired)
    end
    -- Capacity changes must not refill an existing controller.
    self:SetPower(self.power)
end

function KeiRotorPower:Recharge(amount)
    amount = tonumber(amount) or self.max_power
    self:SetPower(self.power + amount)
end

function KeiRotorPower:SetSkillDrain(rate)
    self.skill_drain_rate = math.max(0, tonumber(rate) or 0)
end

function KeiRotorPower:GetSkillDrain()
    return self.skill_drain_rate or 0
end

function KeiRotorPower:SetFollowDrain(rate)
    self.follow_drain_rate = math.max(0, tonumber(rate) or 0)
end

function KeiRotorPower:GetFollowDrain()
    return self.follow_drain_rate or 0
end

function KeiRotorPower:HasPower(amount)
    return self.power >= math.max(0, tonumber(amount) or 0)
end

function KeiRotorPower:Consume(amount)
    amount = math.max(0, tonumber(amount) or 0)
    if not self:HasPower(amount) then
        return false
    end

    self:SetPower(self.power - amount)
    return true
end

function KeiRotorPower:Update(dt)
    dt = tonumber(dt) or 0
    if dt <= 0 then
        return
    end

    local owner = GetOwner(self.inst)
    if self._loaded_power ~= nil then
        -- The controller may tick before the owner and its upgrade levels are
        -- restored. Let the binding path apply the serialized value first so
        -- this tick cannot clamp it to the base capacity.
        if owner ~= nil and self.inst.SetControllerOwner ~= nil then
            self.inst:SetControllerOwner(owner)
        end
        if self._loaded_power ~= nil then
            return
        end
    end
    self:RefreshMaxPower(owner)
    local drone = self.inst.linked_drone
    local locked = false
    local delta = TUNING.KEI_ROTOR_CONTROLLER_REGEN_RATE or 1
    if drone ~= nil and drone:IsValid() then
        local pilot = drone._kei_drone_pilot
        local beam = self.inst.components["drone/beam"]
        local route = drone.components.mapdeliverable
        locked = drone._kei_target_lock ~= nil and drone._kei_target_lock.target ~= nil
        if pilot ~= nil or drone._kei_rotor_follow_owner ~= nil or locked
            or (beam ~= nil and beam.beam_name ~= nil) or (route ~= nil and route:IsDelivering()) then
            delta = -self.skill_drain_rate
            if RotorUpgrades.GetLevel(pilot or owner, "power_reduction") == 0 then
                local movement_drain = locked and TUNING.KEI_ROTOR_TARGET_LOCK_DRAIN_RATE or self.follow_drain_rate
                delta = delta - movement_drain
                if pilot ~= nil then
                    delta = delta - (TUNING.KEI_ROTOR_CONTROLLER_DRAIN_RATE or 1)
                end
            end
        end
    end
    self:SetPower(self.power + delta * dt)

    if self.power <= 0 then
        if locked then
            TargetLock.Clear(drone, true)
        end
        if self.inst.components ~= nil
            and self.inst.components["drone/beam"] ~= nil
        then
            self.inst.components["drone/beam"]:Stop()
        end

        local owner = GetOwner(self.inst)
        if owner ~= nil and self.inst.StopDroneFollow ~= nil then
            self.inst:StopDroneFollow(owner)
        end
        if owner ~= nil and self:IsEquipped() then
            self.inst:StopPilotForOwner(owner)
            self.inst:ReturnPilotEquipment(owner, true)
        end
    end
end

function KeiRotorPower:Start()
    if self.task == nil then
        self.task = self.inst:DoPeriodicTask(1, function()
            self:Update(1)
        end)
    end
end

function KeiRotorPower:Stop()
    if self.task ~= nil then
        self.task:Cancel()
        self.task = nil
    end
end

function KeiRotorPower:LongUpdate(dt)
    self:Update(dt)
end

function KeiRotorPower:OnSave()
    return {
        power = self.power,
    }
end

function KeiRotorPower:OnLoad(data)
    local power = type(data) == "table" and data.power or nil
    if power ~= nil then
        power = math.max(0, tonumber(power) or 0)
        self._loaded_power = power
        -- Keep the live value useful while the controller is waiting to be
        -- associated with its owner, but do not clamp it to the initial
        -- capacity yet. SetControllerOwner will apply the value after the
        -- owner's upgrade levels are available.
        self.power = power
        self:SyncPerishable()
    end
end

function KeiRotorPower:OnRemoveEntity()
    self:Stop()
end

return KeiRotorPower
