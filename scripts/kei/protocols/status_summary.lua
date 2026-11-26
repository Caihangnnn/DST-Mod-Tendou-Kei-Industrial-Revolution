-- 角色攻击力 / 防御力结算数值与计算过程汇总（同步给客户端任务书界面）。
local function FormatStatusNumber(value)
    value = tonumber(value) or 0
    if math.abs(value - math.floor(value + .5)) < .001 then
        return tostring(math.floor(value + .5))
    end
    return string.format("%.1f", value)
end

local function GetWeaponBaseDamage(inst, combat)
    local weapon = combat ~= nil and combat.GetWeapon ~= nil and combat:GetWeapon() or nil
    local weapon_component = weapon ~= nil and weapon.components ~= nil and weapon.components.weapon or nil
    if weapon_component ~= nil then
        if weapon_component.GetDamage ~= nil then
            local ok, damage = pcall(weapon_component.GetDamage, weapon_component, inst, nil)
            if ok and type(damage) == "number" then
                return damage
            end
        end
        if type(weapon_component.damage) == "number" then
            return weapon_component.damage
        end
    end
    return combat ~= nil and combat.defaultdamage or 0
end

local function GetArmorAbsorption(inst)
    local inventory = inst ~= nil and inst.components ~= nil and inst.components.inventory or nil
    local protocolslots = inst ~= nil and inst.components ~= nil and inst.components.kei_protocolslots or nil
    local absorption = 0
    if inventory ~= nil then
        for _, item in pairs(inventory.equipslots or {}) do
            local armor = item ~= nil and item.components ~= nil and item.components.armor or nil
            if armor ~= nil then
                local value = nil
                if armor.GetAbsorption ~= nil then
                    local ok, result = pcall(armor.GetAbsorption, armor, nil, nil)
                    if ok then value = result end
                end
                value = value ~= nil and value or armor.absorb_percent
                absorption = math.max(absorption, tonumber(value) or 0)
            end
        end
    end

    -- 解析护甲由 Kei 私有协议槽管理，不进入 inventory.equipslots。
    if protocolslots ~= nil and protocolslots.GetVirtualArmorAbsorption ~= nil then
        absorption = math.max(absorption, protocolslots:GetVirtualArmorAbsorption())
    end
    return math.min(math.max(absorption, 0), 1)
end

----------------------------------------------------------------
-- 辅助函数
----------------------------------------------------------------


local StatusSummary = {}

function StatusSummary.SyncCombatStatusValues(slots)
    local combat = slots.inst.components ~= nil and slots.inst.components.combat or nil
    local health = slots.inst.components ~= nil and slots.inst.components.health or nil
    local modifiers = slots.basic_attribute_modifiers or {}

    local base_damage = GetWeaponBaseDamage(slots.inst, combat)
    local base_bonus = slots:GetBaseDamageBonus()
    local combat_multiplier = combat ~= nil and combat.damagemultiplier or 1
    local external_multiplier = combat ~= nil and combat.externaldamagemultipliers ~= nil
        and combat.externaldamagemultipliers:Get() or 1
    local fixed_bonus = modifiers.fixed_damage_bonus or 0
    local attack = (base_damage + base_bonus) * combat_multiplier * external_multiplier + fixed_bonus
    local attack_detail = string.format(
        "(%s + %s) x %s x %s + %s = %s",
        FormatStatusNumber(base_damage),
        FormatStatusNumber(base_bonus),
        FormatStatusNumber(combat_multiplier),
        FormatStatusNumber(external_multiplier),
        FormatStatusNumber(fixed_bonus),
        FormatStatusNumber(attack)
    )

    local armor_absorb = GetArmorAbsorption(slots.inst)
    local external_absorb = health ~= nil and health.externalabsorbmodifiers ~= nil
        and health.externalabsorbmodifiers:Get() or 0
    local combat_reduction = slots:GetCombatDamageReduction()
    local basic_reduction = math.min(
        TUNING.KEI_BASIC_ATTRIBUTE_MAX_DAMAGE_REDUCTION or 90,
        math.max(0, modifiers.percent_damage_reduction or 0)
    ) / 100
    local remaining_damage = math.max(0, 1 - armor_absorb)
        * math.max(0, 1 - external_absorb)
        * math.max(0, 1 - combat_reduction)
        * math.max(0, 1 - basic_reduction)
    local defense = (1 - remaining_damage) * 100
    local defense_detail = string.format(
        "1 - %s%% x %s%% x %s%% x %s%% = %s%%",
        FormatStatusNumber((1 - armor_absorb) * 100),
        FormatStatusNumber((1 - external_absorb) * 100),
        FormatStatusNumber((1 - combat_reduction) * 100),
        FormatStatusNumber((1 - basic_reduction) * 100),
        FormatStatusNumber(defense)
    )

    if slots.inst._kei_status_attack ~= nil then
        slots.inst._kei_status_attack:set(attack)
    end
    if slots.inst._kei_status_defense ~= nil then
        slots.inst._kei_status_defense:set(defense)
    end
    if slots.inst._kei_status_attack_detail ~= nil then
        slots.inst._kei_status_attack_detail:set(attack_detail)
    end
    if slots.inst._kei_status_defense_detail ~= nil then
        slots.inst._kei_status_defense_detail:set(defense_detail)
    end
end

return StatusSummary