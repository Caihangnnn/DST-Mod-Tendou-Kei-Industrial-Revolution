-- The station owns this task and one non-persistent rover. No client-side
-- mutations. Movement goes through the game's ground locomotor / pathfinder.
local S = require("krr/spec")
local C = require("krr/cargo")
local W = require("krr/work")
local M = require("krr/control")
local P = require("krr/plant")
local B = {}
local job=W.Job
local function valid(o) return o and o:IsValid() end
local function play(o,name,loop)
    if o._clip~=name then
        o._clip=name
        o.AnimState:PlayAnimation(name,loop~=false)
    end
end
local function set(car,mode,clip,loop)
    car._mode=mode
    play(car,clip,loop)
end
local function stop(car)
    car.components.locomotor:Stop()
    car.Physics:Stop()
end
local function leave(car)
    C.Release(car._target,car)
    car._target=nil
    car._action=nil
    car._press,car._pending,car._plot=nil,nil,nil
    car._next=nil
    car._deadline=nil
    car._viaX,car._viaZ,car._retried=nil,nil,nil
    car._performed=nil
    car._duration=nil
end
local function payload(car)
    if car.components.container:IsEmpty() then car.AnimState:Hide("loaded") else car.AnimState:Show("loaded") end
end
local function door(home)
    local x,_,z=home.Transform:GetWorldPosition()
    return S.Parking(x,z)
end
local function park(car)
    stop(car)
    leave(car)
    local home=car._home
    local x,z=door(home)
    car.Physics:Teleport(x,0,z)
    car.Transform:SetRotation(S.ANGLE)
    home._parked=true
    local n=C.Deliver(car,home)
    payload(car)
    set(car,"parked",home._supplied and "charge" or "wait")
    car._next=GetTime()+S.PATROL
    car:PushEvent("krr_parked",{count=n})
end
function B.Update(home)
    M.Publish(home,S.CAPACITY)
    local wants=home._parked and home._joules<S.CAPACITY-.0001
    home.kei_power_consumption=wants and S.CHARGE or S.IDLE
    local power=home._supplied
    local mode=not power and "idle" or wants and "working" or "power"
    if home._placed and GetTime()<home._placed then return end
    play(home,mode)
    if valid(home._pad) then play(home._pad,mode) end
    local level=math.floor(5*home._joules/S.CAPACITY+.00001)
    if home._lit~=level then
        for i=1,5 do
            if level>=i then
                home.AnimState:Show("gauge_"..i)
                home.AnimState:Show("side_"..i)
            else
                home.AnimState:Hide("gauge_"..i)
                home.AnimState:Hide("side_"..i)
            end
        end
        home._lit=level
    end
    local car=home._car
    if valid(car) and car._mode=="parked" then
        play(car,not power and "wait" or not car.components.container:IsEmpty() and "wait"
            or wants and "charge" or "idle")
    end
end
local function go(car,x,z)
    local m=car.components.locomotor
    m:GoToPoint(Vector3(x,0,z),nil,false)
    if m.dest then m.arrive_dist=.105 end
end
-- DST's wall paths do not account for round building colliders. Skirt the
-- charging cabinet on a trip across it, especially when starting on the rail.
local function aroundBase(car,x,z)
    local a,_,b=car.Transform:GetWorldPosition()
    local ox,_,oz=car._home.Transform:GetWorldPosition()
    local dx,dz=x-a,z-b
    local len=dx*dx+dz*dz
    if len<1.3 then return end
    local u=((ox-a)*dx+(oz-b)*dz)/len
    if u<=0 or u>=1 or (a+u*dx-ox)^2+(b+u*dz-oz)^2>1.06^2 then return end
    local side=(a+x-2*ox)<0 and -1 or 1
    local caps=car.components.locomotor.pathcaps
    local pf=TheWorld.Pathfinder
    for i=1,2 do
        local X,Z=ox+1.68*side,oz+.46
        if S.Land(X,Z) and pf:IsClear(a,0,b,X,0,Z,caps) and pf:IsClear(X,0,Z,x,0,z,caps) then
            return X,Z
        end
        side=-side
    end
end
local function drive(car,x,z)
    car._dx,car._dz=x,z
    car._motion=GetTime()
    car._last=car:GetPosition()
    car._viaX,car._viaZ=aroundBase(car,x,z)
    go(car,car._viaX or x,car._viaZ or z)
end
local function taking(mode) return mode=="pickup" or mode=="seed" end
local function travel(car,mode,obj,extra)
    local home=car._home
    leave(car)
    home._parked=false
    car._target=obj
    if mode=="plant" then car._plot=extra else car._press=extra end
    if taking(mode) or job(mode) then C.Claim(obj,car) end
    set(car,mode,"roll")
    local x,_,z=obj.Transform:GetWorldPosition()
    if mode=="home" then x,z=door(home)
    elseif mode=="plant" then x,z=extra.pt.x,extra.pt.z end
    drive(car,x,z)
    car._deadline=GetTime()+math.max(9,math.sqrt(car:GetDistanceSqToPoint(x,0,z))*1.8+5)
end
local function wake(car,kind,target,extra)
    car._target,car._pending=target,kind
    if kind=="plant" then
        car._plot=extra
    else
        car._press=extra
        C.Claim(target,car)
    end
    set(car,"wake","wake",false)
    car._next=GetTime()+.8
end
local function begin(home)
    local car=home._car
    if P.Carry(car) then
        local plot=P.Plot(car)
        if plot then wake(car,"plant",home,plot) end
        return
    end
    if not car.components.container:IsEmpty() then
        local b=C.Destination(car,C.Boxes(car))
        if b then travel(car,"store",b) end
        return
    end
    -- Clear loose wood from the planting tile before fetching a seed.
    if M.Has(home,"pickup") then
        local loose=C.NextLoose(car,C.Boxes(car))
        if loose then return wake(car,"pickup",loose) end
    end
    local fresh=P.Fresh(car)
    if fresh then return wake(car,"seed",fresh) end
    local v,plot=P.Stock(car,true)
    if not v then
        local target,k,press=W.Next(car)
        if target then return wake(car,k,target,press) end
        v,plot=P.Stock(car,false)
    end
    if v and P.Load(car,v) then
        payload(car)
        wake(car,"plant",home,plot)
    end
end
local function plan(car)
    local home=car._home
    stop(car)
    leave(car)
    payload(car)
    if home._supplied and home._joules>S.CAPACITY*S.RESERVE then
        if P.Carry(car) then
            local nextSeed=P.Fresh(car)
            if nextSeed then return travel(car,"seed",nextSeed) end
            local plot=P.Plot(car)
            if plot then return travel(car,"plant",home,plot) end
            return travel(car,"home",home)
        end
        local empty=car.components.container:IsEmpty()
        local boxes=(not empty or M.Has(home,"pickup")) and C.Boxes(car) or {}
        local b=not empty and C.Destination(car,boxes)
        local v=C.NextLoose(car,boxes)
        if v and (not b or car:GetDistanceSqToInst(v)<math.max(12,car:GetDistanceSqToInst(b)*1.25)) then
            return travel(car,"pickup",v)
        end
        if b then return travel(car,"store",b) end
        if v then return travel(car,"pickup",v) end
        if empty then
            local fresh=P.Fresh(car)
            if fresh then return travel(car,"seed",fresh) end
            if P.Stock(car,true) then return travel(car,"home",home) end
            local obj,kind,press=W.Next(car)
            if obj then return travel(car,kind,obj,press) end
        end
    end
    return travel(car,"home",home)
end
local function skip(car)
    if car._plot then P.Reject(car,car._plot.pt)
    elseif car._target then car._skip[car._target]=GetTime()+15 end
    plan(car)
end
local function reach(car,v)
    if not valid(v) then return false end
    local x,_,z=car.Transform:GetWorldPosition()
    local X,_,Z=v.Transform:GetWorldPosition()
    return TheWorld.Pathfinder:IsClear(x,0,z,X,0,Z,{allowocean=false,ignorewalls=false})
end
-- Only play a lid motion when the transfer has actually succeeded.
-- No fake opener, locks, inventory UI, or privileged access to containers.
local function acknowledge(b)
    local c=b.components.container
    if not c or c:IsOpen() or not b.AnimState then return end
    if b.prefab=="treasurechest" or b.prefab=="dragonflychest" then
        b.AnimState:PlayAnimation("open",false)
        if b.SoundEmitter then b.SoundEmitter:PlaySound(b.skin_open_sound or "dontstarve/wilson/chest_open") end
        b:DoTaskInTime(.54,function(box)
            if box.components.container and not box.components.container:IsOpen()
                and not box:HasTag("burnt") and box.AnimState:IsCurrentAnimation("open") then
                box.AnimState:PlayAnimation("close",false)
                box.AnimState:PushAnimation("closed",false)
                if box.SoundEmitter then box.SoundEmitter:PlaySound(box.skin_close_sound or "dontstarve/wilson/chest_close") end
            end
        end)
    end
end
local function swing(car,now)
    -- Restart the same 24-frame clamp animation, including consecutive hits.
    C.Claim(car._target,car)
    car._performed=nil
    car._clip=nil
    set(car,"handling","collect",false)
    car._next=now+S.STRIKE
    car._duration=now+S.CYCLE
end
local function work(car,now)
    local home,kind,v=car._home,car._action,car._target
    -- Recheck before the impact, not only at dispatch. No late hit after an
    -- operator turns a mode off or another player harvests the same node.
    if not home._supplied or home._joules<=S.CAPACITY*S.RESERVE or not M.Enabled(home,kind) then
        return plan(car)
    end
    if car._performed~="done" then
        if not W.Can(car,v,kind,car._press) then return plan(car) end
        if car:GetDistanceSqToInst(v)>(W.Range(v)+.18)^2 or not reach(car,v) then return skip(car) end
        if not car._performed and now>=car._next then
            car._performed=W.Strike(car,v,kind)
            if car._performed=="skip" then return skip(car) end
        end
    end
    if now>=car._duration then
        if car._performed=="more" then return swing(car,now) end
        if kind=="chop" and W.Can(car,v,"dig") then return travel(car,"dig",v) end
        if M.Has(home,"pickup") or kind~="mine" and M.Has(home,"plant") then
            leave(car)
            set(car,"settle","idle")
            car._next=now
            car._duration=now+S.SETTLE
        else
            plan(car)
        end
    end
end
local function settle(car,now)
    local home=car._home
    if not home._supplied or home._joules<=S.CAPACITY*S.RESERVE or not (M.Has(home,"pickup") or M.Has(home,"plant"))
        or now>=car._duration then return plan(car) end
    if now>=car._next then
        car._next=now+.35
        if M.Has(home,"pickup") then
            P.Observe(car)
            local v=C.NextLoose(car,C.Boxes(car))
            if v then return travel(car,"pickup",v) end
        else
            local seed=P.Fresh(car)
            if seed then return travel(car,"seed",seed) end
        end
    end
end
local function perform(car,now)
    if job(car._action) then return work(car,now) end
    local v=car._target
    local a=car._action
    if not car._performed and now>=car._next then
        car._performed=true
        local distance=valid(v) and car:GetDistanceSqToInst(v) or math.huge
        if a=="plant" then
            P.Plant(car,car._plot)
        elseif taking(a) then
            if distance<=1.45 and reach(car,v) and car._home._supplied and car._home._joules>S.CAPACITY*S.RESERVE then
                if a=="seed" then P.Pick(car,v) else C.Pickup(car,v) end
            end
            C.Release(v,car)
        elseif distance<=2.25 and reach(car,v) then
            local n=C.Deliver(car,v)
            if n==0 then car._skip[v]=now+8 else
                acknowledge(v)
            end
        end
        payload(car)
    end
    if now>=car._duration then plan(car) end
end
local function move(car,now)
    local mode=car._mode
    local obj,home=car._target,car._home
    if mode~="home" and (not home._supplied or home._joules<=S.CAPACITY*S.RESERVE) then
        stop(car)
        return travel(car,"home",home)
    end
    if job(mode) and not W.Can(car,obj,mode,car._press) then return plan(car) end
    if taking(mode) and not C.Loose(obj,car,mode=="seed") then return plan(car) end
    if mode=="plant" and (not M.Has(home,"plant") or not P.Carry(car)) then return plan(car) end
    if mode=="store" and not C.Box(home,obj) then return plan(car) end
    local x,_,z=car.Transform:GetWorldPosition()
    local d2=(x-car._dx)^2+(z-car._dz)^2
    if car._viaX and (x-car._viaX)^2+(z-car._viaZ)^2<.29^2 then
        car._viaX,car._viaZ=nil,nil
        stop(car)
        go(car,car._dx,car._dz)
    end
    local close=job(mode) and W.Range(obj) or mode=="home" and .225 or mode=="store" and 1.22 or 1.03
    if d2<=close*close then
        if mode=="home" then return park(car) end
        if mode=="plant" then
            if not P.Reach(car,car._plot) then return skip(car) end
        elseif not reach(car,obj) then return skip(car) end
        stop(car)
        car:FacePoint(car._dx,0,car._dz)
        car._action=mode
        if job(mode) then return swing(car,now) end
        local isTaking=taking(mode)
        set(car,"handling",isTaking and "collect" or "deliver",false)
        car._next=now+(isTaking and .4 or .43)
        car._duration=now+(isTaking and .8 or .94)
        return
    end
    if car:GetDistanceSqToPoint(car._last)>.075 then
        car._last=car:GetPosition()
        car._motion=now
    end
    if now>car._deadline or now-car._motion>2.5 then
        if mode~="home" then return skip(car) end
        stop(car)
        leave(car)
        set(car,"blocked","wait")
        car._next=now+3
    elseif not car._retried and now-car._motion>1 then
        car._retried=true
        stop(car)
        drive(car,car._dx,car._dz)
    elseif not car.components.locomotor.dest then
        go(car,car._viaX or car._dx,car._viaZ or car._dz)
    end
end
function B.Tick(home)
    local car=home._car
    if not valid(car) or home._removing then return end
    B.Update(home)
    local now=GetTime()
    if car._mode=="parked" then
        if car._next and now<car._next then return end
        car._next=now+S.PATROL
        if not car.components.container:IsEmpty() then
            C.Deliver(car,home)
            payload(car)
        end
        if not home:IsAsleep() and home._supplied and home._joules>=S.CAPACITY-.001 then begin(home) end
    elseif car._mode=="wake" then
        if not home._supplied then return park(car) end
        if now>=car._next then
            local kind,v=car._pending,car._target
            if kind=="plant" and M.Has(home,"plant") and P.Carry(car) then
                travel(car,kind,v,car._plot)
            elseif taking(kind) and C.Loose(v,car,kind=="seed") or job(kind) and W.Can(car,v,kind,car._press) then
                travel(car,kind,v,car._press)
            else park(car) end
        end
    elseif car._mode=="blocked" then
        if now>=car._next then travel(car,"home",home) end
    else
        home._joules=math.max(0,home._joules-S.INTERVAL*S.DRIVE)
        if car._mode=="handling" then perform(car,now)
        elseif car._mode=="settle" then settle(car,now)
        elseif car._mode=="resume" then plan(car)
        else move(car,now) end
    end
end
function B.Attach(home,car,saved,newents)
    home._car=car
    car._home=home
    car._skip=setmetatable({}, {__mode="k"})
    local x,z=door(home)
    if saved and saved.items then
        car.components.container:OnLoad(saved.items,newents)
        car._planting=saved.planting
        P.Carry(car)
    end
    if saved and not saved.parked and saved.x and saved.z and S.Land(saved.x,saved.z)
        and (saved.x-x)^2+(saved.z-z)^2<(S.RADIUS+12)^2 then
        car.Physics:Teleport(saved.x,0,saved.z)
        home._parked=false
        set(car,"resume","idle")
    else
        park(car)
    end
    payload(car)
    B.Update(home)
end
return B
