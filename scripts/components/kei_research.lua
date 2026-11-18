local Research = require("kei/research")
local Power = require("kei/power_system")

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
    local station = Research.GetStations()[self.station_key]
    if station ~= nil and station.inst:IsValid() then
        self.station = station
        station.members[self] = true
        station:Prepare()
    else
        local missing = "原研究设备不在当前世界，可到实验室继续"
        if self.status ~= missing then self:Sync(missing) end
    end
end

function KeiResearch:Start(id)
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
    self:Detach()
    self.active = id
    for _, station in ipairs(candidates) do
        self.station, self.station_key = station, station.key
        station.members[self] = true
        -- Preview one normal power tick without consuming energy or advancing work.
        Power.RefreshAll(0)
        if station.inst._kei_powered:value() then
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
    self:Sync("启动失败：需要供电充足且控制信号允许运行")
    return false, self.status
end

function KeiResearch:Pause()
    self:Detach()
    self.active, self.station_key = nil, nil
    self.notice_id, self.notice, self.notice_expires = nil, nil, nil
    self:Sync("已手动暂停，进度保留")
    Power.RefreshAll(0)
end

function KeiResearch:Advance(dt, status)
    local id = self.active
    local def = id ~= nil and Research.Defs.NODES[id]
    if def == nil then return end
    if dt > 0 then
        self.progress[id] = math.min(def.duration, (self.progress[id] or 0) + dt)
        if self.progress[id] + 0.0001 >= def.duration then
            -- Apply the reward once, before clearing the persisted job.
            if Research.IsComplete(self.inst, id) or Research.Apply(self.inst, def) then
                if def.upgrade == nil and def.skill == nil then self.completed[id] = true end
                self.progress[id] = nil
                self.active, self.station_key = nil, nil
                self:Detach()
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

function KeiResearch:OnLoad(data)
    if type(data) ~= "table" then return end
    self.completed, self.progress = {}, {}
    for id, value in pairs(data.completed or {}) do
        if Research.Defs.NODES[id] ~= nil and value == true then self.completed[id] = true end
    end
    for id, value in pairs(data.progress or {}) do
        local def = Research.Defs.NODES[id]
        if def ~= nil and type(value) == "number" and value == value then
            self.progress[id] = math.max(0, math.min(value, def.duration))
        end
    end
    self.active = Research.Defs.NODES[data.active] ~= nil and data.active or nil
    self.station_key = type(data.station_key) == "string" and data.station_key or nil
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
