local Generator = require("kei/power/portable_generators")
local Power = require("kei/power/system")
local Charging = require("kei/power/generator_charging")
local Cores = require("kei/power/generator_cores")

local Skin = require("kei/skins/floorlamp")
local STYLE = Skin.PORTABLE
local BANK = STYLE.DEVICE
local KIT = BANK .. "_item"
local assets = {
    Asset("ANIM", "anim/kei_portable_generator.zip"),
    Asset("ANIM", "anim/gems.zip"),
    Asset("ATLAS", "images/inventoryimages/kei_portable_generators.xml"),
    Asset("IMAGE", "images/inventoryimages/kei_portable_generators.tex"),
}
local prefabs = {
    KIT, "kei_generator_discharge_fx", "kei_generator_touch_fx", "kei_generator_packup_fx",
    "alterguardianhatshard_symbol_fx", "collapse_small",
}

local function OnGiven(inst, giver, item)
    if inst.components.kei_generator_coreholder:Insert(item) then
        inst.SoundEmitter:PlaySound("dontstarve/common/telebase_gemplace")
        inst.AnimState:PlayAnimation("core_rise")
        inst.AnimState:PushAnimation("idle_charge", true)
    end
end

local function PackUp(inst, doer)
    if not Generator.CanPackUp(inst, doer) then return end
    local kit = SpawnPrefab(KIT)
    if kit == nil then return end
    local pt = inst:GetPosition()
    kit.Transform:SetPosition(pt:Get())
    Skin.Set(kit, Skin.IsEnabled(inst))
    Charging.SetAvailable(inst, false)
    inst.components.kei_generator_coreholder:TransferTo(kit.components.kei_generator_coreholder)
    local inventory = doer.components.inventory
    local carry = inventory ~= nil and inventory:CanAcceptCount(kit, 1) > 0
    Generator.PlayCollapse(inst, kit, carry)
    if carry then inventory:GiveItem(kit, nil, pt) end
    inst:Remove()
end

local function OnHammered(inst)
    Charging.SetAvailable(inst, false)
    inst.components.kei_generator_coreholder:Release()
    inst.components.lootdropper:DropLoot()
    local fx = SpawnPrefab("collapse_small")
    fx.Transform:SetPosition(inst.Transform:GetWorldPosition())
    fx:SetMaterial("metal")
    inst:Remove()
end

local function OnDeploy(kit, pt, deployer)
    local inst = SpawnPrefab(BANK)
    if inst == nil then return end
    inst.Physics:SetCollides(false)
    inst.Physics:Teleport(pt.x, 0, pt.z)
    inst.Physics:SetCollides(true)
    Skin.Set(inst, Skin.IsEnabled(kit))
    kit.components.kei_generator_coreholder:TransferTo(inst.components.kei_generator_coreholder)
    inst.AnimState:PlayAnimation("deploy")
    inst.AnimState:PushAnimation(Cores.GetName(inst) ~= nil and "idle_charge" or "idle_empty", true)
    PreventCharacterCollisionsWithPlacedObjects(inst)
    kit:Remove()
end

local function CreateGenerator(packed)
    local inst = CreateEntity()
    inst.entity:AddTransform()
    inst.entity:AddAnimState()
    inst.entity:AddSoundEmitter()
    if not packed then inst.entity:AddMiniMapEntity() end
    inst.entity:AddNetwork()
    Generator.InitializeArt(inst)
    inst._kei_core_id = net_smallbyte(inst.GUID, "kei.portable_generator.core")
    if packed then
        MakeInventoryPhysics(inst)
        inst:AddTag("portableitem")
        inst:SetPrefabNameOverride(BANK)
        inst.AnimState:PlayAnimation("idle_ground", true)
        MakeInventoryFloatable(inst, "large", .5, { .9, 1.1, 1 })
        inst:ListenForEvent("floater_startfloating", function() inst.AnimState:Hide("ground_contact") end)
        inst:ListenForEvent("floater_stopfloating", function() inst.AnimState:Show("ground_contact") end)
    else
        Power.MakeDevicePhysics(inst, BANK)
        inst:SetDeploySmartRadius(DEPLOYSPACING_RADIUS[DEPLOYSPACING.PLACER_DEFAULT] / 2)
        inst:AddTag("structure")
        inst:AddTag("trader")
        inst:AddTag("alltrader")
        inst.AnimState:PlayAnimation("idle_empty", true)
        inst.MiniMapEntity:SetIcon(BANK .. ".png")
        inst.candismantle = Generator.CanPackUp
    end
    Skin.Attach(inst, STYLE)
    inst.entity:SetPristine()
    if not TheWorld.ismastersim then return inst end
    inst:AddComponent("inspectable")
    inst:AddComponent("kei_generator_coreholder")
    inst.RefreshKeiGenerator = Generator.Refresh
    inst.SwapKeiGeneratorSkin = Generator.SwapSkin
    inst.OnSave = Skin.Save
    inst.OnLoad = Skin.Load
    if packed then
        inst.onPreBuilt = Skin.OnPreBuilt
        inst:AddComponent("inventoryitem")
        inst:AddComponent("deployable")
        inst.components.deployable.restrictedtag = "kei"
        inst.components.deployable.ondeploy = OnDeploy
        inst.components.deployable:SetDeploySpacing(DEPLOYSPACING.PLACER_DEFAULT)
        MakeHauntableLaunch(inst)
    else
        inst:AddComponent("trader")
        inst.components.trader.deleteitemonaccept = false
        inst.components.trader.acceptnontradable = true
        inst.components.trader:SetAbleToAcceptTest(function(inst, item, giver, count)
            return (count == nil or count == 1) and Generator.CanInsert(inst, item)
        end)
        inst.components.trader:SetOnAccept(OnGiven)
        inst:AddComponent("portablestructure")
        inst.components.portablestructure:SetOnDismantleFn(PackUp)
        inst:AddComponent("lootdropper")
        inst:AddComponent("workable")
        inst.components.workable:SetWorkAction(ACTIONS.HAMMER)
        inst.components.workable:SetWorkLeft(4)
        inst.components.workable:SetOnFinishCallback(OnHammered)
        inst.SetKeiFieldActive = Generator.SetTouching
        Charging.Install(inst)
        MakeHauntableWork(inst)
    end
    inst:ListenForEvent("ondeconstructstructure", function() inst.components.kei_generator_coreholder:Release() end)
    Generator.Refresh(inst)
    return inst
end

local function PlacerPostInit(placer, lotus)
    local last
    Generator.SetPlacerCore(placer.AnimState, 0, lotus)
    placer.components.placer.onupdatetransform = function(inst)
        local item = inst.components.placer.invobject
        if ThePlayer ~= nil and ThePlayer == inst.components.placer.builder then
            local active = TheInput:ControllerAttached() and ThePlayer.components.playercontroller:GetCursorInventoryObject()
                or ThePlayer.replica.inventory:GetActiveItem()
            if active ~= nil and active.prefab == KIT then item = active end
        end
        local id = item ~= nil and item._kei_core_id ~= nil and item._kei_core_id:value() or 0
        if id ~= last then
            last = id
            Generator.SetPlacerCore(inst.AnimState, id, lotus)
        end
    end
end

return Prefab(BANK, function() return CreateGenerator(false) end, assets, prefabs),
    Prefab(KIT, function() return CreateGenerator(true) end, assets),
    Skin.MakePrefab(BANK, STYLE.BUILD),
    Skin.MakePrefab(KIT, STYLE.ICON),
    MakePlacer(KIT .. "_placer", BANK, BANK, "idle_placer", nil, nil, nil, nil, nil, nil, PlacerPostInit),
    MakePlacer(STYLE.ICON .. "_placer", STYLE.BUILD, STYLE.BUILD, "idle_placer", nil, nil, nil, nil, nil, nil,
        function(inst) PlacerPostInit(inst, true) end)
