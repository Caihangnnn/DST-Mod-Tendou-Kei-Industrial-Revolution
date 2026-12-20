local Ore = require("kei/ore/catalog")
local Power = require("kei/power/system")

-- Loose drops from the previous harvest may stay on the deck. Do not
-- materialise a radius-one boulder on top of a player or a solid obstacle.
local function TooClose(other, pt)
    -- Power and control cables run underneath the centre of the pad.
    if other:HasTag("kei_power_wire") then return false end
    if other.components.inventoryitem and not other:HasTag("heavy") then return false end
    local radius = math.max(.45, other:GetPhysicsRadius(0), other.deploy_smart_radius or 0)
    return other:GetDistanceSqToPoint(pt) < (1.1 + radius) ^ 2
end

local function IsClear(inst, pt, check_player)
    local map = TheWorld.Map
    return map:IsAboveGroundAtPoint(pt:Get()) and not map:IsGroundTargetBlocked(pt, 1)
        and map:IsAboveGroundAtPoint(pt.x - 1, 0, pt.z) and map:IsAboveGroundAtPoint(pt.x + 1, 0, pt.z)
        and map:IsAboveGroundAtPoint(pt.x, 0, pt.z - 1) and map:IsAboveGroundAtPoint(pt.x, 0, pt.z + 1)
        and map:IsDeployPointClear(pt, inst, 2, nil, TooClose, check_player)
end

local Reconstructor = Class(function(self, inst)
    self.inst = inst
    self.paused = false
    self.OnMined = function()
        self.output = nil
        self.remaining = TUNING.TOTAL_DAY_TIME
        -- Let the rock, its collision and its final mining callback finish first.
        self:ScheduleCheck(.5)
    end
end)

function Reconstructor:Status()
    if not self.sample then return "EMPTY" end
    if self.paused then return "PAUSED" end
    if self.output then return "READY" end
    if self.unavailable then return "UNAVAILABLE" end
    if self.blocked then return "BLOCKED" end
    if self.inst.kei_power_work_signal == false then return "SIGNAL" end
    return self.inst._kei_powered:value() and "RUNNING" or "NO_POWER"
end

function Reconstructor:Publish()
    local inst = self.inst
    local sample, state = self.sample or "", self:Status()
    local percent = self.output and 100 or self:Progress()
    if inst._ore_sample:value() == sample
        and inst._ore_state:value() == state and inst._ore_percent:value() == percent then return end
    inst._ore_sample:set(sample)
    inst._ore_state:set(state)
    inst._ore_percent:set(percent)
    if not TheNet:IsDedicated() then inst:PushEvent("keioredirty") end
end

function Reconstructor:Progress()
    if not self.remaining then return 0 end
    return math.clamp(math.floor(100 * (1 - self.remaining / TUNING.TOTAL_DAY_TIME) + 1e-8), 0, 100)
end

function Reconstructor:ScheduleCheck(delay)
    if self.check then self.check:Cancel() end
    self.check = self.inst:DoTaskInTime(delay, function()
        self.check = nil
        self:Refresh()
    end)
end

function Reconstructor:WatchOutput(rock)
    self.output = rock
    self.inst:ListenForEvent("onremove", self.OnMined, rock)
    if rock.prefab == "rock_ice" then
        -- A natural glacier leaves a renewable puddle. Retire only our spent
        -- puddle so the next glacier must be paid for by the machine.
        local function RetireIce(ice)
            if ice.stage == "empty" or ice.stage == "dryup" then ice:Remove() end
        end
        self.inst:ListenForEvent("workfinished", RetireIce, rock)
        rock:WatchWorldState("cycles", function(ice)
            ice:DoTaskInTime(0, RetireIce)
        end)
        rock:DoTaskInTime(0, RetireIce)
    end
end

function Reconstructor:Refresh()
    if self.check then self.check:Cancel(); self.check = nil end
    local inst = self.inst
    local def = Ore.Get(self.sample)
    self.unavailable = self.sample ~= nil and def == nil
    self.blocked = false
    local load = 0
    if def and not self.output and not self.paused then
        local pt = inst:GetPosition()
        self.blocked = not IsClear(inst, pt, self.remaining <= 0)
        if not self.blocked and self.remaining <= 0 then
            local rock = Ore.Create(def, pt)
            if rock then
                self:WatchOutput(rock)
                SpawnPrefab("kei_ore_scan_fx").Transform:SetPosition(pt:Get())
            else
                self.unavailable = true
            end
        end
        if not self.output and not self.unavailable then
            if not self.blocked then load = Ore.POWER end
            self:ScheduleCheck(2)
        end
    end
    if inst.kei_power_consumption ~= load then
        inst.kei_power_consumption = load
        Power.RefreshAll(0)
    end
    self:Publish()
end

function Reconstructor:Upload(id)
    if not Ore.Get(id) or self.output then return false end
    if self.sample ~= id then
        self.sample = id
        self.remaining = TUNING.TOTAL_DAY_TIME
    end
    self.paused = false
    self:Refresh()
    return true
end

function Reconstructor:SetPaused(paused)
    if not self.sample or self.paused == paused then return false end
    self.paused = paused
    self:Refresh()
    return true
end

-- Power.RefreshAll splits the paid interval exactly at completion.
function Reconstructor:Advance(dt)
    if self.inst.kei_power_consumption == 0 or not self.inst._kei_powered:value() or self.remaining <= 0 then return end
    self.remaining = math.max(0, self.remaining - dt)
    if self.remaining <= 1e-8 then
        self.remaining = 0
        self:Refresh()
    elseif self:Progress() ~= self.inst._ore_percent:value() then
        self:Publish()
    end
end

function Reconstructor:OnSave()
    if not self.sample then return end
    local data = { sample = self.sample, remaining = self.remaining, paused = self.paused }
    if self.output and self.output:IsValid() then
        data.output = self.output.GUID
        return data, { data.output }
    end
    return data
end

function Reconstructor:LoadPostPass(newents, data)
    if not data or not data.sample then return end
    self.sample = data.sample
    self.paused = data.paused == true
    self.remaining = math.clamp(data.remaining or TUNING.TOTAL_DAY_TIME, 0, TUNING.TOTAL_DAY_TIME)
    local entry = data.output and newents and newents[data.output]
    if entry and entry.entity and entry.entity:IsValid() then
        self:WatchOutput(entry.entity)
    elseif data.output then
        self.remaining = TUNING.TOTAL_DAY_TIME
    end
    -- Keep pre-existing off-pad outputs until mined. A saved projection's
    -- old directional slot is intentionally ignored, preserving paid time.
    self:ScheduleCheck(0)
end

return Reconstructor
