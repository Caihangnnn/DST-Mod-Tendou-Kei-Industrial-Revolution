local Signal = require("kei/power/signal")
local Automation = require("kei/power/automation")
local Power = require("kei/power/system")

local function CanConfigure(player, target)
    return player ~= nil and type(target) == "table" and target.IsValid ~= nil and target:IsValid()
        and target:HasTag("kei_automation_configurable") and not player:HasTag("playerghost")
        and not player:HasTag("kei_dormant") and player:GetDistanceSqToInst(target) <= 8 * 8
end

AddClientModRPCHandler("TendouKei", "OpenAutomation", function(target)
    if target ~= nil and target:IsValid() and ThePlayer ~= nil then
        TheFrontEnd:PushScreen(require("screens/kei_automation_screen")(ThePlayer, target))
    end
end)

AddModRPCHandler("TendouKei", "ConfigureAutomation", function(player, target, a, b)
    if CanConfigure(player, target) and Signal.Configure(target, a, b) then
        Automation.Publish(target)
        Power.RefreshAll(0)
        if player.components.talker ~= nil then player.components.talker:Say("控制条件已更新。") end
    end
end)

local action = AddAction("KEI_AUTOMATION_CONFIG", "设置控制条件", function(act)
    if not CanConfigure(act.doer, act.target) then return false end
    SendModRPCToClient(CLIENT_MOD_RPC.TendouKei.OpenAutomation, act.doer.userid, act.target)
    return true
end)
action.rmb = true
action.priority = 2
AddStategraphActionHandler("wilson", ActionHandler(action, "doshortaction"))
AddStategraphActionHandler("wilson_client", ActionHandler(action, "doshortaction"))
