-- 能力勋章（Functional Medal）兼容模块：
-- 1) 解析光盘记录勋章等级、勋章组与肥力值；
-- 2) 虚拟勋章挂载前恢复等级、锁定肥力并屏蔽进化/自毁回调；
-- 3) 转发勋章移速加成，并把凯伊的虚拟勋章接入 EquipMedalWith* 查询；
-- 4) 保持与能力勋章一致的同组互斥规则，避免真实勋章与虚拟勋章互相拆标签。
local FunctionalMedal = {}

local VIRTUAL_MEDAL_SPEED_KEY = "kei_virtual_medal_speed"
local INFINITE_VIRTUAL_FERTILITY = 999999

local function GetMedalEquipSlot()
    return EQUIPSLOTS ~= nil and (EQUIPSLOTS.MEDAL or EQUIPSLOTS.NECK or EQUIPSLOTS.BODY) or nil
end

function FunctionalMedal.IsMedal(inst)
    return inst ~= nil
        and inst.HasTag ~= nil
        and inst:HasTag("medal")
end

function FunctionalMedal.IsFusionMedal(inst)
    return inst ~= nil
        and inst.HasTag ~= nil
        and inst:HasTag("multivariate_certificate")
end

function FunctionalMedal.GetGroupTag(inst)
    if inst == nil then
        return nil
    end
    return inst.grouptag or inst.prefab
end

function FunctionalMedal.CopyData(medal_data)
    if type(medal_data) ~= "table" then
        return nil
    end

    local result = {}
    local level = tonumber(medal_data.level)
    if level ~= nil and level >= 1 then
        result.level = math.floor(level)
    end
    if type(medal_data.group) == "string" and medal_data.group ~= "" then
        result.group = medal_data.group
    end
    local fertility = tonumber(medal_data.fertility)
    if fertility ~= nil then
        result.fertility = fertility
    end

    return next(result) ~= nil and result or nil
end

function FunctionalMedal.GetKey(medal_data)
    local copied = FunctionalMedal.CopyData(medal_data)
    if copied == nil then
        return ""
    end
    return tostring(copied.level or "")
        .. "|" .. tostring(copied.group or "")
        .. "|" .. tostring(copied.fertility ~= nil and 1 or 0)
end

function FunctionalMedal.Capture(target)
    if not FunctionalMedal.IsMedal(target) then
        return nil
    end

    return FunctionalMedal.CopyData({
        level = target.medal_level,
        group = FunctionalMedal.GetGroupTag(target),
        fertility = target.medal_fertility,
    })
end

function FunctionalMedal.PrepareBeforeLock(virtual, medal_data)
    if not FunctionalMedal.IsMedal(virtual) then
        return
    end

    local copied = FunctionalMedal.CopyData(medal_data)
    local target_level = copied ~= nil and copied.level or nil
    if target_level ~= nil and virtual.medal_level ~= nil then
        local max_level = tonumber(virtual.medal_level_max) or target_level
        local clamped = math.max(1, math.min(target_level, max_level))
        if clamped > virtual.medal_level and virtual.MedalLevelUp ~= nil then
            virtual:MedalLevelUp(clamped - virtual.medal_level)
        else
            virtual.medal_level = clamped
            if virtual.changemedallevelname ~= nil and virtual.changemedallevelname.set ~= nil then
                virtual.changemedallevelname:set(clamped)
            end
            if virtual.LevelUpFn ~= nil then
                virtual:LevelUpFn()
            end
        end
    end

    -- 植物/虫木勋章使用自定义字段 medal_fertility 消耗肥力，不走 finiteuses。
    if virtual.medal_fertility ~= nil
        or virtual:HasTag("needfertilize")
        or (copied ~= nil and copied.fertility ~= nil)
    then
        virtual.medal_fertility = math.max(
            INFINITE_VIRTUAL_FERTILITY,
            tonumber(virtual.medal_fertility) or 0,
            copied ~= nil and tonumber(copied.fertility) or 0
        )
    end

    -- 虚拟勋章不允许部署、吃材料升级或触发友善勋章自毁。
    if virtual.components ~= nil and virtual.components.deployable ~= nil then
        virtual:RemoveComponent("deployable")
    end
    virtual.medal_addexp_loot = nil
    virtual.medal_repair_common = nil
    if virtual.losefriendfn ~= nil then
        virtual.losefriendfn = function() end
    end
end

function FunctionalMedal.CleanAfterLock(virtual)
    if not FunctionalMedal.IsMedal(virtual) or virtual.components == nil then
        return
    end

    -- 双重保险：清掉耐久归零回调，避免低阶勋章进化并向真实背包刷出实体勋章。
    if virtual.components.finiteuses ~= nil then
        virtual.components.finiteuses.onfinished = nil
    end
    if virtual.components.fueled ~= nil then
        virtual.components.fueled.depleted = nil
    end
end

function FunctionalMedal.InstallVirtualCallbacks(virtual)
    if not FunctionalMedal.IsMedal(virtual) then
        return
    end

    local equippable = virtual.components ~= nil and virtual.components.equippable or nil
    if equippable == nil or equippable._kei_virtual_medal_callbacks_installed then
        return
    end
    equippable._kei_virtual_medal_callbacks_installed = true

    local source_on_equip = equippable.onequipfn
    local source_on_unequip = equippable.onunequipfn

    equippable:SetOnEquip(function(item, owner, from_ground)
        if source_on_equip ~= nil then
            source_on_equip(item, owner, from_ground)
        end
        if owner ~= nil and owner:IsValid() and owner.components ~= nil and owner.components.locomotor ~= nil then
            local mult = equippable.GetWalkSpeedMult ~= nil and equippable:GetWalkSpeedMult() or equippable.walkspeedmult
            if type(mult) == "number" and mult ~= 1 then
                owner.components.locomotor:SetExternalSpeedMultiplier(item, VIRTUAL_MEDAL_SPEED_KEY, mult)
            end
        end
    end)

    equippable:SetOnUnequip(function(item, owner)
        if source_on_unequip ~= nil then
            source_on_unequip(item, owner)
        end
        if owner ~= nil and owner:IsValid() and owner.components ~= nil and owner.components.locomotor ~= nil then
            owner.components.locomotor:RemoveExternalSpeedMultiplier(item, VIRTUAL_MEDAL_SPEED_KEY)
        end
    end)
end

local function AddItemMedalGroups(groups, item)
    if item == nil or not item:IsValid() then
        return
    end

    if FunctionalMedal.IsFusionMedal(item) then
        local container = item.components ~= nil and item.components.container or nil
        if container ~= nil and container.slots ~= nil then
            for _, child in pairs(container.slots) do
                if FunctionalMedal.IsMedal(child) then
                    local group = FunctionalMedal.GetGroupTag(child)
                    if group ~= nil then
                        groups[group] = true
                    end
                end
            end
        end
        return
    end

    if FunctionalMedal.IsMedal(item) then
        local group = FunctionalMedal.GetGroupTag(item)
        if group ~= nil then
            groups[group] = true
        end
    end
end

function FunctionalMedal.CollectRealMedalGroups(owner, extra_item)
    local groups = {}
    local inventory = owner ~= nil and owner.components ~= nil and owner.components.inventory or nil
    local slot = GetMedalEquipSlot()
    if inventory ~= nil and slot ~= nil then
        AddItemMedalGroups(groups, inventory:GetEquippedItem(slot))
    end
    if extra_item ~= nil then
        AddItemMedalGroups(groups, extra_item)
    end
    return groups
end

function FunctionalMedal.DetachConflictingVirtualMedals(owner, item)
    if owner == nil or item == nil then
        return
    end
    local slots = owner.components ~= nil and owner.components.kei_protocolslots or nil
    if slots == nil or slots.virtual_equips == nil then
        return
    end

    local groups = {}
    AddItemMedalGroups(groups, item)
    if next(groups) == nil then
        return
    end

    local to_remove = {}
    for protocol_slot, virtual in pairs(slots.virtual_equips) do
        if FunctionalMedal.IsMedal(virtual) then
            local group = FunctionalMedal.GetGroupTag(virtual)
            if group ~= nil and groups[group] then
                to_remove[#to_remove + 1] = protocol_slot
            end
        end
    end

    if #to_remove > 0 then
        for _, protocol_slot in ipairs(to_remove) do
            slots:RemoveVirtualEquip(protocol_slot)
        end
        slots._protocol_state_dirty = true
    end
end

local function ScheduleProtocolRefresh(owner)
    local slots = owner ~= nil and owner.components ~= nil and owner.components.kei_protocolslots or nil
    if slots ~= nil then
        slots._protocol_state_dirty = true
        if slots.ScheduleRefresh ~= nil then
            slots:ScheduleRefresh()
        end
    end
end

local function FindVirtualMedal(owner, predicate)
    local slots = owner ~= nil and owner.components ~= nil and owner.components.kei_protocolslots or nil
    if slots == nil or slots.ForEachVirtualEquipment == nil then
        return nil
    end

    local found = nil
    slots:ForEachVirtualEquipment(function(item)
        if found == nil and FunctionalMedal.IsMedal(item) and predicate(item) then
            found = item
        end
    end)
    return found
end

local function GuardFusionContainer(fusion_medal)
    if not FunctionalMedal.IsFusionMedal(fusion_medal) then
        return
    end
    local container = fusion_medal.components ~= nil and fusion_medal.components.container or nil
    if container == nil or container._kei_medal_insert_guarded then
        return
    end
    container._kei_medal_insert_guarded = true

    local function DetachBeforeInsert(item)
        local equippable = fusion_medal.components ~= nil and fusion_medal.components.equippable or nil
        if equippable == nil or not equippable:IsEquipped() then
            return
        end
        local inventoryitem = fusion_medal.components.inventoryitem
        local owner = inventoryitem ~= nil and inventoryitem:GetGrandOwner() or nil
        if owner ~= nil and owner:HasTag("kei") then
            FunctionalMedal.DetachConflictingVirtualMedals(owner, item)
        end
    end

    local old_GiveItem = container.GiveItem
    if old_GiveItem ~= nil then
        container.GiveItem = function(self, item, ...)
            DetachBeforeInsert(item)
            return old_GiveItem(self, item, ...)
        end
    end

    local function WrapActiveInsert(method_name)
        local old_fn = container[method_name]
        if old_fn == nil then
            return
        end
        container[method_name] = function(self, slot, opener, ...)
            local active_item = opener ~= nil
                and opener.components ~= nil
                and opener.components.inventory ~= nil
                and opener.components.inventory:GetActiveItem()
                or nil
            if active_item ~= nil then
                DetachBeforeInsert(active_item)
            end
            return old_fn(self, slot, opener, ...)
        end
    end

    WrapActiveInsert("PutOneOfActiveItemInSlot")
    WrapActiveInsert("PutAllOfActiveItemInSlot")
    WrapActiveInsert("SwapActiveItemWithSlot")
end

local function WrapMedalQuery(inventory, method_name, guard_key, predicate_factory)
    local current_fn = inventory[method_name]
    if current_fn == nil or inventory[guard_key] == current_fn then
        return
    end

    local wrapped = function(self, query, ...)
        local real_medal = current_fn(self, query, ...)
        if real_medal ~= nil then
            return real_medal
        end
        if query == nil then
            return nil
        end
        return FindVirtualMedal(self.inst, predicate_factory(query))
    end

    inventory[method_name] = wrapped
    inventory[guard_key] = wrapped
end

function FunctionalMedal.InstallInventoryHooks(inst)
    local inventory = inst ~= nil and inst.components ~= nil and inst.components.inventory or nil
    if inventory == nil then
        return
    end

    -- 能力勋章优先级为 -10001，其 EquipMedalWith* 会在凯伊之后挂上；
    -- 在角色 PrefabPostInit 及下一帧把虚拟勋章查询补在最外层。
    WrapMedalQuery(inventory, "EquipMedalWithName", "_kei_medal_query_name", function(name)
        return function(item)
            return item.prefab == name
        end
    end)

    WrapMedalQuery(inventory, "EquipMedalWithgroupTag", "_kei_medal_query_group", function(tag)
        return function(item)
            return item.grouptag ~= nil and item.grouptag == tag
        end
    end)

    WrapMedalQuery(inventory, "EquipMedalWithTag", "_kei_medal_query_tag", function(tag)
        return function(item)
            return item:HasTag(tag)
        end
    end)

    if inventory._kei_medal_equip_guard ~= inventory.Equip and inventory.Equip ~= nil then
        local old_Equip = inventory.Equip
        local function GuardedEquip(self, item, ...)
            if FunctionalMedal.IsMedal(item) or FunctionalMedal.IsFusionMedal(item) then
                -- 在真实勋章执行 onequipfn 之前，先把同组虚拟勋章卸下，
                -- 防止事后卸虚拟勋章误删真实勋章刚挂上的标签或回调。
                FunctionalMedal.DetachConflictingVirtualMedals(self.inst, item)
                if FunctionalMedal.IsFusionMedal(item) then
                    GuardFusionContainer(item)
                end
            end
            return old_Equip(self, item, ...)
        end
        inventory.Equip = GuardedEquip
        inventory._kei_medal_equip_guard = GuardedEquip
    end

    local medal_slot = GetMedalEquipSlot()
    local equipped = medal_slot ~= nil and inventory:GetEquippedItem(medal_slot) or nil
    if FunctionalMedal.IsFusionMedal(equipped) then
        GuardFusionContainer(equipped)
    end

    if not inst._kei_medal_equip_listeners_installed then
        inst._kei_medal_equip_listeners_installed = true
        inst:ListenForEvent("unequip", function(owner, data)
            local item = data ~= nil and data.item or nil
            if FunctionalMedal.IsMedal(item) or FunctionalMedal.IsFusionMedal(item) then
                ScheduleProtocolRefresh(owner)
            end
        end)
        inst:ListenForEvent("equip", function(owner, data)
            local item = data ~= nil and data.item or nil
            if FunctionalMedal.IsFusionMedal(item) then
                GuardFusionContainer(item)
                ScheduleProtocolRefresh(owner)
            elseif FunctionalMedal.IsMedal(item) then
                ScheduleProtocolRefresh(owner)
            end
        end)
    end
end

return FunctionalMedal
