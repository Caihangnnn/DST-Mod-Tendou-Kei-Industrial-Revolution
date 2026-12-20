local Enchantment = {}

local MAX_ENCHANTS = 4

local function GetComponent(inst)
    return inst ~= nil and inst.components ~= nil and inst.components.hh_equip or nil
end

local function CopyEnchantments(enchantments)
    if type(enchantments) ~= "table" then
        return nil
    end

    local result = {}
    for _, enchantment in ipairs(enchantments) do
        if type(enchantment) == "table"
            and type(enchantment.name) == "string"
        then
            table.insert(result, {
                name = enchantment.name,
                value = enchantment.value,
            })
        end
    end
    return #result > 0 and result or nil
end

local function CopyGems(gems)
    if type(gems) ~= "table" then
        return nil
    end

    local result = {}
    for _, gem_name in ipairs(gems) do
        if type(gem_name) == "string" and gem_name ~= "" then
            table.insert(result, gem_name)
        end
    end
    return #result > 0 and result or nil
end

Enchantment.CopyGems = CopyGems

function Enchantment.GetKey(enchantments, gems)
    local copied = CopyEnchantments(enchantments)
    local copied_gems = CopyGems(gems)
    if copied == nil and copied_gems == nil then
        return ""
    end

    local parts = {}
    if copied ~= nil then
        for _, enchantment in ipairs(copied) do
            table.insert(parts, tostring(enchantment.name) .. "=" .. tostring(enchantment.value))
        end
    end
    local key = table.concat(parts, "|")
    if copied_gems ~= nil then
        key = key .. "##" .. table.concat(copied_gems, ",")
    end
    return key
end

local function EnsureComponent(inst)
    local component = GetComponent(inst)
    if component ~= nil then
        return component
    end

    -- The component only exists when the enchantment mod is enabled. Keep the
    -- compatibility path optional so Kei remains usable on its own.
    if inst == nil or inst.AddComponent == nil then
        return nil
    end
    local success = pcall(inst.AddComponent, inst, "hh_equip")
    return success and GetComponent(inst) or nil
end

function Enchantment.Capture(inst)
    if TUNING.KEI_ANALYSIS_RECORD_ENCHANT ~= true then
        return nil
    end

    local component = GetComponent(inst)
    return component ~= nil and CopyEnchantments(component.equip_buff_list) or nil
end

function Enchantment.CaptureGems(inst)
    if TUNING.KEI_ANALYSIS_RECORD_ENCHANT ~= true then
        return nil
    end

    local component = GetComponent(inst)
    return component ~= nil and CopyGems(component.gems_list) or nil
end

function Enchantment.Apply(inst, enchantments, gems)
    if TUNING.KEI_ANALYSIS_RECORD_ENCHANT ~= true then
        return false
    end

    local copied = CopyEnchantments(enchantments)
    local copied_gems = CopyGems(gems)
    if copied == nil and copied_gems == nil then
        return false
    end

    local component = EnsureComponent(inst)
    if component == nil then
        return false
    end

    local applied = false

    if copied ~= nil and component.AddEquipBuff ~= nil then
        -- Analysis CDs can call SetAnalysisData during both creation and loading;
        -- the component may already have restored its own saved list.
        if type(component.equip_buff_list) == "table" and #component.equip_buff_list > 0 then
            applied = true
        else
            if component.SetEquipBuffLimit ~= nil then
                component:SetEquipBuffLimit(math.min(#copied, MAX_ENCHANTS))
            end
            for _, enchantment in ipairs(copied) do
                component:AddEquipBuff(enchantment.name, enchantment.value)
            end
            applied = true
        end
    end

    -- 兼容附魔 2.0 镶嵌宝石栏（gems_list），在附魔 1.0 下自动跳过。
    if copied_gems ~= nil and component.AddNewGem ~= nil then
        if type(component.gems_list) == "table" and #component.gems_list > 0 then
            applied = true
        else
            local count = #copied_gems
            component.gem_max_limit = math.max(tonumber(component.gem_max_limit) or 0, count)
            component.gem_current_limit = math.max(tonumber(component.gem_current_limit) or 0, count)
            for _, gem_name in ipairs(copied_gems) do
                component:AddNewGem(gem_name)
            end
            applied = true
        end
    end

    return applied
end

    -- Preserve the source equipment callbacks, then add the enchantment callbacks.
    -- This keeps effects such as virtual build discount functional.
function Enchantment.InstallVirtualArmorCallbacks(inst)
    local component = GetComponent(inst)
    local equippable = inst ~= nil and inst.components ~= nil and inst.components.equippable or nil
    if component == nil or equippable == nil or component.HandleEquipBuffToPlayer == nil then
        return
    end

    -- 保留原装备回调时，hh_equip 自身已经 hook 过一次 HandleEquipBuffToPlayer；
    -- 加一层幂等状态锁，保证虚拟护甲穿一次只生效一次、卸一次只移除一次。
    if not component._kei_virtual_buff_guarded then
        component._kei_virtual_buff_guarded = true
        local old_handle = component.HandleEquipBuffToPlayer
        component.HandleEquipBuffToPlayer = function(comp, owner, equip_bool, ...)
            local want_active = equip_bool == true
            if want_active then
                if comp._kei_virtual_buff_active then
                    return
                end
                comp._kei_virtual_buff_active = true
            else
                if not comp._kei_virtual_buff_active then
                    return
                end
                comp._kei_virtual_buff_active = false
            end
            return old_handle(comp, owner, equip_bool, ...)
        end
    end

    if equippable._kei_virtual_enchant_callbacks_installed then
        return
    end
    equippable._kei_virtual_enchant_callbacks_installed = true

    local source_on_equip = equippable.onequipfn
    local source_on_unequip = equippable.onunequipfn

    equippable:SetOnEquip(function(item, owner, from_ground)
        if source_on_equip ~= nil then
            source_on_equip(item, owner, from_ground)
        end
        if owner ~= nil and owner:IsValid() and owner:HasTag("player") then
            component:HandleEquipBuffToPlayer(owner, true)
        end
    end)
    equippable:SetOnUnequip(function(item, owner)
        if source_on_unequip ~= nil then
            source_on_unequip(item, owner)
        end
        if owner ~= nil and owner:IsValid() and owner:HasTag("player") then
            component:HandleEquipBuffToPlayer(owner, false)
        end
    end)
end

return Enchantment
