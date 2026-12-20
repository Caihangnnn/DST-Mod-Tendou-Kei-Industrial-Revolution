-- Only the server selects a destination. The bait itself is part of the
-- building animation, so there is no food entity to eat, destroy or save.
require("behaviours/wander")

local Lures = { WATTS = 50, RADIUS = TUNING.SALTLICK_CHECK_DIST }
local SALT = { tags = { "saltlick" }, active = {} }
local MEAT = { tags = { "kei_meat_lure_active" }, active = {} }
local IGNORE = { "INLIMBO", "fire", "burnt" }
local LICKERS = { "saltlicker" }
local EXCLUDED = {
    "player", "playerghost", "epic", "companion", "pet", "pet_hound", "critter",
    "player_aligned", "domesticated", "INLIMBO", "dead", "warg", "clay",
}

function Lures.SetActive(inst, active)
    local group = inst.prefab == "kei_salt_lure" and SALT or MEAT
    group.active[inst] = active or nil
    inst:AddOrRemoveTag(group.tags[1], active)
    if active and group == SALT then
        -- Native saltlicker handles the salt timer and beefalo domestication.
        -- A powered emitter has no finiteuses for the animals to consume.
        local x, y, z = inst.Transform:GetWorldPosition()
        for _, animal in ipairs(TheSim:FindEntities(x, y, z, Lures.RADIUS, LICKERS, IGNORE)) do
            animal:PushEvent("saltlick_placed", { inst = inst })
        end
    end
end

local function CanApproach(inst)
    local c = inst.components
    return not inst.bedazzled and not inst:HasOneOfTags(EXCLUDED)
        and c.locomotor ~= nil and c.health ~= nil and not c.health:IsDead()
        and not (c.combat and c.combat.target)
        and not (c.follower and c.follower:GetLeader())
        and not (c.rideable and c.rideable:GetRider())
        and not (c.sleeper and c.sleeper:IsAsleep())
        and not (inst.sg and inst.sg:HasStateTag("busy"))
end

-- Keep combat, panic, following, feeding and going home above the lure.
-- Some brains wrap the first Wander in a WhileNode (salt or a hound mound).
local function FindIdleBranch(node)
    if not node.children then return end
    if node:is_a(PriorityNode) then
        for i, child in ipairs(node.children) do
            local wrapped = child:is_a(ParallelNode) and child.children[2]
            if child:is_a(Wander) or (wrapped and wrapped:is_a(Wander)) then
                return node, i
            end
        end
    end
    for _, child in ipairs(node.children) do
        local parent, index = FindIdleBranch(child)
        if parent then return parent, index end
    end
end

-- Approach the near edge of the projector. Animals arriving from opposite
-- sides can graze there without all trying to path through its collider.
local function GrazingPoint(inst, target)
    local x, _, z = target.Transform:GetWorldPosition()
    local ax, _, az = inst.Transform:GetWorldPosition()
    local dx, dz = ax - x, az - z
    local distance = math.sqrt(dx * dx + dz * dz)
    if distance > 0 then
        local radius = 1.4 + inst:GetPhysicsRadius(0)
        local px, pz = x + dx * radius / distance, z + dz * radius / distance
        if TheWorld.Map:IsPassableAtPoint(px, 0, pz) then return Vector3(px, 0, pz) end
    end
    return target:GetPosition()
end

local function AddIdleBranch(brain, group)
    local inst, bt = brain.inst, brain.bt
    if not TheWorld or not TheWorld.ismastersim or not bt or not bt.root or bt._kei_lure then return end
    local parent, index = FindIdleBranch(bt.root)
    if not parent then return end
    local target, anchor, nextcheck = nil, nil, 0
    local function Seek()
        if not next(group.active) then
            target, anchor = nil, nil
            return false
        end
        -- FindEntity returns the nearest match. A closer ordinary salt lick
        -- falls through to its original behaviour. Never change the herd/home.
        local now = GetTime()
        if now >= nextcheck or (target and not group.active[target]) then
            local nearest = FindEntity(inst, Lures.RADIUS, nil, group.tags, IGNORE)
            if not group.active[nearest] then nearest = nil end
            if nearest ~= target then
                target = nearest
                anchor = target and GrazingPoint(inst, target) or nil
            end
            nextcheck = now + 1
        end
        return target ~= nil and target:IsValid() and inst:IsNear(target, Lures.RADIUS) and CanApproach(inst)
    end
    local function Centre()
        return anchor or inst:GetPosition()
    end
    local node = WhileNode(Seek, "Stay near hologram",
        Wander(inst, Centre, 1.7, nil, nil, nil, nil, { wander_dist = 1.5 }))
    node.parent = parent
    table.insert(parent.children, index, node)
    bt._kei_lure = node
end

local function SaltBrain(brain)
    if brain.inst.components.saltlicker then AddIdleBranch(brain, SALT) end
end

local function MeatBrain(brain)
    local inst = brain.inst
    local eater = inst.components.eater
    -- Catcoons hunt without an eater component. Other omnivores (e.g. pigs)
    -- should not be drawn out of their settlements by the meat projector.
    if inst.prefab == "catcoon" or (eater and table.contains(eater.preferseating, FOODTYPE.MEAT)) then
        AddIdleBranch(brain, MEAT)
    end
end

function Lures.RegisterBrains(register)
    for _, name in ipairs({ "beefalobrain", "lightninggoatbrain", "koalefantbrain", "deerbrain", "grassgatorbrain" }) do
        register(name, SaltBrain)
    end
    for _, name in ipairs({
        "houndbrain", "spiderbrain", "spider_waterbrain", "batbrain", "catcoonbrain",
        "otterbrain", "caveventmitebrain", "wargbrain", "walrusbrain",
    }) do
        register(name, MeatBrain)
    end
end

return Lures
