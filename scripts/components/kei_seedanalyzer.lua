local Mutations = require("kei/crops/mutations")
local Power = require("kei/power/system")

local SeedAnalyzer = Class(function(self, inst)
    self.inst = inst
    self.duration = TUNING.KEI_GENETIC_ANALYSIS_DURATION or 10
    self.power_demand = 400
    self.working = false
    self.paused = false
    self.remaining = nil
    self.deadline = nil
    self.task = nil
    self.pst_task = nil
    self.evaluatetask = nil

    local function changed() self:QueueEvaluate() end
    inst:ListenForEvent("itemget", function(_, data)
        if data.slot > 4 then
            inst:ListenForEvent("stacksizechange", changed, data.item)
        end
        changed()
    end)
    inst:ListenForEvent("itemlose", function(_, data)
        if data.slot > 4 then
            inst:RemoveEventCallback("stacksizechange", changed, data.prev_item)
        elseif data.slot == self.input then
            self.input = nil
        end
        changed()
    end)
    self:QueueEvaluate()
end)

function SeedAnalyzer:GetDuration()
    return TUNING.KEI_GENETIC_ANALYSIS_DURATION or self.duration or 10
end

local function FindOutput(container, slot)
    local seed = container:GetItemInSlot(slot)
    if not Mutations.IsSeed(seed) or Mutations.IsIdentified(seed) then return end
    local mask = Mutations.GetMask(seed)
    if mask == 0 then return end

    local empty
    for i = 5, 8 do
        local result = container:GetItemInSlot(i)
        if not result then
            empty = empty or i
        elseif result.prefab == seed.prefab and result.skinname == seed.skinname
            and Mutations.GetMask(result) == mask
            and Mutations.IsIdentified(result) and result.components.stackable
            and not result.components.stackable:IsFull() then
            return i
        end
    end
    return empty
end

function SeedAnalyzer:FindInput()
    local container = self.inst.components.container
    if not container then return end
    for slot = 1, 4 do
        if FindOutput(container, slot) then return slot end
    end
end

function SeedAnalyzer:IsPowered()
    return self.inst.is_powered == true
        or (self.inst._kei_powered ~= nil and self.inst._kei_powered:value() == true)
end

function SeedAnalyzer:UpdatePowerDemand()
    local demand = (self.working or self:FindInput()) and self.power_demand or 0
    if self.inst.kei_power_consumption ~= demand then
        self.inst.kei_power_consumption = demand
        if TheWorld ~= nil and TheWorld.ismastersim then
            Power.RefreshAll(0)
        end
    end
end

function SeedAnalyzer:QueueEvaluate()
    if self.evaluatetask == nil then
        self.evaluatetask = self.inst:DoTaskInTime(0, function()
            self.evaluatetask = nil
            self:Evaluate()
        end)
    end
end

function SeedAnalyzer:Evaluate()
    self:UpdatePowerDemand()

    if self.working then
        if not self.input or not FindOutput(self.inst.components.container, self.input) then
            self:StopWorking()
            self:QueueEvaluate()
            return
        end
        if not self:IsPowered() then
            self:Pause()
            return
        elseif self.paused then
            self:Resume()
            return
        end
        if self.task == nil and not self.paused then
            self.duration = self:GetDuration()
            self.deadline = GetTime() + (self.remaining or self.duration)
            self.task = self.inst:DoTaskInTime(self.remaining or self.duration, function()
                self.task = nil
                self:Complete()
            end)
        end
    else
        if self.pst_task ~= nil then
            return
        end
        local input = self:FindInput()
        if input and self:IsPowered() then self:StartWorking(input) end
    end
end

function SeedAnalyzer:OnPowerStateChanged(powered)
    if not powered and self.working then self:Pause() end
    self:QueueEvaluate()
end

function SeedAnalyzer:StartWorking(input)
    if self.working then return end
    self.input = input
    self.working = true
    self.paused = false
    self.duration = self:GetDuration()
    self.remaining = self.remaining or self.duration
    self.deadline = GetTime() + self.remaining

    self.inst.AnimState:PlayAnimation("working_pre")
    self.inst.AnimState:PushAnimation("working_loop", true)

    if self.task ~= nil then
        self.task:Cancel()
    end
    self.task = self.inst:DoTaskInTime(self.remaining, function()
        self.task = nil
        self:Complete()
    end)
    self:UpdatePowerDemand()
end

function SeedAnalyzer:Pause()
    if not self.working or self.paused then
        return
    end
    self.paused = true
    if self.deadline ~= nil then
        self.remaining = math.max(0.1, self.deadline - GetTime())
    end
    if self.task ~= nil then
        self.task:Cancel()
        self.task = nil
    end
    self.inst.AnimState:Pause()
end

function SeedAnalyzer:Resume()
    if not self.working or not self.paused or not self:IsPowered() then
        return
    end
    self.paused = false
    self.inst.AnimState:Resume()
    self.duration = self:GetDuration()
    self.deadline = GetTime() + (self.remaining or self.duration)
    if self.task ~= nil then
        self.task:Cancel()
    end
    self.task = self.inst:DoTaskInTime(self.remaining or self.duration, function()
        self.task = nil
        self:Complete()
    end)
end

function SeedAnalyzer:Complete()
    if not self.working or self.paused then
        return
    end
    if not self:IsPowered() then
        self:Pause()
        return
    end
    -- LongUpdate can finish a cycle before its scheduled callback.
    if self.task then
        self.task:Cancel()
        self.task = nil
    end
    local container = self.inst.components.container
    local slot = self.input
    local output = slot and FindOutput(container, slot)
    if output then
        local item = container:GetItemInSlot(slot)
        local stack = item.components.stackable
        local seed = stack and stack:IsStack() and stack:Get(1) or container:RemoveItemBySlot(slot)
        if seed then
            seed.components.kei_cropmutation:Identify()
            container.kei_storing_output = true
            local success = container:GiveItem(seed, output, nil, false)
            container.kei_storing_output = nil
            if not success and seed:IsValid() then
                seed.Transform:SetPosition(self.inst.Transform:GetWorldPosition())
                seed.components.inventoryitem:OnDropped(true, 0.5)
            end
        end
    end

    self.input = self:FindInput()
    if self.input and self:IsPowered() then
        self.remaining = self:GetDuration()
        self:Evaluate()
        return
    end
    self.working = false
    self.remaining = nil
    self.deadline = nil
    self:UpdatePowerDemand()

    self.inst.AnimState:PlayAnimation("working_pst")
    self.inst.AnimState:PushAnimation("on", true)

    local pst_len = math.max(FRAMES, self.inst.AnimState:GetCurrentAnimationLength())
    if self.pst_task ~= nil then
        self.pst_task:Cancel()
    end
    self.pst_task = self.inst:DoTaskInTime(pst_len, function()
        self.pst_task = nil
        self:Evaluate()
    end)
end

function SeedAnalyzer:StopWorking()
    if self.task ~= nil then
        self.task:Cancel()
        self.task = nil
    end
    if self.pst_task ~= nil then
        self.pst_task:Cancel()
        self.pst_task = nil
    end
    self.working = false
    self.paused = false
    self.remaining = nil
    self.deadline = nil

    self.input = nil
    self.inst.AnimState:Resume()
    self.inst.AnimState:PlayAnimation("on", true)
    self:UpdatePowerDemand()
end

function SeedAnalyzer:LongUpdate(dt)
    while self.working and not self.paused and dt > 0 do
        self.duration = self:GetDuration()
        local rem = self.remaining or self.duration
        if dt >= rem then
            dt = dt - rem
            self.remaining = 0
            self:Complete()
        else
            self.remaining = rem - dt
            self.deadline = GetTime() + self.remaining
            if self.task ~= nil then
                self.task:Cancel()
                self.task = self.inst:DoTaskInTime(self.remaining, function()
                    self.task = nil
                    self:Complete()
                end)
            end
            break
        end
    end
end

function SeedAnalyzer:OnSave()
    local data = {}
    if self.working and self.input then
        data.working = true
        data.input = self.input
        local remaining = self.remaining
        if not self.paused and self.deadline ~= nil then
            remaining = math.max(0.1, self.deadline - GetTime())
        end
        data.remaining = remaining
        data.paused = self.paused == true
    end
    return data
end

function SeedAnalyzer:OnLoad(data)
    if data ~= nil and data.working then
        self.working = true
        self.duration = self:GetDuration()
        self.remaining = math.max(0.1, math.min(self.duration, data.remaining or self.duration))
        self.paused = data.paused == true
        self.input = data.input or 1
        self.inst.AnimState:PlayAnimation("working_loop", true)
        if self.paused then
            self.inst.AnimState:Pause()
        end
    end
    self:QueueEvaluate()
end

function SeedAnalyzer:OnRemoveFromEntity()
    self:StopWorking()
    if self.evaluatetask ~= nil then
        self.evaluatetask:Cancel()
        self.evaluatetask = nil
    end
end

return SeedAnalyzer
