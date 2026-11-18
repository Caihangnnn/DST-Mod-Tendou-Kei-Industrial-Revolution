local Research = require("kei/research")

AddModRPCHandler("TendouKei", "Research", function(player, id, pause)
    local component = player ~= nil and player.components.kei_research
    if component == nil then return end
    if type(id) ~= "string" or #id > 120 then return end
    local now = GetTime()
    if now < (component._next_request or 0) then return end
    component._next_request = now + 0.3
    if pause == true then
        if component.active == id then component:Pause() end
        return
    end
    local ok, reason = component:Start(id)
    if not ok then
        component.notice_id, component.notice, component.notice_expires = id, reason, now + 5
        component:Sync()
        if player.components.talker ~= nil then player.components.talker:Say(reason) end
    end
end)

-- The vanilla crafting menu uses CanLearn to hide unavailable character
-- recipes. Keep its answer identical on the host and on remote clients.
local function RestrictRecipeList(builder)
    local canlearn = builder.CanLearn
    function builder:CanLearn(name)
        return Research.CanBuild(self.inst, name) and canlearn(self, name)
    end
end
AddClassPostConstruct("components/builder_replica", RestrictRecipeList)

AddComponentPostInit("builder", function(self)
    RestrictRecipeList(self)
    local build, buffer = self.DoBuild, self.BufferBuild
    function self:DoBuild(name, ...)
        local ok, reason = Research.CanBuild(self.inst, name)
        if not ok then return false, reason end
        return build(self, name, ...)
    end
    -- Prefabs with a placer deduct the materials when buffering, before DoBuild.
    function self:BufferBuild(name, ...)
        if Research.CanBuild(self.inst, name) then return buffer(self, name, ...) end
    end
end)

STRINGS.CHARACTERS.GENERIC.ACTIONFAIL.BUILD.KEI_RESEARCH_REQUIRED = "需要先在任务书的科技页研究。"
STRINGS.CHARACTERS.KEI.ACTIONFAIL.BUILD.KEI_RESEARCH_REQUIRED = "先在实验室附近打开任务书，完成对应研究。"
