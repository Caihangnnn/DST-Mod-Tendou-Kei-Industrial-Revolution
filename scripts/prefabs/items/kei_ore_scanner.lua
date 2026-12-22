local Ore = require("kei/ore/catalog")
local BANK = "kei_ore_scanner"

local function SetSample(inst, id)
    inst._ore_sample:set(id)
    inst.AnimState:PlayAnimation("loaded", true)
    inst.components.inventoryitem:ChangeImageName("kei_ore_scanner_loaded")
end

local function DisplayName(inst)
    local def = Ore.Get(inst._ore_sample:value())
    if def then return STRINGS.NAMES.KEI_ORE_SCANNER .. " · " .. def.name end
end

local function fn()
    local inst = CreateEntity()
    inst.entity:AddTransform()
    inst.entity:AddAnimState()
    inst.entity:AddNetwork()
    MakeInventoryPhysics(inst)
    inst.AnimState:SetBank(BANK)
    inst.AnimState:SetBuild(BANK)
    inst.AnimState:PlayAnimation("idle", true)
    inst.AnimState:SetSymbolLightOverride("glow", .8)
    MakeInventoryFloatable(inst, "small", nil, .8)
    inst._ore_sample = net_string(inst.GUID, BANK .. ".sample")
    inst.displaynamefn = DisplayName
    inst.entity:SetPristine()
    if not TheWorld.ismastersim then return inst end

    inst:AddComponent("inspectable")
    inst.components.inspectable.getstatus = function(item)
        return Ore.Get(item._ore_sample:value()) and "LOADED" or "GENERIC"
    end
    inst:AddComponent("inventoryitem")
    inst.components.inventoryitem.atlasname = "images/inventoryimages/kei_items_ir.xml"
    inst.SetOreSample = SetSample
    inst.OnSave = function(item, data)
        if item._ore_sample:value() ~= "" then data.sample = item._ore_sample:value() end
    end
    inst.OnLoad = function(item, data)
        if data and data.sample then SetSample(item, data.sample) end
    end
    MakeHauntableLaunch(inst)
    return inst
end

return Prefab(BANK, fn, { Asset("ANIM", "anim/" .. BANK .. ".zip") }, { "kei_ore_scan_fx" })
