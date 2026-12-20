local function CrudeOil()
    local inst = CreateEntity()
    inst.entity:AddTransform()
    inst.entity:AddAnimState()
    inst.entity:AddNetwork()
    MakeInventoryPhysics(inst)
    inst.AnimState:SetBank("kei_crude_oil")
    inst.AnimState:SetBuild("kei_crude_oil")
    inst.AnimState:PlayAnimation("idle")
    inst.entity:SetPristine()
    if TheWorld.ismastersim then
        inst:AddComponent("inspectable")
        inst:AddComponent("inventoryitem")
        inst.components.inventoryitem.atlasname = "images/inventoryimages/kei_crude_oil.xml"
        inst:AddComponent("stackable")
        inst.components.stackable.maxsize = TUNING.STACK_SIZE_SMALLITEM
    end
    return inst
end

return Prefab("kei_crude_oil", CrudeOil, { Asset("ANIM", "anim/kei_crude_oil.zip") })
