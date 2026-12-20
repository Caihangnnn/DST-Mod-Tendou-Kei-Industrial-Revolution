local Plants = require("kei/crops/projection_plants")
local Slots = require("kei/crops/projection_slots")
local Power = require("kei/power/system")

local Projector = Class(function(self, inst)
    self.inst = inst
    self.onlost = function() self:Stop() end
end)

function Projector:Sync()
    local inst = self.inst
    local item = self.input
    -- A closed chest does not replicate its slots to bystanders. Replicate
    -- only the appearance and the actual deploy spacing, never a plant entity.
    local source = item and item.AnimState
    inst._projection_input:set(item and item.prefab or "")
    inst._projection_spacing:set(item and Plants.Spacing(item, self.def) or 0)
    inst._projection_bank:set(source and source:GetBankHash() or 0)
    inst._projection_build:set(source and source:GetBuild() or "")
    inst._projection_skin:set(source and source:GetSkinBuild() or "")
    inst._projection_count:set(item and self.count or 0)
    inst._projection_stage:set(self.stage or 0)
    inst._projection_full:set(self.pending ~= nil)
    -- Keep the requested load during an outage so the grid can resume it.
    local demand = item and not self.pending and inst.kei_power_rating or 0
    if inst.kei_power_consumption ~= demand then
        inst.kei_power_consumption = demand
        Power.RefreshAll(0)
    end
    if not TheNet:IsDedicated() then inst:PushEvent("keiprojectiondirty") end
end

function Projector:BeginCycle()
    if self.cycles and self.harvests >= self.cycles then self.harvests = 0 end
    local duration = Plants.Duration(self.def, self.harvests)
    if not duration then return self:Stop() end
    self.stage = 1
    self.interval = duration / 3
    self.remaining = self.interval
end

function Projector:Start(data)
    if self.input or self.pending then return false end
    local item = self.inst.components.container:GetItemInSlot(1)
    local def = item and Plants.Get(item.prefab)
    if not def then return false end
    local count = item.components.stackable and item.components.stackable:StackSize() or 1
    if count < 1 or count > Slots.MAX_PLANTS then return false end
    if data and (item.prefab ~= data.input or count ~= data.count) then return false end

    self.input, self.count, self.def = item, count, def
    Slots.Lock(item)
    self.inst:ListenForEvent("onremove", self.onlost, item)
    self.inst:ListenForEvent("stacksizechange", self.onlost, item)
    self.harvests = data and data.harvests or 0
    self.cycles = data and data.cycles or def.cycles and def.cycles()
    if data then
        self.stage, self.interval, self.remaining = data.stage, data.interval, data.remaining
        -- Ignore the winter pause flag from older saves. Only paid time matters.
        self.pending = data.pending
    else
        self:BeginCycle()
        if not self.input then return false end
    end
    self:Sync()
    return true
end

function Projector:Stop()
    if not self.input then return end
    self.inst:RemoveEventCallback("onremove", self.onlost, self.input)
    self.inst:RemoveEventCallback("stacksizechange", self.onlost, self.input)
    Slots.Unlock(self.input)
    self.input, self.def, self.stage, self.remaining = nil, nil, nil, nil
    self:Sync()
end

function Projector:Collect()
    if not self.pending then return end
    if Slots.Store(self.inst.components.container, self.pending) then
        self.pending = nil
        if self.input then self:BeginCycle() end
    end
    self:Sync()
end

-- Only the circuit advances growth. It splits paid time at each stage
-- boundary, including a harvest that fills the output tray mid-tick.
function Projector:Advance(dt)
    if not self.input or self.pending or not self.inst._kei_powered:value() then return end
    self.remaining = self.remaining - dt
    if self.remaining > 1e-8 then return end
    if self.stage < 3 then
        self.stage = self.stage + 1
        self.remaining = self.interval
        self:Sync()
    else
        self.harvests = self.harvests + 1
        self.pending = Plants.Harvest(self.def, self.count)
        self:Collect()
    end
end

function Projector:OnSave()
    if self.input then
        return {
            input = self.input.prefab, count = self.count, harvests = self.harvests,
            cycles = self.cycles, stage = self.stage, interval = self.interval,
            remaining = self.remaining, pending = self.pending,
        }
    elseif self.pending then
        return { pending = self.pending }
    end
end

-- Called from prefab.OnLoad, after all component loads (especially the container).
function Projector:Restore(data)
    if data then
        -- A world may be reopened without the mod that supplied the crop.
        for name in pairs(data.pending or {}) do
            if not Prefabs[name] then data.pending[name] = nil end
        end
        if not data.input or not self:Start(data) then self.pending = data.pending end
        self:Collect()
    end
end

return Projector
