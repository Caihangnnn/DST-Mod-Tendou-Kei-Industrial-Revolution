-- Snap to a four-tile intersection, leaving the edges and corners clear.
local TILE = TILE_SCALE
local HALF = TILE / 2
local Site = { RADIUS = TILE * .825 }

function Site.Center(pt)
    local x, _, z = TheWorld.Map:GetTileCenterPoint(pt.x + HALF, 0, pt.z + HALF)
    return Vector3(x - HALF, 0, z - HALF)
end

local function OverlapsPad(other, pt)
    if other:HasTag("kei_power_wire") and not other:HasTag("kei_power_node") then return false end
    -- The deck stays walkable and leaves loose items accessible. A landing
    -- bird or a seed dropped during the build walk must not cancel the pad.
    if other:HasTag("bird") then return false end
    local item = other.replica.inventoryitem
    if item and item:CanBePickedUp() and not other:HasAnyTag("heavy", "structure", "trap", "mine") then
        return false
    end
    local r = Site.RADIUS + math.max(.1, other:GetPhysicsRadius(0), other.deploy_smart_radius or 0)
    return other:GetDistanceSqToPoint(pt) < r * r
end

function Site.CanBuild(pt)
    local map = TheWorld.Map
    local center = Site.Center(pt)
    for x = center.x - HALF, center.x + HALF, TILE do
        for z = center.z - HALF, center.z + HALF, TILE do
            if not map:IsAboveGroundAtPoint(x, 0, z) then return false end
        end
    end
    return not map:IsGroundTargetBlocked(center, Site.RADIUS)
        and map:IsDeployPointClear(center, nil, Site.RADIUS * 2, nil, OverlapsPad)
end

return Site
