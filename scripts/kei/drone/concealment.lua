-- Rank II applies to each illuminated player's own actions. Several controllers
-- can cover the same player, but share one set of listeners and one click mask.
local Concealment = {}

local function SetHidden(player, state, hidden)
    if state.hidden == hidden then return end
    state.hidden = hidden
    if hidden then
        player:AddTag("kei_rotor_concealed")
        state.added_noclick = not player:HasTag("NOCLICK")
        if state.added_noclick then player:AddTag("NOCLICK") end
        -- Vanilla combatants tracking this target drop it, including distant attackers.
        player:PushEvent("transfercombattarget")
    else
        player:RemoveTag("kei_rotor_concealed")
        if state.added_noclick then player:RemoveTag("NOCLICK") end
        state.added_noclick = nil
    end
end

local function BodyIsIdle(player)
    if player.sg == nil or player.components.health == nil or player.components.health:IsDead()
        or player:HasAnyTag("playerghost", "INLIMBO", "kei_dormant") then return false end
    -- In remote flight movement commands control the drone, not the player's body.
    if player.sg:HasStateTag("kei_remote_pilot") then return true end
    return player.sg:HasStateTag("idle")
        and not player.sg:HasAnyStateTag("moving", "attack", "doing", "working", "busy", "fishing", "sleeping")
        and player:GetBufferedAction() == nil
        and not (player.components.locomotor ~= nil and player.components.locomotor:WantsToMoveForward())
end

local function Refresh(player)
    local state = player._kei_rotor_concealment
    if state ~= nil then
        SetHidden(player, state, state.action_time ~= GetTime() and BodyIsIdle(player))
    end
end

local function Reveal(player)
    local state = player._kei_rotor_concealment
    if state ~= nil then
        state.action_time = GetTime()
        SetHidden(player, state, false)
    end
end

local EVENTS = {
    newstate = Refresh, locomote = Refresh, performaction = Reveal, onattackother = Reveal,
    builditem = Reveal, buildstructure = Reveal, equip = Reveal, unequip = Reveal,
    death = Reveal, ms_becameghost = Reveal,
}

function Concealment.SetSource(player, source, active)
    local state = player._kei_rotor_concealment
    if active then
        if state == nil then
            state = { sources = {}, hidden = false }
            player._kei_rotor_concealment = state
            for event, fn in pairs(EVENTS) do player:ListenForEvent(event, fn) end
        end
        state.sources[source] = true
        Refresh(player)
    elseif state ~= nil and state.sources[source] then
        state.sources[source] = nil
        if next(state.sources) == nil then
            if player:IsValid() then
                for event, fn in pairs(EVENTS) do player:RemoveEventCallback(event, fn) end
                SetHidden(player, state, false)
            end
            player._kei_rotor_concealment = nil
        end
    end
end

return Concealment
