local S = require("krr/spec")
local B = require("krr/brain")
local M = require("krr/control")
local C = require("krr/cargo")
local P = require("krr/plant")
local Power = rawget(_G,"TENDOU_KEI_API") and require("kei/power/system") or nil
local art = {
    Asset("ANIM","anim/krr_rover.zip"),
    Asset("ANIM","anim/krr_depot.zip"),
    Asset("ANIM","anim/krr_track.zip"),
    Asset("ANIM","anim/ui_chest_3x3.zip"),
}
local function tint(inst)
    if not TheSim or not TheWorld then return end
    local r,_,b=TheSim:GetAmbientColour()
    if r==inst._krrRed and b==inst._krrBlue then return end
    inst._krrRed,inst._krrBlue=r,b
    local day=math.min(1,r/255)
    local amber=math.max(0,r-b)/255
    local a=inst.AnimState
    a:SetSymbolLightOverride("krr_hull",.94*day)
    a:SetSymbolMultColour("krr_hull",.95-.44*amber,.975-.195*amber,1,1)
    a:SetSymbolLightOverride("krr_light",math.max(day,.87))
    a:SetSymbolMultColour("krr_light",.84-.43*amber,.97-.19*amber,1,1)
    if inst.prefab=="krr_rover" then
        a:SetSymbolLightOverride("krr_glass",.84)
        a:SetSymbolMultColour("krr_glass",.59-.40*amber,.73-.20*amber,1,1)
    end
end
local function lighting(inst)
    if TheNet:IsDedicated() then return end
    inst:DoTaskInTime(0,tint)
    inst:DoPeriodicTask(.3,function(o) if not o:IsAsleep() then tint(o) end end)
end
local function setup(inst,n,scale,anim)
    inst.Transform:SetEightFaced()
    inst.Transform:SetRotation(S.ANGLE)
    local a=inst.AnimState
    a:SetBank(n)
    a:SetBuild(n)
    a:SetScale(scale,scale)
    a:SetSymbolLightOverride("krr_light",.89)
    a:PlayAnimation(anim,true)
end
local function main(n,scale)
    local inst=CreateEntity()
    inst.entity:AddTransform()
    inst.entity:AddAnimState()
    inst.entity:AddDynamicShadow()
    inst.entity:AddSoundEmitter()
    inst.entity:AddNetwork()
    setup(inst,n,scale,"idle")
    lighting(inst)
    return inst
end
local function valid(v) return v and v:IsValid() end
local function report(o)
    local h=o._home or o
    if not valid(h) then return nil end
    if not Power then return "请和凯伊工业革命版一起启用，接入电网后即可工作。" end
    local c=h._car
    if not valid(c) then return "正在绑定拾遗号。" end
    local state=M.Label(M.State(h,h._joules>=S.CAPACITY-.001))
    local n=c.components.container:NumItems()
    local desc=string.format("%s　电量 %d%%　货盒 %d/%d",state or "待命",math.floor(100*h._joules/S.CAPACITY+.5),n,S.BAYS)
    if o==h then
        desc=desc..string.format("\n暂存 %d/9　当前 %d W　半径 5 块地皮",o.components.container:NumItems(),o._supplied and o.kei_power_consumption or 0)
    end
    return desc
end
local function rails()
    local inst=CreateEntity()
    inst.entity:AddTransform()
    inst.entity:AddAnimState()
    inst.entity:AddNetwork()
    inst:AddTag("FX")
    inst:AddTag("NOCLICK")
    inst.persists=false
    setup(inst,"krr_track",S.BAY_SCALE,"idle")
    inst.AnimState:SetLayer(LAYER_BACKGROUND)
    inst.AnimState:SetSortOrder(2)
    lighting(inst)
    inst.entity:SetPristine()
    return inst
end
local function rover()
    local inst=main("krr_rover",S.CAR_SCALE)
    inst.persists=false
    MakeCharacterPhysics(inst,65,.41)
    -- Native locomotion rounds intermediate corners by twice this value.
    -- Keep the actual collision hull, turn more precisely at wall ends.
    inst:SetPhysicsRadiusOverride(.10)
    inst.Physics:SetCollisionMask(COLLISION.WORLD,COLLISION.OBSTACLES,COLLISION.SMALLOBSTACLES)
    inst.DynamicShadow:SetSize(2*S.CAR_SCALE,1.5*S.CAR_SCALE)
    inst:AddTag("NOBLOCK")
    inst:AddTag("notraptrigger")
    inst:AddTag("krr_car")
    inst:AddTag("ignorewalkableplatforms")
    inst.AnimState:Hide("loaded")
    inst.entity:SetPristine()
    if not TheWorld.ismastersim then return inst end
    inst:AddComponent("inspectable")
    inst.components.inspectable.getspecialdescription=report
    inst:AddComponent("container")
    inst.components.container:WidgetSetup("krr_rover")
    inst.components.container.canbeopened=false
    inst:AddComponent("locomotor")
    local m=inst.components.locomotor
    m.walkspeed=S.SPEED
    m.runspeed=S.SPEED
    m:SetAllowPlatformHopping(false)
    m:SetTriggersCreep(false)
    m.pathcaps={allowocean=false,ignorewalls=false}
    inst:ListenForEvent("locomote",function(car)
        if m.wantstomoveforward and m.dest then m:WalkForward() end
    end)
    inst:ListenForEvent("onremove",function(car)
        C.Release(car._target,car)
        local h=car._home
        if valid(h) and not h._removing and h._car==car then
            car.components.container:DropEverything()
            h._car=nil
            h:DoTaskInTime(.1,function(v) if not v._removing then v:KrrBind() end end)
        end
    end)
    return inst
end
local function bind(home,ents)
    if home._removing or valid(home._car) then return end
    home.Transform:SetRotation(S.ANGLE)
    local x,y,z=home.Transform:GetWorldPosition()
    if not valid(home._pad) then home._pad=SpawnPrefab("krr_track") end
    home._pad.Transform:SetPosition(x,0,z)
    home._pad.Transform:SetRotation(S.ANGLE)
    B.Attach(home,SpawnPrefab("krr_rover"),home._saved,ents)
    home._saved=nil
    if Power then Power.RefreshAll(0) end
end
local function remove(home)
    if home._removing then return end
    home._removing=true
    if home.components.container then
        home.components.container:Close()
        home.components.container:DropEverything()
    end
    if valid(home._car) then
        home._car.components.locomotor:Stop()
        home._car.components.container:DropEverything()
        home._car:Remove()
    end
    if valid(home._pad) then home._pad:Remove() end
end
local function onbuilt(home)
    local x,_,z=TheWorld.Map:GetTileCenterPoint(home.Transform:GetWorldPosition())
    home.Transform:SetPosition(x,0,z)
    home.Transform:SetRotation(S.ANGLE)
    home.SoundEmitter:PlaySound("dontstarve/common/chest_craft")
    home._placed=GetTime()+.7
    home._clip="place"
    home.AnimState:PlayAnimation("place",false)
end
local function onsave(home,data)
    data.joules=home._joules
    data.modes=home._krr_flags:value()
    local refs=Power and Power.SaveConnections(home,data) or {}
    P.Save(home,data,refs)
    local car=home._car
    if valid(car) then
        local cargo,items=car.components.container:OnSave()
        local x,_,z=car.Transform:GetWorldPosition()
        data.rover={x=x,z=z,parked=home._parked,items=cargo,planting=car._planting}
        for _,v in ipairs(items or {}) do table.insert(refs,v) end
    elseif home._saved then data.rover=home._saved end
    return refs
end
local function onload(home,data)
    if data then
        M.Load(home,data.modes)
        home._joules=math.clamp(data.joules or 0,0,S.CAPACITY)
        home._saved=data.rover
    end
    home.Transform:SetRotation(S.ANGLE)
end
local function restore(home,ents,data)
    P.Restore(home,ents,data)
    home:KrrBind(ents)
    if Power then Power.LoadConnections(home,ents,data) end
end
local function powered(home,active)
    if home._supplied~=active then
        home._supplied=active
        home._kei_powered:set(active)
        B.Update(home)
    end
end
local function tick(home,dt)
    if home._parked and home.kei_power_consumption==S.CHARGE then
        home._joules=math.min(S.CAPACITY,home._joules+dt*S.CHARGE)
        if S.CAPACITY-home._joules<.0001 then home._joules=S.CAPACITY end
        B.Update(home)
    end
end
local function remaining(home)
    return home.kei_power_consumption==S.CHARGE and (S.CAPACITY-home._joules)/S.CHARGE or math.huge
end
local function depot()
    local inst=main("krr_depot",S.BAY_SCALE)
    inst.DynamicShadow:SetSize(2.35,1.14)
    inst:SetPhysicsRadiusOverride(.58)
    MakeObstaclePhysics(inst,.58)
    inst.Physics:SetDontRemoveOnSleep(true)
    inst:AddTag("structure")
    inst:AddTag("krr_dock")
    inst:AddTag("kei_power_device")
    inst:AddTag("kei_power_consumer")
    inst:AddTag("kei_power_node")
    inst.kei_power_device=inst
    inst.kei_power_node_type="device"
    M.Init(inst)
    inst._kei_powered=net_bool(inst.GUID,"krr_depot.power","krrpowerdirty")
    inst.entity:SetPristine()
    if not TheWorld.ismastersim then return inst end
    inst:AddComponent("inspectable")
    inst.components.inspectable.getspecialdescription=report
    inst:AddComponent("container")
    M.Load(inst)
    inst.components.container:WidgetSetup("krr_depot")
    inst.components.container.onanyopenfn=function(h) M.Publish(h,S.CAPACITY) end
    inst:ListenForEvent("krr_modechanged",function(h) M.Publish(h,S.CAPACITY) end)
    inst:AddComponent("lootdropper")
    inst:AddComponent("workable")
    inst.components.workable:SetWorkAction(ACTIONS.HAMMER)
    inst.components.workable:SetWorkLeft(3)
    inst.components.workable:SetOnFinishCallback(function(home)
        remove(home)
        home.components.lootdropper:DropLoot()
        home:Remove()
    end)
    inst._parked=true
    inst._supplied=false
    inst._joules=0
    inst.kei_power_generation=0
    inst.kei_power_work_signal=true
    inst.kei_power_consumption=S.CHARGE
    inst.kei_power_battery_capacity=0
    inst.kei_power_battery_level=0
    inst.SetPowerState=powered
    inst.GetPowerWorkRemaining=remaining
    inst.OnPowerTick=tick
    inst.KrrBind=bind
    inst.OnSave=onsave
    inst.OnLoad=onload
    inst.OnLoadPostPass=restore
    inst:ListenForEvent("onbuilt",onbuilt)
    inst:ListenForEvent("onremove",remove)
    if Power then Power.RegisterDevice(inst) end
    inst:DoTaskInTime(0,function(home) home:KrrBind() end)
    inst:DoPeriodicTask(S.INTERVAL,B.Tick)
    return inst
end
local function showpad(inst)
    local tray=CreateEntity()
    tray.entity:AddTransform()
    tray.entity:AddAnimState()
    tray:AddTag("NOCLICK")
    tray:AddTag("CLASSIFIED")
    tray:AddTag("placer")
    tray.persists=false
    setup(tray,"krr_track",S.BAY_SCALE,"idle")
    tray.AnimState:SetLayer(LAYER_BACKGROUND)
    tray.AnimState:SetSortOrder(2)
    tray.entity:SetParent(inst.entity)
    inst.components.placer:LinkEntity(tray)
    inst.components.placer.snap_to_tile=true
    inst.components.placer.onupdatetransform=function(o)
        o.Transform:SetRotation(S.ANGLE)
        tray.Transform:SetRotation(0)
    end
end
return Prefab("krr_rover",rover,art), Prefab("krr_track",rails,art),
    Prefab("krr_depot",depot,art,{"krr_rover","krr_track"}),
    MakePlacer("krr_depot_placer","krr_depot","krr_depot","idle",false,false,false,S.BAY_SCALE,nil,"eight",showpad)
