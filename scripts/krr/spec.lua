local S = {
    RADIUS = 20, -- five turf tiles
    BAYS = 3,
    CAPACITY = 3600,
    IDLE = 5, CHARGE = 240, DRIVE = 40,
    RESERVE = .25, SPEED = 4.2,
    INTERVAL = .1, PATROL = 1.25, GRACE = 2.0,
    STRIKE = .40, CYCLE = .80, SETTLE = 3.1,
    TREE_SPACING = 4, FRESH_TIME = 120, MAX_GAPS = 64,
    ANGLE = -90, PARK = 1.18,
    CAR_SCALE = 1, BAY_SCALE = 1,
}
function S.Parking(x,z)
    local a = S.ANGLE * DEGREES
    return x + S.PARK*math.cos(a), z - S.PARK*math.sin(a)
end
function S.Land(x,z)
    local m=TheWorld.Map
    return m:IsPassableAtPoint(x,0,z,false,true)
        and m:IsVisualGroundAtPoint(x,0,z) and m:GetPlatformAtPoint(x,0,z)==nil
end
function S.Buildable(pt)
    local x,_,z=TheWorld.Map:GetTileCenterPoint(pt.x,0,pt.z)
    if not x or not S.Land(x,z) then return false end
    local X,Z=S.Parking(x,z)
    if not S.Land(X,Z) or not S.Land(X+.46,Z) or not S.Land(X-.46,Z)
        or not S.Land(X,Z+.46) or not S.Land(X,Z-.46) then return false end
    for _,v in ipairs(TheSim:FindEntities(x,0,z,2.35,nil,{"FX","INLIMBO","NOCLICK","player","placer"})) do
        if v:HasTag("structure") or v:HasTag("wall") or v:HasTag("tree") or v:HasTag("boulder") then return false end
    end
    return true
end
return S
