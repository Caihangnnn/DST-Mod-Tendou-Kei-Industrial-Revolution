local Research = require("kei/research/manager")

local KeiResearchStation = Class(function(self, inst)
    self.inst = inst
    self.members = {}
    self.key = string.format("%s:%s:%s", TheShard:GetShardId(), inst.GUID, GetTime())
    -- SpawnPrefab assigns inst.prefab after the prefab constructor returns.
    -- The factory supplies the actual tier immediately after AddComponent.
    self.definition = Research.Defs.STATIONS.kei_research_center
    inst.kei_power_consumption = 0
    Research.GetStations()[self.key] = self
end)

function KeiResearchStation:Prepare()
    local count, remaining = 0, 0
    for research in pairs(self.members) do
        if research.station ~= self or research.active == nil or not research.inst:IsValid() then
            self.members[research] = nil
        elseif research:IsOnline() then
            local def = Research.Defs.NODES[research.active]
            if def ~= nil then
                count = count + 1
                remaining = math.max(remaining, def.duration - (research.progress[research.active] or 0))
            end
        end
    end
    self.count, self.remaining = count, remaining
    self.inst.kei_power_consumption = count > 0 and self.definition.power or 0
end

function KeiResearchStation:Advance(dt)
    local powered = self.inst._kei_powered ~= nil and self.inst._kei_powered:value()
    local status = self.inst.kei_power_work_signal == false and "信号关闭"
        or (powered and "研究中" or "供电不足或线路过载")
    local members = {}
    for research in pairs(self.members) do table.insert(members, research) end
    for _, research in ipairs(members) do
        if research:IsOnline() then
            research:Advance(powered and dt or 0, status)
        else
            research:Sync("已离开当前世界，研究暂停")
        end
    end
    self:Prepare()
end

function KeiResearchStation:OnSave()
    return { key = self.key }
end

function KeiResearchStation:OnLoad(data)
    if data ~= nil and type(data.key) == "string" then
        Research.GetStations()[self.key] = nil
        self.key = data.key
        Research.GetStations()[self.key] = self
    end
end

function KeiResearchStation:OnRemoveFromEntity()
    if TheWorld ~= nil then Research.GetStations()[self.key] = nil end
    for research in pairs(self.members) do
        research.station = nil
        research:Sync("研究设备已拆除，请到同级或更高级实验室继续")
    end
end

KeiResearchStation.OnRemoveEntity = KeiResearchStation.OnRemoveFromEntity

return KeiResearchStation
