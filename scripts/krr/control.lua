-- Shared by the station prefab, GUI and server. A station alone owns its
-- settings. Zero (all off) is meaningful and survives a save/load cycle.
local M = { DEFAULT=13, bits={pickup=1,work=2,mine=4,chop=8,plant=16,dig=32} }
local states={
    "待命","正在充电","等待供电","已暂停","正在拾取","正在归箱",
    "返回充电站","正在挖矿","正在砍树","等待卸货","路线受阻","正在出发",
    "等待掉落","未选工种","正在寻路","正在取种","正在种树","正在补种","等待树种","没有空地","正在挖桩",
}
local modes={parked=1,wake=12,pickup=5,store=6,home=7,mine=8,chop=9,settle=13,blocked=11,resume=15,seed=16,plant=17,dig=21}
function M.Has(home,k)
    local bit=M.bits[k]
    return bit~=nil and home._krr_flags:value() % (bit*2)>=bit
end
function M.Enabled(home,k)
    return M.Has(home,k) and (k~="mine" and k~="chop" and k~="dig" or M.Has(home,"work"))
end
function M.WithJobs(home)
    return M.Has(home,"work") and (M.Has(home,"mine") or M.Has(home,"chop") or M.Has(home,"dig"))
end
function M.Init(h)
    h._krr_flags=net_byte(h.GUID,"krr.modes","krr_paneldirty")
    h._krr_meter=net_byte(h.GUID,"krr.meter","krr_paneldirty")
    h._krr_status=net_byte(h.GUID,"krr.task","krr_paneldirty")
end
function M.Load(h,flags)
    h._krr_flags:set(type(flags)=="number" and flags>=0 and flags<64 and math.floor(flags) or M.DEFAULT)
end
function M.State(h,full)
    local c=h._car
    if not (c and c:IsValid()) then return 1 end
    if c._mode=="parked" then
        if not c.components.container:IsEmpty() then return 10 end
        if not h._supplied then return 3 end
        if not M.Has(h,"pickup") and not M.WithJobs(h) and not M.Has(h,"plant") then
            return M.Has(h,"work") and 14 or 4
        end
        if not full then return 2 end
        if M.Has(h,"plant") and h._plantIdle then return h._plantIdle end
        return 1
    end
    if c._plot and c._plot.gap then return 18 end
    return modes[c._action or c._pending or c._mode] or 1
end
function M.Label(i)
    return states[i] or states[1]
end
local function send(net,v)
    if net:value()~=v then net:set(v) end
end
-- Battery and activity are only needed when the panel is open.
function M.Publish(h,cap)
    local t=h.components.container
    local car=h._car
    if t and t:IsOpen() and car and car:IsValid() and not h._removing then
        send(h._krr_meter,math.clamp(math.floor(h._joules*100/cap+.5),0,100))
        send(h._krr_status,M.State(h,h._joules>=cap-.001))
    end
end
function M.Request(player,h,key,wanted)
    if not (player and player:IsValid() and player:HasTag("player"))
        or player:HasTag("playerghost") or player:HasTag("INLIMBO")
        or not (h and h:IsValid() and h.prefab=="krr_depot" and h._krr_flags)
        or h._removing or not h.components.container or not h.components.container:IsOpenedBy(player)
        or player:GetDistanceSqToInst(h)>36 or not M.bits[key] or (wanted~=0 and wanted~=1) then return false end
    if (key=="mine" or key=="chop" or key=="dig") and not M.Has(h,"work") then return false end
    local on=M.Has(h,key)
    if on~=(wanted==1) then
        h._krr_flags:set(h._krr_flags:value()+(on and -1 or 1)*M.bits[key])
        h._plantIdle,h._plantRetry=nil,nil
        local c=h._car
        if c and c:IsValid() and c._mode=="parked" then c._next=0 end
        h:PushEvent("krr_modechanged",{key=key,enabled=wanted==1})
    end
    return true
end
return M
