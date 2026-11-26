local Power = require("kei/stats/power")
local Cores = require("kei/power/generator_cores")

local Charging = {}
local CHARGE_PERIOD = .5
local FUEL_PER_SECOND = 3

function Charging.IsGenerator(inst)
    return inst ~= nil and inst.prefab == "kei_portable_generator"
end

function Charging.CanStart(inst, player)
    return Charging.IsGenerator(inst) and inst:HasTag("channelable")
        and not inst:HasAnyTag("NOCLICK", "burnt", "fire", "INLIMBO")
        and player ~= nil and player:HasTag("kei")
        and not player:HasAnyTag("channeling", "playerghost", "kei_dormant", "riding")
        and player.replica.hunger ~= nil and player.replica.hunger:GetPercent() < 1
end

local function InReach(inst, player)
    return inst:IsNear(player, ACTIONS.STARTCHANNELING.distance + .25)
        and inst:GetCurrentPlatform() == player:GetCurrentPlatform()
end

local function OnStop(inst, aborted, player)
    local arcs = inst._kei_touch_fx[player]
    if arcs == nil then return end
    inst._kei_touch_fx[player] = nil
    if arcs:IsValid() then arcs:Remove() end
    if next(inst._kei_touch_fx) == nil and inst._kei_core_fx ~= nil then
        inst._kei_core_fx:SetDischarging(false)
        if Cores.GetName(inst) ~= nil then inst:SetKeiFieldActive(false) end
    end
end

local function OnStart(inst, player)
    local channel = inst.components.channelable
    local first = next(inst._kei_touch_fx) == nil
    local function stop()
        channel:StopChanneling(true, player)
    end
    local arcs = SpawnPrefab("kei_generator_touch_fx")
    inst._kei_touch_fx[player] = arcs
    player:AddChild(arcs)
    if first then
        inst:SetKeiFieldActive(true)
        inst._kei_core_fx:SetDischarging(true)
    end
    arcs:ListenForEvent("onremove", stop, player)
    -- 瞬间动作不一定切换状态图，也应松开充能触点。
    arcs:ListenForEvent("performaction", stop, player)
    -- 每位触摸者只用本机插槽的余电。移除角色身上的电弧也会取消这次充能的定时器。
    arcs:DoPeriodicTask(CHARGE_PERIOD, function()
        local core = inst.components.kei_generator_coreholder
        if not channel:IsChanneling(player) or not InReach(inst, player) or core.name == nil then
            stop()
            return
        end
        local duration = math.min(CHARGE_PERIOD, core.charge / FUEL_PER_SECOND)
        local full, used = Power.ApplyGeneratorPower(player, TUNING.KEI_DORMANT_GEM_BATTERY_CHARGE_MULTIPLIER, duration)
        if full then stop() end
        core:Consume(FUEL_PER_SECOND * used)
    end, CHARGE_PERIOD)
end

function Charging.SetAvailable(inst, enabled)
    local channel = inst.components.channelable
    if inst._kei_touch_fx ~= nil and channel.enabled ~= enabled then
        channel:SetEnabled(enabled)
        if not enabled and next(inst._kei_touch_fx) ~= nil then channel:StopChanneling(true) end
    end
end

function Charging.Install(inst)
    inst._kei_touch_fx = {}
    inst:AddComponent("channelable")
    -- 复用传送塔的状态图和中断处理，交互入口是凯伊专属的左键「充能」。
    inst:UnregisterComponentActions("channelable")
    local channel = inst.components.channelable
    channel:SetMultipleChannelersAllowed(true)
    channel:SetEnabled(false)
    channel:SetChannelingFn(OnStart, OnStop)
    local start = channel.StartChanneling
    function channel:StartChanneling(player)
        return Charging.CanStart(inst, player) and InReach(inst, player)
            and inst.components.kei_generator_coreholder.name ~= nil and start(self, player) or false
    end
    inst:ListenForEvent("onremove", function() Charging.SetAvailable(inst, false) end)
end

return Charging
