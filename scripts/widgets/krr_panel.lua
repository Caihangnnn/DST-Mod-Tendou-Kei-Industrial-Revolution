local Widget=require("widgets/widget")
local Image=require("widgets/image")
local Text=require("widgets/text")
local ImageButton=require("widgets/imagebutton")
local M=require("krr/control")
local ATLAS="images/hud/krr_controls.xml"
local SNOW={.97,.985,1,1}
local WHITE={1,1,1,1}
local MUTE={.29,.37,.48,1}
local INK={.08,.15,.23,1}
local CYAN={.47,.94,1,1}
local AMBER={1,.76,.40,1}
local FONT=TheFrontEnd:GetGraphicsOptions():IsSmallTexturesMode() and FALLBACK_FONT_FULL or NEWFONT
local W,H=608,348
local function place(node,x,y)
    node:SetPosition(x-W*.5,H*.5-y)
    return node
end
local function sprite(parent,key,x,y,w,h)
    local node=parent:AddChild(Image(ATLAS,key..".tex"))
    node:SetClickable(false)
    node:SetSize(w,h)
    return place(node,x,y)
end
local function text(parent,x,y,pt,name,col)
    local label=parent:AddChild(Text(FONT,pt,name,col))
    label:SetClickable(false)
    return place(label,x,y)
end
local function tex(minor,on,hover)
    return (minor==106 and "stump_" or minor and "pick_" or "row_")..(on and "on" or "off")..(hover and "_over.tex" or ".tex")
end
local function button(panel,id,caption,x,y,minor)
    local normal=tex(minor,false,false)
    local over=tex(minor,false,true)
    local b=panel:AddChild(ImageButton(ATLAS,normal,over,normal,over))
    b.scale_on_focus=false
    b.move_on_click=false
    b.minor=minor
    place(b,x,y)
    b:SetOnClick(function()
        if panel.h:IsValid() and (not minor or M.Has(panel.h,"work")) then
            panel.send(id,not M.Has(panel.h,id))
        end
    end)
    if not minor then
        b.glyph=sprite(b,id,W*.5-106,H*.5-2,36,36)
    end
    b.title=text(b,W*.5+(minor and 12.5 or -20),H*.5-2,minor and 28 or 33,caption,INK)
    panel.keys[id]=b
    return b
end
local function refresh(b,on,enabled)
    if enabled then b:Enable() else b:Disable() end
    local n=tex(b.minor,on,false)
    local f=tex(b.minor,on,true)
    b:SetTextures(ATLAS,n,f,n,f)
    b:ForceImageSize(b.minor or 280,b.minor and 50 or 58)
    b.image:SetTint(1,1,1,enabled and 1 or .48)
    b.title:SetColour(unpack(not enabled and MUTE or not b.minor and on and SNOW or INK))
    if b.glyph then b.glyph:SetTint(unpack(on and CYAN or MUTE)) end
end
local Panel=Class(Widget,function(self,ui,home,send)
    Widget._ctor(self,"KrrControls")
    self.ui,self.h,self.send=ui,home,send
    self.keys={}
    text(self,136,43,36,"拾遗号",SNOW)
    self.light=sprite(self,"dot",222,44,12,12)
    self.state=text(self,312,43,30,"待命",CYAN)
    self.percent=text(self,541,43,30,"0%",SNOW)
    self.percent:SetFont(DEFAULTFONT)
    self.fill=sprite(self,"pixel",461,44.5,47,16)
    local pickup=button(self,"pickup","拾取模式",170,112,false)
    local work=button(self,"work","工作模式",170,174,false)
    local mine=button(self,"mine","挖矿",71,230,82)
    local chop=button(self,"chop","砍树",158,230,82)
    local dig=button(self,"dig","挖树桩",257,230,106)
    local plant=button(self,"plant","种植模式",170,290,false)
    pickup:SetFocusChangeDir(MOVE_DOWN,work)
    work:SetFocusChangeDir(MOVE_UP,pickup)
    mine:SetFocusChangeDir(MOVE_DOWN,plant)
    chop:SetFocusChangeDir(MOVE_DOWN,plant)
    dig:SetFocusChangeDir(MOVE_UP,work)
    dig:SetFocusChangeDir(MOVE_DOWN,plant)
    dig:SetFocusChangeDir(MOVE_LEFT,chop)
    chop:SetFocusChangeDir(MOVE_RIGHT,dig)
    dig:SetFocusChangeDir(MOVE_RIGHT,ui.inv[4])
    mine:SetFocusChangeDir(MOVE_UP,work)
    chop:SetFocusChangeDir(MOVE_UP,work)
    mine:SetFocusChangeDir(MOVE_RIGHT,chop)
    chop:SetFocusChangeDir(MOVE_LEFT,mine)
    for i,b in ipairs({pickup,work,plant}) do
        local slot=ui.inv[(i-1)*3+1]
        b:SetFocusChangeDir(MOVE_RIGHT,slot)
        slot:SetFocusChangeDir(MOVE_LEFT,b)
    end
    self:StartUpdating()
end)
function Panel:UpdateValues()
    local h=self.h
    local flags,status,charge=h._krr_flags:value(),h._krr_status:value(),h._krr_meter:value()
    if flags~=self.flags then
        self.flags=flags
        local on=M.Has(h,"work")
        self.keys.work:SetFocusChangeDir(MOVE_DOWN,on and self.keys.mine or self.keys.plant)
        self.keys.plant:SetFocusChangeDir(MOVE_UP,on and self.keys.mine or self.keys.work)
        for k,b in pairs(self.keys) do
            refresh(b,M.Has(h,k),not b.minor or M.Has(h,"work"))
        end
    end
    if status~=self.status then
        self.status=status
        self.state:SetString(M.Label(status))
        local col=(status==3 or status==10 or status==11 or status==14 or status==20) and AMBER
            or status==4 and {.76,.81,.88,1} or CYAN
        self.light:SetTint(unpack(col))
        self.state:SetColour(unpack(col))
    end
    if charge~=self.charge then
        self.charge=charge
        self.percent:SetString(tostring(charge).."%")
        if charge<=0 then self.fill:Hide() else
            self.fill:Show()
            self.fill:SetSize(47*charge*.01,16)
            place(self.fill,437.5+23.5*charge*.01,44.5)
            self.fill:SetTint(unpack(charge<=25 and AMBER or CYAN))
        end
    end
end
-- Follow the roof in screen space. Do not scale with the camera zoom.
function Panel:OnUpdate()
    local ui,h=self.ui,self.h
    if not ui or not ui.isopen or not h:IsValid() then return end
    self:UpdateValues()
    local root=ui:GetParent()
    if not root then return end
    local pos,scale=root:GetWorldPosition(),root:GetScale()
    if scale.x<=0 or scale.y<=0 then return end
    local sw,sh=TheSim:GetScreenSize()
    local x,y=TheSim:GetScreenPos(h.AnimState:GetSymbolPosition("",0,-246,0))
    local sx,sy=ui:GetLooseScale()
    local hw,hh=W*.5*sx*scale.x,H*.5*sy*scale.y
    x=math.clamp(x,hw+6,sw-hw-6)
    y=math.clamp(y+hh+6,hh+6,sh-hh-6)
    ui:SetPosition((x-pos.x)/scale.x,(y-pos.y)/scale.y)
end
return Panel
