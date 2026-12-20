local Common = require("kei/actions/common")
local Ore = require("kei/ore/catalog")
local HIGH_ACTION_PRIORITY = Common.HIGH_ACTION_PRIORITY
TENDOU_KEI_API.RegisterOreSample = Ore.Register

local function Bind(id, name, fn, state)
    local action = AddAction(id, name, fn)
    action.rmb = true
    action.invalid_hold_action = true
    action.mount_valid = true
    AddStategraphActionHandler("wilson", ActionHandler(action, state))
    AddStategraphActionHandler("wilson_client", ActionHandler(action, state))
    return action
end

local function ValidTarget(act)
    return act.doer and act.doer:IsValid() and not act.doer:HasTag("playerghost")
        and act.target and act.target:IsValid() and not act.target:HasTag("INLIMBO")
end

local function HasScanner(act)
    local item = act.invobject
    return ValidTarget(act) and item and item:IsValid() and item.prefab == "kei_ore_scanner"
        and item.components.inventoryitem:GetGrandOwner() == act.doer
end

local function Say(doer, message)
    if doer.components.talker then doer.components.talker:Say(message) end
end

local scan = Bind("KEI_ORE_SCAN", "记录矿样", function(act)
    if not HasScanner(act) then return false end
    local def = Ore.Sample(act.target)
    if not def then return false end
    act.invobject:SetOreSample(def.id)
    SpawnPrefab("kei_ore_scan_fx").Transform:SetPosition(act.target.Transform:GetWorldPosition())
    Say(act.doer, "已记录" .. def.name .. "，可以上传到重构台了。")
    return true
end, "doshortaction")
scan.priority = HIGH_ACTION_PRIORITY

local upload = Bind("KEI_ORE_UPLOAD", "上传矿样", function(act)
    if not HasScanner(act) then return false end
    local unit = act.target.components.kei_orereconstructor
    if not unit then return false end
    local def = Ore.Get(act.invobject._ore_sample:value())
    if not def then
        Say(act.doer, "先用记录仪右键点击一块矿石。")
    elseif unit.output then
        Say(act.doer, "先挖完上一块矿体，再上传矿样。")
    elseif unit:Upload(def.id) then
        Say(act.doer, "已上传" .. def.name .. "。" .. STRINGS.KEI_ORE_STATUS[unit:Status()] .. "。")
    else
        return false
    end
    return true
end, "give")
upload.priority = HIGH_ACTION_PRIORITY
STRINGS.ACTIONS.KEI_ORE_UPLOAD = { GENERIC = "上传矿样", REPLACE = "更换矿样并重置进度" }
upload.strfn = function(act)
    local current = act.target and act.target._ore_sample
    local incoming = act.invobject and act.invobject._ore_sample
    if current and incoming and current:value() ~= "" and incoming:value() ~= ""
        and current:value() ~= incoming:value() and act.target._ore_state:value() ~= "READY" then
        return "REPLACE"
    end
end

local function SetPaused(act, paused)
    if not ValidTarget(act) then return false end
    local unit = act.target.components.kei_orereconstructor
    return unit ~= nil and unit:SetPaused(paused)
end

local pause = Bind("KEI_ORE_PAUSE", "暂停重构", function(act) return SetPaused(act, true) end, "doshortaction")
local resume = Bind("KEI_ORE_RESUME", "继续重构", function(act) return SetPaused(act, false) end, "doshortaction")

-- DST retains only one handler per (mod, action type, component). Keep the
-- controls on this machine's component independent of other inspectable items.
AddComponentAction("SCENE", "kei_orereconstructor", function(inst, doer, actions, right)
    if right and inst._ore_sample:value() ~= "" and doer and not doer:HasTag("playerghost")
        and doer.replica.inventory and not doer.replica.inventory:GetActiveItem() then
        table.insert(actions, inst._ore_state:value() == "PAUSED" and resume or pause)
    end
end)
