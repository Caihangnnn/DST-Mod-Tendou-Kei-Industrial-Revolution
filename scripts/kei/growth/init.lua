-- 累计经验能力统一入口。

modimport("scripts/kei/growth/craftsmanship.lua")
modimport("scripts/kei/growth/farming_master.lua")
modimport("scripts/kei/growth/zoologist.lua")
modimport("scripts/kei/growth/botanist.lua")
modimport("scripts/kei/growth/economist.lua")
modimport("scripts/kei/growth/scrap_master.lua")

AddStategraphState("wilson", State{
    name = "kei_remnant_rebirth",
    tags = { "busy", "noattack", "nopredict", "silentmorph" },

    onenter = function(inst)
        inst.components.locomotor:Stop()
        inst.components.health:SetInvincible(true)
        inst.AnimState:PlayAnimation("transform_end")
        inst.AnimState:SetPercent("transform_end", 0)
        inst.AnimState:Pause()
        inst.AnimState:SetErosionParams(1, -.125, -1)
        inst:ShowHUD(false)
        if inst.components.playercontroller ~= nil then
            inst.components.playercontroller:Enable(false)
        end
        inst.SoundEmitter:PlaySound("dontstarve/ghost/player_revive")
        inst.sg:SetTimeout(52 * FRAMES)
    end,

    onupdate = function(inst)
        local t = math.clamp((inst.sg:GetTimeInState() / FRAMES - 15) / 26, 0, 1)
        inst.AnimState:SetErosionParams(1 - t * t * (3 - 2 * t), -.125, -1)
    end,

    timeline = {
        TimeEvent(22 * FRAMES, function(inst) inst.AnimState:Resume() end),
    },

    ontimeout = function(inst) inst.sg:GoToState("idle") end,

    onexit = function(inst)
        inst.AnimState:Resume()
        inst.AnimState:SetErosionParams(0, 0, 0)
        inst.components.health:SetInvincible(false)
        if inst.components.playercontroller ~= nil then
            inst.components.playercontroller:Enable(true)
        end
        inst:ShowHUD(true)
    end,
})
