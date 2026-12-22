local Research = require("kei/research/manager")
local Materials = require("kei/research/materials")
local Power = require("kei/power/system")

local CRAFTING_TECH = { science_bonus = "SCIENCE", magic_bonus = "MAGIC" }

local KeiResearch = Class(function(self, inst)
    self.inst = inst
    self.completed, self.progress = {}, {}
    self.active, self.station, self.station_key = nil, nil, nil
    self.status = "尚未开始研究"
    self._onleft = function(_, player)
        if player == inst then
            self:Detach()
            Power.RefreshAll(0)
        end
    end
    inst:ListenForEvent("ms_playerleft", self._onleft, TheWorld)
    self.task = inst:DoPeriodicTask(1, function()
        self:Reconnect()
        if self.notice_expires ~= nil and GetTime() >= self.notice_expires then
            self.notice_id, self.notice, self.notice_expires = nil, nil, nil
            self:Sync()
        elseif self:GetScanCount() ~= self._last_scans then
            self:Sync()
        end
    end)
end)

function KeiResearch:IsOnline()
    if not self.inst:IsValid() then return false end
    for _, player in ipairs(AllPlayers or {}) do
        if player == self.inst then return true end
    end
    return false
end

function KeiResearch:GetScanCount()
    local book = self.inst.components.kei_taskbook
    return book ~= nil and book:GetScannedSpeciesCount() or 0
end

function KeiResearch:GetState()
    return { completed = self.completed, progress = self.progress, active = self.active,
        status = self.status, scans = self:GetScanCount(), attached = self.station ~= nil,
        notice_id = self.notice_id, notice = self.notice }
end

function KeiResearch:GetRemaining()
    local def = Research.Defs.NODES[self.active]
    return def and math.max(0, def.duration - (self.progress[self.active] or 0)) or 0
end

function KeiResearch:RefreshPrototyping()
    local learned = {}
    for id in pairs(self.completed) do
        local tree_name = Research.Defs.NODES[id].prototyper_tree
        if tree_name ~= nil then
            local tree = TUNING.PROTOTYPER_TREES[tree_name]
            for _, tech in pairs(CRAFTING_TECH) do
                if tree[tech] > (learned[tech] or 0) then learned[tech] = tree[tech] end
            end
        end
    end

    if next(learned) == nil and self.prototyping_builder == nil then return end
    local builder = self.inst.components.builder
    self.prototyping_builder = nil
    if next(learned) ~= nil then
        -- EvaluateTechTrees selects the nearby station before reading character bonuses.
        -- Supply only the missing station levels. All writes, including replication,
        -- still go through the real builder and its normal property setters.
        self.prototyping_builder = setmetatable({}, {
            __index = function(_, key)
                local value = builder[key]
                local tech = CRAFTING_TECH[key]
                if tech == nil or learned[tech] == nil then return value end
                local station = builder.current_prototyper
                local nearby = station ~= nil and station.components.prototyper.trees[tech] or 0
                return (value or 0) + math.max(0, learned[tech] - nearby)
            end,
            __newindex = builder,
        })
    end
    builder:EvaluateTechTrees()
end

function KeiResearch:SyncUnlocks()
    local ids = {}
    for id in pairs(self.completed) do table.insert(ids, id) end
    table.sort(ids)
    self.inst._kei_research_unlocks:set(table.concat(ids, ","))
    self.inst:PushEvent("refreshcrafting")
end

function KeiResearch:Sync(status)
    if status ~= nil then self.status = status end
    if self.inst._kei_research_data ~= nil then
        local state = self:GetState()
        state.completed = nil -- Sent separately only when a permanent unlock changes.
        self._last_scans = state.scans
        self._last_second = self.active ~= nil and math.floor(self.progress[self.active] or 0) or nil
        state.progress = {}
        for id, value in pairs(self.progress) do state.progress[id] = math.floor(value) end
        local encoded = json.encode(state)
        if encoded ~= self._last_sync then
            self._last_sync = encoded
            self.inst._kei_research_data:set(encoded)
            self.inst:PushEvent("kei_research_dirty")
        end
    end
end

function KeiResearch:Detach()
    if self.station ~= nil then
        self.station.members[self] = nil
        self.station:Prepare()
        self.station = nil
    end
end

function KeiResearch:Reconnect()
    if self.active == nil or self.station ~= nil or not self:IsOnline() then return end
    -- All player components have now loaded. A configuration change may have
    -- filled this stage or added a prerequisite since the job was saved.
    if not Research.CanResearch(self.inst, self.active) then
        if Research.IsComplete(self.inst, self.active) then self.progress[self.active] = nil end
        self.active, self.station_key = nil, nil
        self:Sync("研究条件已变更，请重新选择项目")
        return
    end
    local station = Research.GetStations()[self.station_key]
    local tier = Research.Defs.NODES[self.active].tier
    local reason
    if station == nil or not station.inst:IsValid() then
        reason = "原研究设备不在当前世界，可到实验室继续"
    elseif station.definition.tier < tier then
        reason = string.format("请到 %d 级或更高级实验室继续研究", tier)
    else
        self.station = station
        station.members[self] = true
        station:Prepare()
        return
    end
    if self.status ~= reason then self:Sync(reason) end
end

function KeiResearch:Start(id, use_disk)
    if type(id) ~= "string" or not self:IsOnline() or self.inst:HasTag("playerghost")
        or self.inst:HasTag("kei_dormant") then return false, "当前无法启动研究。" end
    local allowed, reason = Research.CanResearch(self.inst, id)
    if not allowed then return false, reason end
    if self.active ~= nil and self.active ~= id then return false, "请先暂停当前研究。" end
    local def = Research.Defs.NODES[id]
    local candidates = {}
    for _, station in pairs(Research.GetStations()) do
        if station.inst:IsValid() and station.definition.tier >= def.tier
            and self.inst:GetDistanceSqToInst(station.inst) <= Research.Defs.RADIUS ^ 2 then
            table.insert(candidates, station)
        end
    end
    table.sort(candidates, function(a, b)
        local da, db = self.inst:GetDistanceSqToInst(a.inst), self.inst:GetDistanceSqToInst(b.inst)
        return da == db and a.inst.GUID < b.inst.GUID or da < db
    end)
    if #candidates == 0 then return false, "需要在同级或更高级实验室 8 距离内启动。" end
    local previous, previous_key, previous_active = self.station, self.station_key, self.active
    local failure = "启动失败：需要供电充足且控制信号允许运行"
    self:Detach()
    self.active = id
    for _, station in ipairs(candidates) do
        self.station, self.station_key = station, station.key
        station.members[self] = true
        -- Preview one normal power tick without consuming energy or advancing work.
        Power.RefreshAll(0)
        if station.inst._kei_powered:value() then
            -- A present entry (including zero) is the receipt for this attempt.
            -- Pause, reconnect, and station transfers reuse it until one rank finishes.
            if self.progress[id] == nil then
                local paid, why = Materials.Pay(self.inst, def, use_disk == true)
                if not paid then
                    failure = why
                    self:Detach()
                    break
                end
                self.progress[id] = 0
            end
            self.notice_id, self.notice, self.notice_expires = nil, nil, nil
            self:Sync("研究中")
            return true
        end
        self:Detach()
    end
    self.active, self.station_key = previous_active, previous_key
    if previous ~= nil and previous.inst:IsValid() then
        self.station = previous
        previous.members[self] = true
    end
    Power.RefreshAll(0)
    self:Sync(failure)
    return false, self.status
end

function KeiResearch:Pause()
    self:Detach()
    self.active, self.station_key = nil, nil
    self.notice_id, self.notice, self.notice_expires = nil, nil, nil
    self:Sync("已手动暂停，进度保留")
    Power.RefreshAll(0)
end

local function ApplyReward(self, def)
    if not Research.Apply(self.inst, def) then return false end
    if def.upgrade == nil and def.skill == nil then self.completed[def.id] = true end
    return true
end

local function GrantRemainingRanks(self, def)
    local remaining = def.upgrade ~= nil
        and Research.GetCap(def) - Research.GetUpgradeLevel(self.inst, def.upgrade) or 1
    for _ = 1, remaining do
        if not ApplyReward(self, def) then return false end
    end
    return Research.IsComplete(self.inst, def.id, self)
end

function KeiResearch:UnlockAll(drone_only)
    local added, first_failed, finished_active = 0, nil, false
    for _, def in ipairs(Research.Defs.ORDERED_NODES) do
        if not drone_only or def.prefab:find("^kei_rotor_") then
            local complete = Research.IsComplete(self.inst, def.id, self)
            if not complete then
                complete = GrantRemainingRanks(self, def)
                if complete then
                    added = added + 1
                else
                    first_failed = first_failed or def
                end
            end
            if complete then
                self.progress[def.id] = nil
                if self.notice_id == def.id then
                    self.notice_id, self.notice, self.notice_expires = nil, nil, nil
                end
                if self.active == def.id then finished_active = true end
            end
        end
    end
    if finished_active then
        self.active, self.station_key = nil, nil
        self:Detach()
        Power.RefreshAll(0)
    end
    if added > 0 then
        if not drone_only then self:RefreshPrototyping() end
        self:SyncUnlocks()
    end
    self:Sync(finished_active and "研究完成" or nil)
    return added, first_failed
end

function KeiResearch:Advance(dt, status)
    local id = self.active
    local def = id ~= nil and Research.Defs.NODES[id]
    if def == nil then return end
    if dt > 0 then
        self.progress[id] = math.min(def.duration, (self.progress[id] or 0) + dt)
        if self.progress[id] + 0.0001 >= def.duration then
            -- Apply the reward once, before clearing the persisted job.
            if Research.IsComplete(self.inst, id) or ApplyReward(self, def) then
                self.progress[id] = nil
                self.active, self.station_key = nil, nil
                self:Detach()
                if def.prototyper_tree ~= nil then self:RefreshPrototyping() end
                self:Sync("研究完成")
                self:SyncUnlocks()
                if self.inst.components.talker ~= nil then
                    self.inst.components.talker:Say("研究完成：" .. (def.name or STRINGS.NAMES[def.prefab:upper()] or def.prefab))
                end
                return
            end
            status = "当前升级无法应用，进度已保留"
        end
    end
    if self.status ~= status or self._last_second ~= math.floor(self.progress[id] or 0) then
        self:Sync(status)
    end
end

function KeiResearch:OnSave()
    return { completed = self.completed, progress = self.progress,
        active = self.active, station_key = self.station_key }
end

local function SavedResearchId(id)
    if type(id) ~= "string" or Research.Defs.NODES[id] then return id end
    if id == "kei_electrobank" then return "kei_electrobank_charger_small_item" end
    if id == "kei_logic_not_item" then return "kei_logic_wires_item" end
    -- Older jobs used the base prefab or prefab:station. Empty configured
    -- tiers are skipped just as they are in the chart.
    local prefab, station = id:match("^([^:]+):([^:]+)$")
    local tier = station and Research.Defs.STATIONS[station]
    for level = tier and tier.tier or 1, 4 do
        local stage = (prefab or id) .. "@" .. level
        if Research.Defs.NODES[stage] then return stage end
    end
    return id
end

function KeiResearch:OnLoad(data)
    if type(data) ~= "table" then return end
    self.completed, self.progress = {}, {}
    for saved_id, value in pairs(data.completed or {}) do
        local id = SavedResearchId(saved_id)
        local def = Research.Defs.NODES[id]
        if def and not def.upgrade and value == true then self.completed[id] = true end
    end
    for saved_id, value in pairs(data.progress or {}) do
        local id = SavedResearchId(saved_id)
        local def = Research.Defs.NODES[id]
        if def ~= nil and not self.completed[id] and type(value) == "number" and value == value then
            self.progress[id] = math.max(self.progress[id] or 0, math.min(value, def.duration))
        end
    end
    local active = SavedResearchId(data.active)
    local active_def = Research.Defs.NODES[active]
    self.active = active_def ~= nil and not self.completed[active] and active or nil
    -- An active job in an older save could predate its first progress tick.
    if self.active and self.progress[self.active] == nil then self.progress[self.active] = 0 end
    if self.completed.kei_generator_petrol or self.progress.kei_generator_petrol or active == "kei_generator_petrol" then
        self.completed.kei_oil_well_item = true
    end
    if active_def ~= nil and active_def.prototyper_tree ~= nil and not Research.CanResearch(self.inst, active) then
        self.active = nil -- Keep any progress until the preceding research is complete.
    end
    self.station_key = self.active ~= nil and type(data.station_key) == "string" and data.station_key or nil
    self:RefreshPrototyping()
    self:Sync("等待研究设备恢复")
    self:SyncUnlocks()
end

function KeiResearch:OnRemoveFromEntity()
    self:Detach()
    if self.task ~= nil then self.task:Cancel() end
    if TheWorld ~= nil then self.inst:RemoveEventCallback("ms_playerleft", self._onleft, TheWorld) end
end

KeiResearch.OnRemoveEntity = KeiResearch.OnRemoveFromEntity

return KeiResearch
