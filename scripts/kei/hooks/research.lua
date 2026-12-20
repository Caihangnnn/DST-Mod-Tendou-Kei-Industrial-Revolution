local Research = require("kei/research/manager")

local function UnlockResearch(caller, scope, user)
    if scope ~= nil and scope ~= "all" and scope ~= "drone" then
        return "使用 /keiunlockall 解锁全部科技，或用 /keiunlockall drone 解锁无人机能力。"
    end
    local player = caller
    if user ~= nil then player = UserToPlayer(user) end
    local research = player ~= nil and player.components.kei_research
    if not research then return "请选择当前世界中已入场的凯伊。" end

    local added, failed = research:UnlockAll(scope == "drone")
    if failed ~= nil then
        return string.format("本次解锁 %d 项，暂时无法完成%s。", added,
            failed.name or STRINGS.NAMES[failed.prefab:upper()] or failed.id)
    end
    local name = scope == "drone" and "无人机能力" or "科技树"
    return string.format("%s已全部解锁，本次新增 %d 项。", name, added)
end

AddUserCommand("keiunlockall", {
    prettyname = "解锁凯伊科技",
    desc = "解锁凯伊的全部已实装研究。范围可填 all 或 drone，玩家可填用户 ID。",
    permission = COMMAND_PERMISSION.ADMIN,
    slash = true,
    params = { "scope", "user" },
    paramsoptional = { true, true },
    serverfn = function(params, caller)
        local result = UnlockResearch(caller, params.scope, params.user)
        if caller.components.talker ~= nil then caller.components.talker:Say(result) end
    end,
})

GLOBAL.c_kei_unlockall = function(scope, user)
    if TheWorld == nil or not TheWorld.ismastersim then
        print("请切换到远程控制台，或在聊天栏输入 /keiunlockall。")
        return
    end
    print(UnlockResearch(ThePlayer, scope, user))
end

AddModRPCHandler("TendouKei", "Research", function(player, id, pause, use_disk)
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
    local ok, reason = component:Start(id, use_disk == true)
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
    local evaluate = self.EvaluateTechTrees
    function self:EvaluateTechTrees(...)
        local research = self.inst.components.kei_research
        return evaluate(research ~= nil and research.prototyping_builder or self, ...)
    end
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
