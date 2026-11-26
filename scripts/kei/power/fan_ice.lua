-- 冰风扇（kei_fanice）的冰块/活鱼燃料、降温范围与供电工作逻辑。
local Power = require("kei/power/system")
local SetDeviceAnimation = nil

local FAN_RADIUS = 10
local FAN_ICE_PER_BLOCK_DURATION = 240

local function IsFanIceFish(item)
    if item == nil then
        return false
    end
    local name = item.prefab
    if name == "oceanfish_medium_8_inv"
        or name == "oceanfish_medium_8"
        or name == "oceanfish_small_8_inv"
        or name == "oceanfish_small_8"
    then
        return true
    end
    if item.HasTag ~= nil and (item:HasTag("ice_fish") or item:HasTag("icefish")) then
        return true
    end
    return false
end

local function IsFanIceBlock(item)
    return item ~= nil and item.prefab == "ice"
end

local function HasFanIceFish(inst)
    local container = inst ~= nil and inst.components ~= nil and inst.components.container or nil
    if container == nil then
        return false
    end
    return IsFanIceFish(container:GetItemInSlot(2))
end

local function HasFanIceBlock(inst)
    local container = inst ~= nil and inst.components ~= nil and inst.components.container or nil
    if container == nil then
        return false
    end
    return IsFanIceBlock(container:GetItemInSlot(1))
end

local function HasFanIceFuel(inst)
    return HasFanIceFish(inst) or HasFanIceBlock(inst)
end

local function ConsumeFanIceBlock(inst)
    local container = inst ~= nil and inst.components ~= nil and inst.components.container or nil
    if container == nil then
        return false
    end
    local item = container:GetItemInSlot(1)
    if IsFanIceBlock(item) then
        local removed = container:RemoveItem(item, false)
        if removed ~= nil then
            removed:Remove()
            return true
        end
    end
    return false
end

local function UpdateFanIcePowerDemand(inst)
    if inst == nil or not inst:IsValid() then
        return
    end
    local has_fuel = HasFanIceFuel(inst)
    inst.kei_power_consumption = has_fuel and (inst.kei_fan_power or 200) or 0
end

local function StopFanIceTask(inst)
    if inst.kei_fan_task ~= nil then
        inst.kei_fan_task:Cancel()
        inst.kei_fan_task = nil
    end
end

local FAN_NOTAGS = { "playerghost", "INLIMBO", "flight", "invisible" }
local FAN_FREEZETARGET_ONEOF_TAGS = { "heatrock", "freezable", "fire", "smolder", "inventoryitemtemperature" }

local SetFanIcePowered

local function StartFanIceTask(inst)
    StopFanIceTask(inst)
    inst.kei_fan_task = inst:DoPeriodicTask(1, function(entity)
        if not entity:IsValid() or not entity.kei_fan_working then
            StopFanIceTask(entity)
            return
        end

        if entity.components.temperatureoverrider ~= nil and TheWorld ~= nil and TheWorld.state ~= nil then
            entity.components.temperatureoverrider:SetTemperature(math.min(5, TheWorld.state.temperature))
        end

        local x, y, z = entity.Transform:GetWorldPosition()
        for _, v in ipairs(TheSim:FindEntities(x, 0, z, FAN_RADIUS, nil, FAN_NOTAGS, FAN_FREEZETARGET_ONEOF_TAGS)) do
            if v:IsValid() and not (v.components.health ~= nil and v.components.health:IsDead()) then
                if v.components.burnable ~= nil and v.components.fueled == nil then
                    v.components.burnable:Extinguish()
                end
                if v.components.inventoryitemtemperature ~= nil then
                    local ent_temp = GetEntityTemperature(v)
                    if ent_temp ~= nil and ent_temp > 5 then
                        SetEntityTemperature(v, math.max(5, ent_temp - 2))
                    end
                end
            end
        end

        if HasFanIceFish(entity) then
            return
        end

        if not HasFanIceBlock(entity) then
            entity.kei_fan_ice_time_left = 0
            UpdateFanIcePowerDemand(entity)
            Power.RefreshAll(0)
            if entity.SetFanIcePowered ~= nil then
                entity:SetFanIcePowered(false)
            end
            return
        end

        entity.kei_fan_ice_time_left = (entity.kei_fan_ice_time_left or FAN_ICE_PER_BLOCK_DURATION) - 1
        if entity.kei_fan_ice_time_left <= 0 then
            ConsumeFanIceBlock(entity)
            if HasFanIceBlock(entity) then
                entity.kei_fan_ice_time_left = FAN_ICE_PER_BLOCK_DURATION
            else
                entity.kei_fan_ice_time_left = 0
                UpdateFanIcePowerDemand(entity)
                Power.RefreshAll(0)
                if entity.SetFanIcePowered ~= nil then
                    entity:SetFanIcePowered(false)
                end
            end
        end
    end)
end

SetFanIcePowered = function(inst, powered)
    if inst == nil or not inst:IsValid() then
        return
    end

    local can_work = powered == true and HasFanIceFuel(inst)
    inst._kei_powered:set(can_work)

    if inst.kei_fan_working == can_work then
        return
    end
    inst.kei_fan_working = can_work

    SetDeviceAnimation(inst, can_work)

    if can_work then
        if inst.SoundEmitter ~= nil then
            inst.SoundEmitter:PlaySound("dontstarve/common/fan_twirl_LP", "fan_loop")
        end
        if inst.components.temperatureoverrider ~= nil then
            if TheWorld ~= nil and TheWorld.state ~= nil then
                inst.components.temperatureoverrider:SetTemperature(math.min(5, TheWorld.state.temperature))
            else
                inst.components.temperatureoverrider:SetTemperature(5)
            end
            inst.components.temperatureoverrider:Enable()
        end
        if inst.components.heater ~= nil then
            inst.components.heater:SetThermics(false, true)
            inst.components.heater.heat = 5
        end
        StartFanIceTask(inst)
    else
        if inst.SoundEmitter ~= nil then
            inst.SoundEmitter:KillSound("fan_loop")
        end
        if inst.components.temperatureoverrider ~= nil then
            inst.components.temperatureoverrider:Disable()
        end
        if inst.components.heater ~= nil then
            inst.components.heater:SetThermics(false, false)
            inst.components.heater.heat = 0
        end
        StopFanIceTask(inst)
    end
end

local function ReevaluateFanIceWorkState(inst)
    if inst == nil or not inst:IsValid() then
        return
    end
    local has_fuel = HasFanIceFuel(inst)
    local is_circuit_powered = inst._kei_powered ~= nil and inst._kei_powered:value() == true
    if not has_fuel and inst.kei_fan_working then
        SetFanIcePowered(inst, false)
    elseif has_fuel and is_circuit_powered and not inst.kei_fan_working then
        SetFanIcePowered(inst, true)
    end
end

local function OnFanIceItemChanged(inst)
    if inst == nil or not inst:IsValid() then
        return
    end
    UpdateFanIcePowerDemand(inst)
    if not HasFanIceFish(inst) and HasFanIceBlock(inst) and (inst.kei_fan_ice_time_left == nil or inst.kei_fan_ice_time_left <= 0) then
        inst.kei_fan_ice_time_left = FAN_ICE_PER_BLOCK_DURATION
    end
    Power.RefreshAll(0)
    ReevaluateFanIceWorkState(inst)
end


return {
    FAN_ICE_PER_BLOCK_DURATION = FAN_ICE_PER_BLOCK_DURATION,
    SetDeviceAnimationFn = function(fn) SetDeviceAnimation = fn end,
    HasFanIceBlock = HasFanIceBlock,
    HasFanIceFuel = HasFanIceFuel,
    UpdateFanIcePowerDemand = UpdateFanIcePowerDemand,
    StopFanIceTask = StopFanIceTask,
    SetFanIcePowered = SetFanIcePowered,
    OnFanIceItemChanged = OnFanIceItemChanged,
}