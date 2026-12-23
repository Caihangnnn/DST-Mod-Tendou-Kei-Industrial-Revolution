-- All seeds remain real inventory items. The only ways to start a sowing
-- trip are an observed tree drop or one item from the bound station.
local S=require("krr/spec")
local M=require("krr/control")
local C=require("krr/cargo")
local P={}
local seedTypes={pinecone=true,acorn=true,twiggy_nut=true,palmcone_seed=true}
local fromTree={evergreen="pinecone",evergreen_sparse="pinecone",deciduoustree="acorn",twiggytree="twiggy_nut"}
local seedlings={pinecone_sapling=true,acorn_sapling=true,twiggy_nut_sapling=true,palmcone_sapling=true}
local function seed(v)
    return v and v:IsValid() and seedTypes[v.prefab] and v.components.deployable
        and v.components.deployable:GetDeployMode()==DEPLOYMODE.PLANT
        and v.components.inventoryitem and not v.components.inventoryitem.islockedinslot
        and not v:HasTag("fire") and not v:HasTag("smolder")
end
local function remember(h,x,z,kind)
    if not h._gaps then h._gaps={} end
    for i,g in ipairs(h._gaps) do
        if (g.x-x)^2+(g.z-z)^2<.16 then return end
    end
    if #h._gaps>=S.MAX_GAPS then table.remove(h._gaps,1) end
    table.insert(h._gaps,{x=x,z=z,kind=kind})
    h._plantRetry,h._plantIdle=nil,nil
end
function P.Work(car,v,action,workable)
    local h=car._home
    local x,_,z=v.Transform:GetWorldPosition()
    local kind=fromTree[v.prefab]
    if action=="chop" then
        local function drop(_,data)
            if data and seed(data.loot) then C.Track(h,data.loot,S.FRESH_TIME) end
        end
        car:ListenForEvent("loot_prefab_spawned",drop,v)
        workable:WorkedBy(car,1)
        car:RemoveEventCallback("loot_prefab_spawned",drop,v)
        if v:IsValid() and v:HasTag("stump") then remember(h,x,z,kind) end
    else
        workable:WorkedBy(car,1)
        if not v:IsValid() then remember(h,x,z,kind) end
    end
end
function P.Save(h,data,refs)
    if h._gaps and #h._gaps>0 then data.gaps=h._gaps end
    for v,expiry in pairs(h._fresh or {}) do
        local left=expiry-GetTime()
        if left>0 and seed(v) and v.persists and not v.components.inventoryitem:IsHeld() then
            data.drops=data.drops or {}
            table.insert(data.drops,{id=v.GUID,ttl=left})
            table.insert(refs,v.GUID)
        end
    end
end
function P.Restore(h,ents,data)
    if not data then return end
    h._gaps=data.gaps
    for _,d in ipairs(data.drops or {}) do
        local v=ents[d.id] and ents[d.id].entity
        if seed(v) and d.ttl>0 then C.Track(h,v,math.min(d.ttl,S.FRESH_TIME)) end
    end
end
-- Precompute a turf-centred orchard, nearest sites first. Leave a lane
-- beyond the rails, including the first turf in front of the cabinet.
local grid={}
local n=math.floor(S.RADIUS/S.TREE_SPACING)
for i=-n,n do
    for j=-n,n do
        local d=i*i+j*j
        if d>0 and d<=n*n and not (i==0 and j>0) then
            table.insert(grid,{x=i*S.TREE_SPACING,z=j*S.TREE_SPACING,d=d})
        end
    end
end
table.sort(grid,function(a,b)
    if a.d~=b.d then return a.d<b.d end
    if a.z~=b.z then return a.z<b.z end
    return a.x<b.x
end)
local near={}
for _,r in ipairs({2.12,3.1}) do
    for i=0,11 do
        local a=i*PI/6
        table.insert(near,{x=r*math.cos(a),z=r*math.sin(a)})
    end
end
local areaTags={"tree","plant","structure","wall","fence","soil","krr_dock"}
local excluded={"INLIMBO","FX","DECOR","placer"}
local function crowded(pt)
    for _,v in ipairs(TheSim:FindEntities(pt.x,0,pt.z,S.TREE_SPACING-.01,nil,excluded,areaTags)) do
        local d=v:GetDistanceSqToPoint(pt)
        if seedlings[v.prefab] or v:HasTag("tree") and not v:HasTag("stump")
            or v:HasTag("structure") and d<2.6^2
            or (v:HasTag("wall") or v:HasTag("fence") or v:HasTag("soil")) and d<2^2 then return true end
    end
end
function P.Reject(car,pt)
    if not car._missed then car._missed={} end
    table.insert(car._missed,{x=pt.x,z=pt.z,untiltime=GetTime()+30})
end
local function allowed(car,v,pt)
    local h=car._home
    local hx,_,hz=h.Transform:GetWorldPosition()
    local x,z=pt.x,pt.z
    local d=(x-hx)^2+(z-hz)^2
    if d>S.RADIUS^2+.001 or d<3.5^2 or math.abs(x-hx)<1.35 and z>hz and z-hz<7 then return false end
    local map=TheWorld.Map
    if not S.Land(x,z) or map:GetTileAtPoint(x,0,z)==WORLD_TILES.FARMING_SOIL
        or RoadManager and RoadManager:IsOnRoad(x,0,z) or map:IsGroundTargetBlocked(pt,.45)
        or not v.components.deployable:CanDeploy(pt,nil,car) or crowded(pt) then return false end
    if car._missed then
        for i=#car._missed,1,-1 do
            local a=car._missed[i]
            if a.untiltime<GetTime() then table.remove(car._missed,i)
            elseif (x-a.x)^2+(z-a.z)^2<1 then return false end
        end
    end
    return true
end
local function site(car,v)
    local h=car._home
    if not M.Has(h,"plant") or not seed(v) or (h._plantRetry or 0)>GetTime() then return end
    local function try(x,z,gap)
        local pt=Vector3(x,0,z)
        if allowed(car,v,pt) then return {pt=pt,gap=gap} end
    end
    if h._gaps then
        -- An operator may have replaced the missing tree since the last visit.
        for i=#h._gaps,1,-1 do
            local g=h._gaps[i]
            for _,e in ipairs(TheSim:FindEntities(g.x,0,g.z,1.65,nil,excluded,{"tree","plant"})) do
                if seedlings[e.prefab] or e:HasTag("tree") and not e:HasTag("stump") then
                    table.remove(h._gaps,i)
                    break
                end
            end
        end
        for _,g in ipairs(h._gaps) do
            local plot=try(g.x,g.z,g)
            if plot then return plot end
        end
        for _,g in ipairs(h._gaps) do
            for _,offset in ipairs(near) do
                local plot=try(g.x+offset.x,g.z+offset.z,g)
                if plot then return plot end
            end
        end
    end
    local x,_,z=h.Transform:GetWorldPosition()
    for _,cell in ipairs(grid) do
        local plot=try(x+cell.x,z+cell.z)
        if plot then return plot end
    end
    h._plantIdle,h._plantRetry=20,GetTime()+6
end
-- A planting payload has its own purpose. Do not treat a seed
-- borrowed from the station as normal cargo or supply any other chest.
function P.Carry(car)
    if car._planting then
        local v=car.components.container:GetItemInSlot(1)
        if seed(v) then return v end
        car._planting=nil
    end
end
function P.Observe(car)
    local h=car._home
    if h._fresh and M.Has(h,"plant") then
        -- Notice stationary drops during the same settling period as the logs.
        for v in pairs(h._fresh) do C.Loose(v,car,true) end
    end
end
function P.Fresh(car)
    local h,inv=car._home,car.components.container
    if not M.Has(h,"plant") or not h._fresh then return end
    local carrying=P.Carry(car)
    if not inv:IsEmpty() and (not carrying or car._planting~="fresh") then return end
    local best,dist
    for v,untiltime in pairs(h._fresh) do
        if untiltime>GetTime() and (car._skip[v] or 0)<=GetTime() and seed(v)
            and (not carrying or carrying.prefab==v.prefab and carrying.components.stackable:RoomLeft()>0
                 and carrying.components.stackable:CanStackWith(v))
            and C.Loose(v,car,true) then
            local d=car:GetDistanceSqToInst(v)
            if not dist or d<dist or d==dist and v.GUID<best.GUID then best,dist=v,d end
        end
    end
    if not best then return end
    if carrying or site(car,best) then return best end
    -- When all soil is obstructed, pickup mode may still collect the seeds
    -- into the depot. They retain the special cargo route, never a chest.
    if M.Has(h,"pickup") and h.components.container:CanTakeItemInSlot(best)
        and h.components.container:CanAcceptCount(best,1)>0 then return best end
end
function P.Pick(car,v)
    local held=P.Carry(car)
    if not seed(v) or not car.components.container:IsEmpty()
        and not (held and car._planting=="fresh" and held.components.stackable:CanStackWith(v)
            and held.components.stackable:RoomLeft()>=v.components.stackable:StackSize()) then return end
    if C.Pickup(car,v,true) then
        car._planting="fresh"
        car._home._plantIdle=nil
        return true
    end
end
local function stock(h,kind)
    local inv=h.components.container
    for i=1,inv.numslots do
        local item=inv:GetItemInSlot(i)
        if seed(item) and (not kind or item.prefab==kind) then return item end
    end
end
function P.Stock(car,replaceOnly)
    local h=car._home
    if not M.Has(h,"plant") or not car.components.container:IsEmpty() or (h._plantRetry or 0)>GetTime()
        or replaceOnly and not (h._gaps and #h._gaps>0) then return end
    local v=stock(h)
    if not v then h._plantIdle=19 return end
    -- Do not withdraw station stock while a newly felled tree is settling.
    for drop,ttl in pairs(h._fresh or {}) do
        if ttl>GetTime() and seed(drop) and not drop.components.inventoryitem:IsHeld()
            and drop:GetDistanceSqToInst(h)<=S.RADIUS^2 and (car._skip[drop] or 0)<=GetTime() then return end
    end
    local plot=site(car,v)
    if not plot or replaceOnly and not plot.gap then return end
    if plot.gap and plot.gap.kind~=v.prefab then v=stock(h,plot.gap.kind) or v end
    return v,plot
end
local function putBack(owner,unit)
    if unit and unit:IsValid() and not unit.components.inventoryitem:IsHeld()
        and not owner.components.container:GiveItem(unit,nil,nil,false)
        and unit:IsValid() and not unit.components.inventoryitem:IsHeld() then
        unit.Transform:SetPosition(owner.Transform:GetWorldPosition())
        unit.components.inventoryitem:OnDropped(false)
    end
end
function P.Load(car,v)
    local h,inv=car._home,car.components.container
    if not h._parked or not inv:IsEmpty() or not seed(v) or not M.Has(h,"plant")
        or not h.components.container:GetItemSlot(v) or car:GetDistanceSqToInst(h)>4 then return end
    local unit=h.components.container:RemoveItem(v,false)
    if not unit then return end
    if not inv:GiveItem(unit,1,nil,false) then putBack(h,unit) return end
    car._planting="stock"
    h._plantIdle=nil
    car:PushEvent("krr_loadedseed",{name=unit.prefab})
    return true
end
function P.Plot(car)
    local v=P.Carry(car)
    if v then return site(car,v) end
end
function P.Reach(car,plot)
    local a=car:GetPosition()
    local b=plot.pt
    return car:GetDistanceSqToPoint(b)<=1.5^2
        and TheWorld.Pathfinder:IsClear(a.x,0,a.z,b.x,0,b.z,car.components.locomotor.pathcaps)
end
function P.Plant(car,plot)
    local h=car._home
    local v=P.Carry(car)
    if not v or not M.Has(h,"plant") or not h._supplied or h._joules<=S.CAPACITY*S.RESERVE then return end
    local pt=plot.pt
    if not P.Reach(car,plot) or not allowed(car,v,pt) then P.Reject(car,pt) return end
    local name,source=v.prefab,car._planting
    local unit=car.components.container:RemoveItem(v,false)
    if not unit then return end
    if not unit.components.deployable:Deploy(pt,car) then
        putBack(car,unit)
        P.Reject(car,pt)
        return
    end
    if plot.gap then
        for i,g in ipairs(h._gaps) do
            if g==plot.gap then table.remove(h._gaps,i) break end
        end
    end
    h._plantIdle=nil
    P.Carry(car)
    car:PushEvent("krr_planted",{seed=name,source=source,x=pt.x,z=pt.z,replacement=plot.gap~=nil})
    return true
end
return P
