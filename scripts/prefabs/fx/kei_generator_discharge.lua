local Generator = require("kei/power/portable_generators")
local assets = {
    Asset("ANIM", "anim/elec_charged_fx.zip"),
    Asset("ANIM", "anim/kei_generator_discharge.zip"),
}

local function SetDischarging(inst, enabled)
    if inst._discharging == enabled then return end
    inst._discharging = enabled
    inst.AnimState:SetMultColour(1, 1, 1, enabled and 1 or 0)
    if enabled then
        inst.AnimState:Resume()
        inst.AnimState:PlayAnimation("discharged", true)
    else
        inst.AnimState:Pause()
    end
end

local function MakeDischarge(isgem)
    local inst = CreateEntity()
    inst.entity:AddTransform()
    inst.entity:AddAnimState()
    if isgem then
        inst.entity:AddFollower()
        inst.entity:AddLight()
        inst.Light:SetFalloff(.72)
        inst.Light:Enable(true)
    end
    inst.entity:AddNetwork()
    inst:AddTag("FX")
    inst:AddTag("NOCLICK")

    -- 沿用羊角冻的十八帧放电动作，独立贴图给电弧加上青色边光和白色亮芯。
    inst.AnimState:SetBank("elec_charged_fx")
    inst.AnimState:SetBuild("kei_generator_discharge")
    inst.AnimState:PlayAnimation("discharged", true)
    inst.AnimState:SetBloomEffectHandle("shaders/anim.ksh")
    inst.AnimState:SetLightOverride(1)
    inst.AnimState:SetFinalOffset(1)
    if isgem then
        inst.AnimState:SetScale(.36, .20)
        SetDischarging(inst, false)
        inst.SetDischarging = SetDischarging
    else
        inst.AnimState:SetScale(.56, .64)
        inst.AnimState:SetFrame(8)
    end
    inst.entity:SetPristine()
    inst.persists = false
    return inst
end

local function MakePackUp()
    local inst = CreateEntity()
    inst.entity:AddTransform()
    inst.entity:AddAnimState()
    inst.entity:AddNetwork()
    inst:AddTag("FX")
    inst:AddTag("NOCLICK")
    Generator.InitializeArt(inst)
    inst.AnimState:PlayAnimation("collapse")
    inst.entity:SetPristine()
    if TheWorld.ismastersim then
        inst.persists = false
        inst:ListenForEvent("animover", inst.Remove)
        inst:ListenForEvent("entitysleep", inst.Remove)
    end
    return inst
end

return Prefab("kei_generator_discharge_fx", function() return MakeDischarge(true) end, assets),
    Prefab("kei_generator_touch_fx", function() return MakeDischarge(false) end, assets),
    Prefab("kei_generator_packup_fx", MakePackUp, { Asset("ANIM", "anim/kei_portable_generator.zip") })
