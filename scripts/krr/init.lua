local atlas = "images/inventoryimages/krr_depot.xml"
for _, asset in ipairs({
    Asset("ATLAS","images/hud/krr_controls.xml"),
    Asset("IMAGE","images/hud/krr_controls.tex"),
    Asset("ATLAS", atlas),
    Asset("IMAGE","images/inventoryimages/krr_depot.tex"),
    Asset("ATLAS","images/inventoryimages/krr_rover.xml"),
    Asset("IMAGE","images/inventoryimages/krr_rover.tex"),
}) do table.insert(Assets, asset) end
STRINGS.NAMES.KRR_ROVER = "拾遗号"
STRINGS.NAMES.KRR_DEPOT = "拾遗充电站"
STRINGS.RECIPE_DESC.KRR_DEPOT = "接通电网，安排拾遗号归箱、采矿、伐木和种树。"
STRINGS.CHARACTERS.GENERIC.DESCRIBE.KRR_DEPOT = "它把找不到箱子的东西带到了这里。"
STRINGS.CHARACTERS.GENERIC.DESCRIBE.KRR_ROVER = "它正在找东西该放哪儿。"
RegisterInventoryItemAtlas(atlas,"krr_depot.tex")
local containers = require("containers")
local spec = require("krr/spec")
-- The locked cargo hold must not alter the shared nine-slot chest definition.
local hold = deepcopy(containers.params.treasurechest)
hold.widget.numslots = spec.BAYS
containers.params.krr_rover = hold
AddRecipe2("krr_depot", {
    Ingredient("transistor", 3), Ingredient("moonglass", 4),
}, TECH.NONE, {
    builder_tag = "kei", nounlock = true,
    placer = "krr_depot_placer", atlas = atlas, image = "krr_depot.tex",
    min_spacing = 2.1, testfn = spec.Buildable,
}, {"KEI_POWER"})
-- Shared action path for the host and connected players. The server checks
-- the station actually being used before accepting an explicit desired state.
local Modes = require("krr/control")
local RPC_ID = "kei_rover"
AddModRPCHandler(RPC_ID,"SetMode",function(player,station,key,wanted)
    if type(key)=="string" and type(station)=="table" and station.IsValid then
        Modes.Request(player,station,key,wanted)
    end
end)
-- Keep the game container's real slots, controller handling and item updates.
local skin="images/hud/krr_controls.xml"
local station=deepcopy(containers.params.treasurechest)
local widget={
    bgatlas=skin,bgimage="base.tex",pos=Vector3(0,205,0),
    slotpos={},slotbg={},side_align_tip=317,
}
for i=0,8 do
    widget.slotpos[i+1]=Vector3(76+(i%3)*80,51-math.floor(i/3)*78,0)
    widget.slotbg[i+1]={atlas=skin,image="slot.tex"}
end
station.widget=widget
containers.params.krr_depot=station
if not TheNet:IsDedicated() then
    local setmode=GetModRPC(RPC_ID,"SetMode")
    AddClassPostConstruct("widgets/containerwidget",function(ui)
        local open,close=ui.Open,ui.Close
        ui.Open=function(self,inst,doer,...)
            local result=open(self,inst,doer,...)
            if inst ~= nil and inst.prefab=="krr_depot" and self.container==inst and self.isopen then
                local Panel=require("widgets/krr_panel")
                self.bgimage:SetSize(608,348)
                self:SetScale(.69)
                for _,slot in ipairs(self.inv) do
                    slot.bgimage:SetSize(74,74)
                    slot.highlight_scale=1.13
                end
                self.krr_panel=self:AddChild(Panel(self,inst,function(key,wanted)
                    if self.isopen and self.container==inst and inst:IsValid() then
                        SendModRPCToServer(setmode,inst,key,wanted and 1 or 0)
                    end
                end))
                self.krr_panel:OnUpdate()
            end
            return result
        end
        ui.Close=function(self,...)
            if self.krr_panel then
                self.krr_panel:Kill()
                self.krr_panel=nil
            end
            return close(self,...)
        end
    end)
end
