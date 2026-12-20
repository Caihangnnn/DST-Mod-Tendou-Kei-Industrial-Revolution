-- 装备解析、协议光盘拷贝与数据记录仪相关动作。
local Common = require("kei/actions/common")
local CombatProtocolDefs = require("kei/protocols/combat")
local Enchantment = require("kei/integrations/enchantment")
local FunctionalMedal = require("kei/integrations/functional_medal")

local IsKei = Common.IsKei
local ConsumeOne = Common.ConsumeOne
local DeepCopyTable = Common.DeepCopyTable
local Say = Common.Say
local GetCombatProtocolFromItem = Common.GetCombatProtocolFromItem
local IsBlankCDReadyForNewBinding = Common.IsBlankCDReadyForNewBinding
local IsAnalysisBlacklisted = Common.IsAnalysisBlacklisted
local HIGH_ACTION_PRIORITY = Common.HIGH_ACTION_PRIORITY

local function AddKeiActionHandler(action, state)
    AddStategraphActionHandler("wilson", ActionHandler(action, state))
    AddStategraphActionHandler("wilson_client", ActionHandler(action, state))
end

local function GetAnalyzedWeaponDamage(target, doer)
    local weapon = target.components.weapon
    if weapon == nil then
        return 0
    end

    -- 远距离武器按攻击距离摊薄面板攻击力，避免解析后变成无代价高额近战加成。
    local damage = FunctionOrValue(weapon.damage, target, doer, nil) or 0
    local range = weapon.attackrange or 0
    if range >= 1 then
        damage = damage / range
    end
    return damage
end

local function GetAnalyzedToolData(target)
    local tool = target.components.tool
    if tool == nil then
        return nil
    end

    local actions = nil
    for action, effectiveness in pairs(tool.actions) do
        if action ~= nil and action.id ~= nil then
            actions = actions or {}
            -- 同一件工具如果暴露重复动作，也按效率叠加，和多协议叠加规则保持一致。
            actions[action.id] = (actions[action.id] or 0) + (effectiveness or 1)
        end
    end

    if actions == nil and not tool:CanDoToughWork() then
        return nil
    end

    return {
        actions = actions,
        tough = tool:CanDoToughWork() or nil,
    }
end

local function GetPrefabDisplayName(prefab)
    return prefab ~= nil and (STRINGS.NAMES[string.upper(prefab)] or prefab) or nil
end

local function GetTargetDisplayName(target)
    if target == nil then
        return nil
    end
    return target:GetDisplayName() or GetPrefabDisplayName(target.prefab)
end

local WORLD_ANIM_CANDIDATES = {
    "anim",
    "idle",
    "idle_loop",
    "idle1",
    "idle2",
    "idle3",
    "idle4",
}

local function GetTargetWorldAnim(target, slot)
    if target ~= nil and target.AnimState ~= nil then
        -- Equipment from other mods may use a custom idle animation. Read the
        -- actual current name before falling back to the common vanilla names.
        if target.AnimState.GetCurrentAnimationName ~= nil then
            local success, current = pcall(
                target.AnimState.GetCurrentAnimationName,
                target.AnimState
            )
            if success
                and type(current) == "string"
                and current ~= ""
                and current ~= "FROMNUM"
            then
                return current
            end
        end

        for _, anim in ipairs(WORLD_ANIM_CANDIDATES) do
            if target.AnimState:IsCurrentAnimation(anim) then
                return anim
            end
        end
    end
    return slot == EQUIPSLOTS.HANDS and "idle" or "anim"
end

local function GetTargetSkinName(target)
    if target == nil or target.GetSkinName == nil then
        return nil
    end
    local success, skin_name = pcall(target.GetSkinName, target)
    return success and skin_name or nil
end

local function GetTargetSkinBuild(target)
    if target == nil or target.GetSkinBuild == nil then
        return nil
    end
    local success, skin_build = pcall(target.GetSkinBuild, target)
    return success and skin_build or nil
end

-- 将初级巨兽协议 CD 交给数据记录器，延迟三秒召唤对应巨兽。
local submit_cd_action = AddAction("KEI_SUBMIT_CD", "提交记录", function(act)
    if not IsKei(act.doer) or act.target == nil or act.invobject == nil or act.target.StartKeiRecording == nil then
        return false
    end
    if CombatProtocolDefs.GetRecorderChallenge(GetCombatProtocolFromItem(act.invobject)) == nil then
        return false
    end
    return act.target:StartKeiRecording(act.invobject, act.doer)
end)
submit_cd_action.mount_valid = true
submit_cd_action.rmb = true
submit_cd_action.invalid_hold_action = true
AddKeiActionHandler(ACTIONS.KEI_SUBMIT_CD, "give")

-- 记录中途取消会返还原本的初级巨兽协议 CD，记录仪回到 idle。
local stop_record_action = AddAction("KEI_STOP_RECORD", "停止记录", function(act)
    if not IsKei(act.doer) or act.target == nil or act.target.StopKeiRecording == nil then
        return false
    end
    return act.target:StopKeiRecording(act.doer)
end)
stop_record_action.mount_valid = true
stop_record_action.rmb = true
stop_record_action.invalid_hold_action = true
AddKeiActionHandler(ACTIONS.KEI_STOP_RECORD, "doshortaction")

-- 巨兽死亡后，从记录仪收获对应的战斗协议 CD。
local harvest_action = AddAction("KEI_HARVEST_RECORD", "收获数据", function(act)
    if not IsKei(act.doer) or act.target == nil or act.target.HarvestKeiData == nil then
        return false
    end
    return act.target:HarvestKeiData(act.doer)
end)
harvest_action.mount_valid = true
harvest_action.rmb = true
harvest_action.invalid_hold_action = true
AddKeiActionHandler(ACTIONS.KEI_HARVEST_RECORD, "doshortaction")

-- 未激活的数据记录器可以空手右键收回为部署包。
local packup_record_action = AddAction("KEI_PACKUP_RECORDER", "收回", function(act)
    if not IsKei(act.doer) or act.target == nil or act.target.PackUpKeiRecorder == nil then
        return false
    end
    return act.target:PackUpKeiRecorder(act.doer)
end)
packup_record_action.mount_valid = true
packup_record_action.rmb = true
packup_record_action.invalid_hold_action = true
AddKeiActionHandler(ACTIONS.KEI_PACKUP_RECORDER, "doshortaction")

local function GiveCopiedCD(doer, cd)
    if cd == nil then
        return false
    end

    if doer.components.inventory ~= nil then
        doer.components.inventory:GiveItem(cd, nil, doer:GetPosition())
    else
        cd.Transform:SetPosition(doer.Transform:GetWorldPosition())
    end
    return true
end

local function CopyProtocolCD(material, target, doer)
    if TUNING.KEI_ALLOW_DATA_COPY == false or material == nil or target == nil then
        return false
    end

    local cd = nil
    if material:HasTag("kei_blank_cd")
        and IsBlankCDReadyForNewBinding(material)
        and target:HasTag("kei_combat_protocol")
    then
        local protocol = target.kei_combat_protocol
            or (target.kei_protocol_data ~= nil and target.kei_protocol_data.protocol or nil)
        if protocol == nil then
            return false
        end
        local cd_prefab = CombatProtocolDefs.GetProtocolPrefab(protocol)
        cd = cd_prefab ~= nil and SpawnPrefab(cd_prefab) or nil
    elseif material:HasTag("kei_analysis_tool")
        and target:HasTag("kei_analysis_protocol")
        and target.kei_protocol_data ~= nil
        and target.kei_protocol_data.kind == "analysis"
    then
        cd = SpawnPrefab("kei_analysis_cd")
        if cd ~= nil then
            if cd:SetAnalysisData(DeepCopyTable(target.kei_protocol_data)) == false then
                cd = nil
            end
        end
    end

    if cd == nil then
        return false
    end

    if not GiveCopiedCD(doer, cd) then
        cd:Remove()
        return false
    end

    ConsumeOne(material)
    Say(doer, "ANNOUNCE_KEI_COPY_DONE")
    return true
end

local copy_cd_action = AddAction("KEI_COPY_DATA_CD", "拷贝数据", function(act)
    if not IsKei(act.doer) or act.invobject == nil or act.target == nil then
        return false
    end
    return CopyProtocolCD(act.invobject, act.target, act.doer)
end)
copy_cd_action.mount_valid = true
copy_cd_action.rmb = true
copy_cd_action.invalid_hold_action = true
AddKeiActionHandler(ACTIONS.KEI_COPY_DATA_CD, "give")

local function AnalyzeEquipment(tool, target, doer)
    if IsAnalysisBlacklisted(target) then
        return false, false
    end

    -- 只解析不可堆叠的可装备物品；容器类物品即使可检查也不生成协议。
    if target.components.container ~= nil then
        return false, false
    end
    if target.components.stackable ~= nil then
        return false, false
    end
    if target.components.equippable == nil then
        return false, false
    end

    local slot = target.components.equippable.equipslot
    if slot == nil then
        return false, false
    end

    local inventoryitem = target.components.inventoryitem
    local data = {
        source = target.prefab,
        display_name = GetTargetDisplayName(target),
        icon_image = inventoryitem ~= nil and (inventoryitem.imagename or target.prefab) or target.prefab,
        icon_atlas = inventoryitem ~= nil and inventoryitem.atlasname or nil,
        visual_bank = target.AnimState ~= nil and target.AnimState:GetBankHash() or nil,
        visual_build = target.AnimState ~= nil and target.AnimState:GetBuild() or nil,
        visual_anim = GetTargetWorldAnim(target, slot),
        skin_name = GetTargetSkinName(target),
        skin_build = GetTargetSkinBuild(target),
        full_equipment = true,
        enchantments = Enchantment.Capture(target),
        enchantment_gems = Enchantment.CaptureGems(target),
        medal_data = FunctionalMedal.Capture(target),
    }

    -- 头部和身体装备提取护甲吸收率；手部装备提取武器、移速和平面伤害信息。
    -- 装备栏扩展 mod 通常仍使用原版 equippable，只把 equipslot 改成自定义值。
    -- 因此未知的非手部槽位统一按身体类装备解析，避免把具体槽位名称硬编码进来。
    if slot == EQUIPSLOTS.HEAD then
        data.kind = "analysis"
        data.slot = "head"
        data.absorb = target.components.armor ~= nil and target.components.armor.absorb_percent or 0
    elseif slot == EQUIPSLOTS.HANDS then
        data.kind = "analysis"
        data.slot = "hands"
        local tooldata = GetAnalyzedToolData(target)
        data.damage_bonus = GetAnalyzedWeaponDamage(target, doer)
        data.speed_mult = target.components.equippable.walkspeedmult or 1
        data.planar_bonus = target.components.planardamage ~= nil and target.components.planardamage:GetDamage() or 0
        data.tool_actions = tooldata ~= nil and tooldata.actions or nil
        data.tool_tough = tooldata ~= nil and tooldata.tough or nil
    else
        -- BODY 以及 BELLY/NECK/BACK 等扩展槽都走护甲类协议的虚拟装备路径。
        data.kind = "analysis"
        data.slot = "body"
        data.absorb = target.components.armor ~= nil and target.components.armor.absorb_percent or 0
    end

    local cd = SpawnPrefab("kei_analysis_cd")
    if cd == nil then
        return false, false
    end
    -- 解析结果写入新生成的 CD，协议槽组件会在背包中读取这些数据。
    if cd:SetAnalysisData(data) == false then
        cd:Remove()
        return false, false
    end
    if doer.components.inventory ~= nil then
        doer.components.inventory:GiveItem(cd, nil, doer:GetPosition())
    else
        cd.Transform:SetPosition(doer.Transform:GetWorldPosition())
    end
    ConsumeOne(tool)
    if TUNING.KEI_ANALYSIS_CONSUME_EQUIPMENT then
        ConsumeOne(target)
    end
    Say(doer, "ANNOUNCE_KEI_ANALYSIS_DONE")
    return true
end

-- 用解析工具点装备，生成可插入协议槽的解析 CD。
local analyze_action = AddAction("KEI_ANALYZE_EQUIP", "解析装备", function(act)
    if not IsKei(act.doer) or act.invobject == nil or act.target == nil then
        return false
    end
    local success, consume_on_fail = AnalyzeEquipment(act.invobject, act.target, act.doer)
    if success then
        return true
    end
    Say(act.doer, "ANNOUNCE_KEI_ANALYSIS_FAILED")
    if consume_on_fail ~= false then
        ConsumeOne(act.invobject)
    end
    return false
end)
analyze_action.mount_valid = true
-- 解析工具对可解析装备的右键操作应优先于其他 Mod 常见的 GIVE、
-- 喂食或自定义交互动作；否则这些动作可能在 USEITEM 排序时抢先执行。
analyze_action.rmb = true
analyze_action.priority = HIGH_ACTION_PRIORITY
analyze_action.invalid_hold_action = true
AddKeiActionHandler(ACTIONS.KEI_ANALYZE_EQUIP, "give")