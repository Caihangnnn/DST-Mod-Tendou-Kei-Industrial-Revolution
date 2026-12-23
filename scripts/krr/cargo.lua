-- Server-only, with the item's actual entity kept in a vanilla container.
-- Every transfer is revalidated at the point of pickup/delivery.
local C = {}
local Modes = require("krr/control")
local S = require("krr/spec")
local exclusions = { "INLIMBO","NOCLICK","FX","player","playerghost","irreplaceable","_health",
    "catchable","heavy","outofreach","noclick","fire","trap","mine","frozen","flying","limbo",
    "projectile","activeprojectile","deploykititem","bundle","nonpotatable","nosteal","stump",
    "cursed","smallcreature","companion","pet","critter","backpack","classified","decor",
    "pocketdimension_container","inventoryitemholder","equippable","fence","wall","structure" }
local safebox = {treasurechest=true,dragonflychest=true,icebox=true,saltbox=true}
local hold = setmetatable({}, {__mode="k"})
local noticed = setmetatable({}, {__mode="k"})
local seedOwners = setmetatable({}, {__mode="k"})
local function ok(v) return v and v:IsValid() end
local function unsafe(v)
    return v:HasTag("burnt") or v:HasTag("fire") or v:HasTag("smolder")
        or (v.components.burnable and (v.components.burnable:IsBurning() or v.components.burnable:IsSmoldering()))
end
local function size(v) return v.components.stackable and v.components.stackable:StackSize() or 1 end
local function canStore(c,v)
    return c:CanTakeItemInSlot(v) and c:CanAcceptCount(v,size(v)) or 0
end
local function count(sq)
    return sq*sq
end
function C.Available(v,car)
    local a=hold[v]
    return not a or a.car==car or not ok(a.car) or a.untiltime<=GetTime()
end
function C.Claim(v,car)
    hold[v]={car=car,untiltime=GetTime()+22}
end
function C.Release(v,car)
    if v and hold[v] and hold[v].car==car then hold[v]=nil end
end
-- Reserve only actual drops observed during this rover's native CHOP callback.
-- A player picking one up immediately relinquishes the reservation, even if
-- the very same entity is dropped again before the next patrol.
function C.Track(home,v,ttl)
    if not ok(v) or not v.components.inventoryitem or v.components.inventoryitem:IsHeld() then return end
    if not home._fresh then home._fresh=setmetatable({}, {__mode="k"}) end
    if home._fresh[v] then return end
    seedOwners[v]=home
    home._fresh[v]=GetTime()+ttl
    local timer
    local function release()
        if seedOwners[v]==home then seedOwners[v]=nil end
        home._fresh[v]=nil
        if timer then timer:Cancel() timer=nil end
        if ok(v) then v:RemoveEventCallback("onputininventory",release) end
    end
    v:ListenForEvent("onputininventory",release)
    timer=v:DoTaskInTime(ttl,release)
end
function C.Loose(v,car,forPlant)
    local h=car._home
    local owner=seedOwners[v]
    local reserved=ok(owner) and owner._fresh[v] and owner._fresh[v]>GetTime() and Modes.Has(owner,"plant")
    if forPlant then
        if not reserved or owner~=h then return false end
    elseif reserved or not Modes.Has(h,"pickup") then return false end
    if not ok(v) or not v.prefab or not v.persists or v:IsInLimbo() or v.entity:GetParent()
        or v:HasOneOfTags(exclusions) then return false end
    local c=v.components
    if not c.inventoryitem or c.inventoryitem:IsHeld() or not c.inventoryitem.canbepickedup
        or c.inventoryitem.islockedinslot or not c.inventoryitem.cangoincontainer
        or c.inventoryitem.canonlygoinpocket or c.inventoryitem.keepondeath
        or c.equippable or c.container or c.health or c.locomotor or c.trap or c.mine or c.curseditem or c.projectile
        or c.inventory or c.follower or c.spellcaster or c.irreplaceable or c.writeable
        or c.tradable and v:HasTag("soul") or unsafe(v) then return false end
    if not c.stackable and not string.find(v.prefab,"^trinket_") then return false end
    local x,y,z=v.Transform:GetWorldPosition()
    if y > .12 or y < -.12 or not S.Land(x,z) or car._home:GetDistanceSqToInst(v)>count(S.RADIUS) then return false end
    if not C.Available(v,car) then return false end
    local last=noticed[v]
    if not last or (x-last.x)^2+(z-last.z)^2>.16 then
        noticed[v]={at=GetTime(),x=x,z=z}
        return false
    end
    return GetTime()-last.at>=(forPlant and .35 or S.GRACE)
end
function C.Box(home,b)
    if not ok(b) or not safebox[b.prefab] or b:IsInLimbo() or b:GetDistanceSqToInst(home)>count(S.RADIUS)
        or b:GetCurrentPlatform()~=nil or unsafe(b) or b:HasTag("locked") then return end
    local t=b.components.container
    if t and t.canbeopened and t:CanOpen() and not t:IsOpen() and not t.readonlycontainer
       and not t.restrictedtag then return t end
end
local function same(t,item)
    return t:FindItem(function(other) return other.prefab==item.prefab end)~=nil
end
local function stackroom(t,item)
    return t:FindItem(function(other)
        local c=other.components.stackable
        return c and c:CanStackWith(item) and c:RoomLeft()>0 and not other.components.inventoryitem.islockedinslot
    end)~=nil
end
function C.Boxes(car)
    local home=car._home
    local x,_,z=home.Transform:GetWorldPosition()
    local result={}
    for _,v in ipairs(TheSim:FindEntities(x,0,z,S.RADIUS,{"structure"},{"INLIMBO","FX","burnt"})) do
        if (car._skip[v] or 0)<=GetTime() and C.Box(home,v) then table.insert(result,v) end
    end
    return result
end
function C.Destination(car,boxes,trial)
    local inv=car.components.container
    local best,cost
    for _,b in ipairs(boxes) do
        local c=C.Box(car._home,b)
        if c then
            for i=1,trial and 1 or S.BAYS do
                local v=trial or inv:GetItemInSlot(i)
                if v and same(c,v) and canStore(c,v)>0 then
                    local d=car:GetDistanceSqToInst(b)+(stackroom(c,v) and 0 or 2500)
                    if cost==nil or d<cost or d==cost and b.GUID<best.GUID then best,cost=b,d end
                end
            end
        end
    end
    return best
end
function C.NextLoose(car,boxes)
    local inv,home=car.components.container,car._home
    if not Modes.Has(home,"pickup") or inv:NumItems()>=S.BAYS then return end
    local x,_,z=home.Transform:GetWorldPosition()
    local best,dist
    local overflowing=home.components.container:IsFull()
    for _,v in ipairs(TheSim:FindEntities(x,0,z,S.RADIUS,{"_inventoryitem"},exclusions)) do
        if (car._skip[v] or 0)<=GetTime() and C.Loose(v,car) and canStore(inv,v)>=size(v) then
            local d=car:GetDistanceSqToInst(v)
            if (not dist or d<dist or d==dist and v.GUID<best.GUID)
                and (not overflowing or canStore(home.components.container,v)>0 or C.Destination(car,boxes,v)) then
                best,dist=v,d
            end
        end
    end
    return best
end
function C.Pickup(car,v,forPlant)
    local inv=car.components.container
    if C.Loose(v,car,forPlant) and inv:NumItems()<S.BAYS and canStore(inv,v)>=size(v) then
        local n,tag=size(v),v.prefab
        local pos=v:GetPosition()
        noticed[v]=nil
        if inv:GiveItem(v,nil,pos,false) then
            car:PushEvent("krr_picked",{name=tag,count=n})
            return true
        end
    end
end
-- Supply only what fits. In particular, partial merges cannot orphan a remainder.
local function move(car,slot,b,to)
    local from=car.components.container
    local item=from:GetItemInSlot(slot)
    local n=math.min(size(item),canStore(to,item))
    if n<=0 then return 0 end
    local tag=item.prefab
    local sending=n<size(item) and item.components.stackable:Get(n) or from:RemoveItemBySlot(slot,true)
    if not sending or not sending:IsValid() then return 0 end
    if not to:GiveItem(sending,nil,car:GetPosition(),false) then
        if ok(sending) and not sending.components.inventoryitem:IsHeld() then
            n=n-size(sending)
            if not from:GiveItem(sending,nil,nil,false) and ok(sending) then
                sending.Transform:SetPosition(car.Transform:GetWorldPosition())
                sending.components.inventoryitem:OnDropped(false)
            end
        else
            n=0
        end
    end
    if n>0 then car:PushEvent("krr_delivered",{name=tag,count=n,destination=b}) end
    return n
end
function C.Deliver(car,b)
    local home=car._home
    if car._planting and b~=home then return 0 end
    local t=b==home and b.components.container or C.Box(home,b)
    local n=0
    if t then
        for i=1,S.BAYS do
            local v=car.components.container:GetItemInSlot(i)
            if v and (b==home or same(t,v)) then n=n+move(car,i,b,t) end
        end
    end
    if car.components.container:IsEmpty() then car._planting=nil end
    return n
end
return C
