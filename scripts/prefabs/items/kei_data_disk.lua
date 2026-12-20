local function fn()
    local inst = CreateEntity()
    inst.entity:AddTransform()
    inst.entity:AddAnimState()
    inst.entity:AddNetwork()
    MakeInventoryPhysics(inst)
    inst.AnimState:SetBank("kei_data_disk")
    inst.AnimState:SetBuild("kei_data_disk")
    inst.AnimState:PlayAnimation("idle")
    MakeInventoryFloatable(inst, "small", nil, .8)
    inst.entity:SetPristine()
    if not TheWorld.ismastersim then return inst end
    inst:AddComponent("inspectable")
    inst:AddComponent("inventoryitem")
    inst.components.inventoryitem.atlasname = "images/inventoryimages/kei_data_disk.xml"
    inst:AddComponent("stackable")
    inst.components.stackable.maxsize = TUNING.STACK_SIZE_SMALLITEM
    MakeHauntableLaunch(inst)
    return inst
end

return Prefab("kei_data_disk", fn, { Asset("ANIM", "anim/kei_data_disk.zip") })
