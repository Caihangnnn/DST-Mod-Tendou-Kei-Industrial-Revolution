-- Select world resources by identity, never by the MINE/CHOP tag alone.
-- The published output pointer is the only exception for special deposits.
local S=require("krr/spec")
local C=require("krr/cargo")
local M=require("krr/control")
local P=require("krr/plant")
local W={}
local trees={evergreen=true,evergreen_sparse=true,twiggytree=true,deciduoustree=true}
local rocks={rock1=true,rock2=true,rock_moon=true,rock_ice=true,moonglass_rock=true}
for _,base in ipairs({"rock_flintless","stalagmite","stalagmite_tall"}) do
    rocks[base]=true
    for _,suffix in ipairs({"_full","_med","_low"}) do rocks[base..suffix]=true end
end
local exclude={"INLIMBO","NOCLICK","FX","burnt","fire","smolder","player",
    "monster","plantcreature","wall","waxedplant","irreplaceable","outofreach","flying"}
local actions={mine=ACTIONS.MINE,chop=ACTIONS.CHOP,dig=ACTIONS.DIG}
function W.Job(k) return actions[k]~=nil end
local function valid(v) return v and v:IsValid() end
local function unitFor(press,rock)
    local unit=valid(press) and press.components.kei_orereconstructor
    return unit and unit.output==rock and not unit.paused
end
function W.Can(car,v,k,press)
    local h=car._home
    if not valid(v) or not actions[k] or not M.Enabled(h,k) or not C.Available(v,car)
        or v:IsInLimbo() or v:IsAsleep() or v.entity:GetParent() or v:HasOneOfTags(exclude)
        or v:GetDistanceSqToInst(h)>S.RADIUS*S.RADIUS then return false end
    local c=v.components
    local w=c.workable
    if not w or not w:CanBeWorked() or w:GetWorkAction()~=actions[k] or w.tough
        or c.inventoryitem or c.container or c.locomotor or c.follower
        or c.burnable and (c.burnable:IsBurning() or c.burnable:IsSmoldering()) then return false end
    if k=="chop" or k=="dig" then
        if not trees[v.prefab] or v.monster or v.monster_start_task or v:HasTag("structure") then return false end
        if k=="dig" then
            if not v:HasTag("stump") then return false end
        elseif v:HasTag("stump") or not c.growable or c.growable.stage~=3 then return false end
    elseif press then
        if not unitFor(press,v) then return false end
    elseif not rocks[v.prefab] or v:HasTag("structure") then return false end
    if w.lastworker~=car and w.lastworktime and GetTime()-w.lastworktime<2 then return false end
    local x,y,z=v.Transform:GetWorldPosition()
    return math.abs(y)<.25 and S.Land(x,z)
end
local function outputs(x,z)
    local seen={}
    for _,machine in ipairs(TheSim:FindEntities(x,0,z,S.RADIUS+6,{"kei_ore_reconstructor"},{"INLIMBO"})) do
        local unit=machine.components.kei_orereconstructor
        if unit and valid(unit.output) then seen[unit.output]=machine end
    end
    return seen
end
function W.Next(car)
    if not M.WithJobs(car._home) then return end
    local x,_,z=car._home.Transform:GetWorldPosition()
    local mine=M.Has(car._home,"mine")
    local chop=M.Has(car._home,"chop")
    local dig=M.Has(car._home,"dig")
    local presses=mine and outputs(x,z) or {}
    local candidates={}
    local best,kind,dist,source
    local now=GetTime()
    local function consider(v,k,press)
        if (car._skip[v] or 0)>now or not W.Can(car,v,k,press) then return end
        local d=car:GetDistanceSqToInst(v)
        if not dist or d<dist or (d==dist and v.GUID<best.GUID) then
            best,kind,dist,source=v,k,d,press
        end
    end
    -- Include off-centre outputs created before an older save was migrated.
    for v,press in pairs(presses) do consider(v,"mine",press) end
    if mine then candidates[#candidates+1]="MINE_workable" end
    if chop then candidates[#candidates+1]="CHOP_workable" end
    if dig then candidates[#candidates+1]="stump" end
    for _,v in ipairs(TheSim:FindEntities(x,0,z,S.RADIUS,nil,exclude,candidates)) do
        if not presses[v] then
            if mine and rocks[v.prefab] then consider(v,"mine")
            elseif dig and v:HasTag("stump") then consider(v,"dig")
            elseif chop and trees[v.prefab] then consider(v,"chop") end
        end
    end
    return best,kind,source
end
function W.Range(v)
    return math.max(1.12,v:GetPhysicsRadius(0)+.73)
end
-- One clamp cycle corresponds to one unit of native tool work. Vanilla
-- callbacks own the hit sound, stages, natural drops, stumps and regrowth.
function W.Strike(car,v,k)
    local w=v.components.workable
    local left=w:GetWorkLeft()
    local name=v.prefab
    if k=="mine" then
        PlayMiningFX(car,v)
        w:WorkedBy(car,1)
    else
        P.Work(car,v,k,w)
    end
    local done=not valid(v) or v.components.workable~=w or not w:CanBeWorked()
        or w:GetWorkAction()~=actions[k] or k=="chop" and v:HasTag("stump")
    local remaining=done and 0 or w:GetWorkLeft()
    car:PushEvent("krr_strike",{name=name,task=k,left=remaining,finished=done})
    if done then return "done" end
    return remaining<left and "more" or "skip"
end
return W
