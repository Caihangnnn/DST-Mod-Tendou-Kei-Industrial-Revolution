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

    inst:ListenForEvent("itemget", function() self:QueueEvaluate() end)
    inst:ListenForEvent("itemlose", function() self:QueueEvaluate() end)

    self:QueueEvaluate()
end)

function SeedAnalyzer:GetDuration()
    return TUNING.KEI_GENETIC_ANALYSIS_DURATION or self.duration or 10
end

function SeedAnalyzer:CanAnalyze()
    local container = self.inst.components.container
    if container == nil then
        return false
    end
    -- Rule: slot 1 must have an unanalyzed mutant seed
    local item1 = container:GetItemInSlot(1)
    if item1 == nil or not Mutations.IsSeed(item1)
        or Mutations.GetMask(item1) == 0
        or Mutations.IsIdentified(item1)
    then
        return false
    end
    -- Rule: slot 2 can receive output if empty or if it can stack with the analyzed seed
    local item2 = container:GetItemInSlot(2)
    if item2 ~= nil then
        if item2.prefab ~= item1.prefab
            or item2.components.stackable == nil
            or item2.components.stackable:IsFull()
            or Mutations.GetMask(item2) ~= Mutations.GetMask(item1)
            or not Mutations.IsIdentified(item2)
        then
            return false
        end
    end
    return true
end

function SeedAnalyzer:IsPowered()
    return self.inst.is_powered == true
        or (self.inst._kei_powered ~= nil and self.inst._kei_powered:value() == true)
end

function SeedAnalyzer:UpdatePowerDemand()
    local demand = (self.working or self:CanAnalyze()) and self.power_demand or 0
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
        if not self:CanAnalyze() then
            self:StopWorking()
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
        if self:CanAnalyze() then
            if self:IsPowered() then
                self:StartWorking()
            end
        end
    end
end

function SeedAnalyzer:OnPowerStateChanged(powered)
    if not powered and self.working then self:Pause() end
    self:QueueEvaluate()
end

function SeedAnalyzer:StartWorking()
    if self.working then
        return
    end

    local container = self.inst.components.container
    if container ~= nil and container:IsOpen() then
        container:Close()
    end
    if container ~= nil then
        container.canbeopened = false
    end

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
    self.task = nil
    self.working = false
    self.paused = false
    self.remaining = nil
    self.deadline = nil

    local container = self.inst.components.container
    local item1 = container ~= nil and container:GetItemInSlot(1) or nil
    if item1 ~= nil then
        local seed
        if item1.components.stackable ~= nil and item1.components.stackable:IsStack() then
            seed = item1.components.stackable:Get(1)
        else
            seed = container:RemoveItemBySlot(1)
        end
        if seed ~= nil then
            if seed.components.kei_cropmutation ~= nil then
                seed.components.kei_cropmutation:Identify()
            end
            self.inst._kei_inserting_output = true
            local success = container:GiveItem(seed, 2, nil, false)
            self.inst._kei_inserting_output = nil
            if not success and seed:IsValid() then
                local x, y, z = self.inst.Transform:GetWorldPosition()
                seed.Transform:SetPosition(x, y, z)
                if seed.components.inventoryitem ~= nil then
                    seed.components.inventoryitem:OnDropped(true, 0.5)
                end
            end
        end
    end

    -- Continue analyzing the next seed in slot 1 if conditions are still met
    if self:CanAnalyze() and self:IsPowered() then
        self.duration = self:GetDuration()
        self.remaining = self.duration
        self.deadline = GetTime() + self.remaining
        if self.task ~= nil then
            self.task:Cancel()
        end
        self.task = self.inst:DoTaskInTime(self.remaining, function()
            self.task = nil
            self:Complete()
        end)
        self:UpdatePowerDemand()
        return
    end

    self.task = nil
    self.working = false
    self.paused = false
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
        if container ~= nil then
            container.canbeopened = true
        end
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

    local container = self.inst.components.container
    if container ~= nil then
        container.canbeopened = true
    end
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
    if self.working then
        data.working = true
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
        if self.inst.components.container ~= nil then
            self.inst.components.container.canbeopened = false
        end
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
