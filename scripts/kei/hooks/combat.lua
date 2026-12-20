local KeiTimeScale = require("kei/time_scale")

local function GetProtocolSlots(inst)
    return inst ~= nil and inst.components ~= nil and inst.components.kei_protocolslots or nil
end

local function HasKeiImmunity(inst, method, fallback_tag)
    local slots = GetProtocolSlots(inst)
    if slots ~= nil and slots[method] ~= nil then
        return slots[method](slots)
    end
    return inst ~= nil and fallback_tag ~= nil and inst:HasTag(fallback_tag) or false
end

local function IsKeiVirtualStaffOnCooldown(inst)
    return inst ~= nil
        and inst:HasTag("kei")
        and inst._kei_virtual_staff_equipped ~= nil
        and inst._kei_virtual_staff_equipped:value()
        and inst._kei_virtual_staff_on_cooldown ~= nil
        and inst._kei_virtual_staff_on_cooldown:value()
end

local function InstallKeiVirtualStaffAttackHooks(combat)
    if combat._kei_virtual_staff_attack_hooks_installed then
        return
    end
    combat._kei_virtual_staff_attack_hooks_installed = true

    local old_can_attack = combat.CanAttack
    combat.CanAttack = function(self, target, ...)
        local results = { old_can_attack(self, target, ...) }
        if results[1] and IsKeiVirtualStaffOnCooldown(self.inst) then
            results[1] = false
        end
        return unpack(results)
    end

    local old_locomotor_can_attack = combat.LocomotorCanAttack
    combat.LocomotorCanAttack = function(self, reached_dest, target, ...)
        local results = { old_locomotor_can_attack(self, reached_dest, target, ...) }
        if not results[2] and IsKeiVirtualStaffOnCooldown(self.inst) then
            results[3] = true
        end
        return unpack(results)
    end
end

AddComponentPostInit("combat", function(combat)
    KeiTimeScale.InstallCombatHooks(combat)
    InstallKeiVirtualStaffAttackHooks(combat)
end)

-- Player attack prediction runs through combat_replica on clients, so apply
-- the same read-only cooldown gate there as well.
AddClassPostConstruct("components/combat_replica", function(combat)
    InstallKeiVirtualStaffAttackHooks(combat)
    local is_valid_target = combat.IsValidTarget
    function combat:IsValidTarget(target)
        if target ~= nil and target:HasTag("kei_rotor_concealed") then return false end
        return is_valid_target(self, target)
    end
end)

-- Mirror SGwilson's "Left death state" assertions before GoToState runs
-- onexit. Health can already be positive here after external healing.
local function GuardKeiDeathTransitions(inst)
    local sg = inst.sg
    if sg._kei_death_guard then
        return
    end
    sg._kei_death_guard = true
    local go_to_state = sg.GoToState
    sg.GoToState = function(self, ...)
        local name = self.currentstate and self.currentstate.name
        if name == "death" then
            if not self.statemem.vinesaving and inst.components.revivablecorpse == nil then
                return
            end
        elseif name == "seamlessplayerswap_death" then
            if inst.components.revivablecorpse == nil then
                return
            end
        elseif name == "death_vinesave_pst" and not self.statemem.vinesaving then
            return
        end
        return go_to_state(self, ...)
    end
end

-- A new stategraph is created when a ghost returns to life.
AddStategraphPostInit("wilson", function(sg)
    for _, name in ipairs({ "death", "seamlessplayerswap_death", "death_vinesave_pst" }) do
        local state = sg.states[name]
        if state ~= nil then
            local onenter = state.onenter
            state.onenter = function(inst, ...)
                if inst:HasTag("kei") then
                    GuardKeiDeathTransitions(inst)
                end
                if onenter ~= nil then
                    return onenter(inst, ...)
                end
            end
        end
    end
end)

local KEI_CONTROL_IMMUNE_EVENTS = {
    suspended = true,
    repelled = true,
    feetslipped = true,
    freeze = true,
    yawn = true,
    knockedout = true,
    pinned = true,
    snared = true,
    mindcontrolled = true,
    devoured = true,
}

local function CallWithTempNoInterrupt(inst, fn, ...)
    if fn == nil then
        return nil
    end
    local sg = inst ~= nil and inst.sg or nil
    if sg == nil then
        return fn(inst, ...)
    end

    local had_nointerrupt = sg:HasStateTag("nointerrupt")
    if not had_nointerrupt then
        sg:AddStateTag("nointerrupt")
    end
    local ret = fn(inst, ...)
    if not had_nointerrupt and inst:IsValid() and inst.sg == sg then
        sg:RemoveStateTag("nointerrupt")
    end
    return ret
end

local function AddKeiStaggerImmunityToStategraph(sg)
    if sg.events == nil or sg.events.attacked == nil then
        return
    end

    local old_attacked_fn = sg.events.attacked.fn
    sg.events.attacked.fn = function(inst, data)
        if HasKeiImmunity(inst, "HasStaggerImmunity", "kei_stagger_immune") then
            return CallWithTempNoInterrupt(inst, old_attacked_fn, data)
        end
        return old_attacked_fn ~= nil and old_attacked_fn(inst, data) or nil
    end
end

AddStategraphPostInit("wilson", AddKeiStaggerImmunityToStategraph)
AddStategraphPostInit("wilson_client", AddKeiStaggerImmunityToStategraph)

local function AddKeiControlImmunityToStategraph(sg)
    if sg.events == nil then
        return
    end

    if sg.events.knockback ~= nil and sg.events.knockback.fn ~= nil then
        local old_knockback_fn = sg.events.knockback.fn
        sg.events.knockback.fn = function(inst, data)
            if HasKeiImmunity(inst, "HasControlImmunity", "kei_control_immune") then
                return CallWithTempNoInterrupt(inst, old_knockback_fn, data)
            end
            return old_knockback_fn(inst, data)
        end
    end

    for eventname in pairs(KEI_CONTROL_IMMUNE_EVENTS) do
        local event = sg.events[eventname]
        if event ~= nil and event.fn ~= nil then
            local old_fn = event.fn
            event.fn = function(inst, ...)
                if HasKeiImmunity(inst, "HasControlImmunity", "kei_control_immune") then
                    return
                end
                return old_fn(inst, ...)
            end
        end
    end
end

AddStategraphPostInit("wilson", AddKeiControlImmunityToStategraph)
AddStategraphPostInit("wilson_client", AddKeiControlImmunityToStategraph)

local function GetKeiAttackSpeedMult(inst)
    if inst == nil then
        return 1
    end

    local mult = 1
    local slots = GetProtocolSlots(inst)
    if (slots ~= nil and slots.HasMutatedBeargerAttackSpeed ~= nil
        and slots:HasMutatedBeargerAttackSpeed())
        or (slots == nil and inst:HasTag("kei_attack_speed_boost"))
    then
        mult = mult * (TUNING.KEI_MUTATEDBEARGER_ATTACK_SPEED_MULT or 1)
    end
    if (slots ~= nil and slots.HasVaultPillarGuardSpeed ~= nil
        and slots:HasVaultPillarGuardSpeed())
        or (slots == nil and inst:HasTag("kei_vault_pillar_guard_speed"))
    then
        mult = mult * (TUNING.KEI_VAULT_PILLAR_GUARD_ATTACK_SPEED_MULT or 1)
    end
    return mult > 1 and mult or 1
end

local function ApplyKeiAttackSpeedToAttackState(inst, state)
    if inst.sg == nil or inst.sg.currentstate ~= state then
        return
    end

    local mult = GetKeiAttackSpeedMult(inst)
    if mult <= 1 then
        return
    end

    inst.sg.statemem.kei_attack_speed_mult = mult

    local combat = inst.components ~= nil and inst.components.combat or nil
    if combat ~= nil and combat.laststartattacktime ~= nil then
        local period = combat.min_attack_period or 0
        if period > 0 then
            combat.laststartattacktime = combat.laststartattacktime - period * (1 - 1 / mult)
        end
    end

    if inst.AnimState ~= nil then
        inst.AnimState:SetDeltaTimeMultiplier(mult * KeiTimeScale.GetMultiplier(inst))
    end

    if type(inst.sg.timeout) == "number" and inst.sg.timeout > 0 then
        inst.sg:SetTimeout(inst.sg.timeout / mult)
    end
end

local function ClearKeiAttackSpeedFromAttackState(inst)
    if inst.sg ~= nil
        and inst.sg.statemem ~= nil
        and inst.sg.statemem.kei_attack_speed_mult ~= nil
        and inst.AnimState ~= nil then
        KeiTimeScale.RefreshAnimation(inst)
    end
end

local function GetKeiEquippedHandItem(inst)
    if inst.components ~= nil
        and inst.components.inventory ~= nil then
        return inst.components.inventory:GetEquippedItem(EQUIPSLOTS.HANDS)
    end
    if inst.replica ~= nil
        and inst.replica.inventory ~= nil then
        return inst.replica.inventory:GetEquippedItem(EQUIPSLOTS.HANDS)
    end
    return nil
end

local function GetWeaponAttackRange(item)
    if item == nil then
        return nil
    end
    if item.components ~= nil
        and item.components.weapon ~= nil then
        return item.components.weapon.attackrange or 0
    end
    if item.replica ~= nil
        and item.replica.inventoryitem ~= nil
        and item.replica.inventoryitem.IsWeapon ~= nil
        and item.replica.inventoryitem:IsWeapon() then
        return item.replica.inventoryitem:AttackRange() or 0
    end
    return nil
end

local function IsKeiRiding(inst)
    if inst.components ~= nil
        and inst.components.rider ~= nil then
        return inst.components.rider:IsRiding()
    end
    if inst.replica ~= nil
        and inst.replica.rider ~= nil then
        return inst.replica.rider:IsRiding()
    end
    return false
end

local function ShouldUseKeiVaultPillarGuardSpinAttack(inst)
    if inst == nil
        or not HasKeiImmunity(inst, "HasVaultPillarGuardSpin", "kei_vault_pillar_guard_spin")
        or inst:HasTag("playerghost")
        or inst:HasTag("kei_dormant")
        or IsKeiRiding(inst)
    then
        return false
    end

    local equip = GetKeiEquippedHandItem(inst)
    if equip == nil
        or equip:HasTag("punch")
        or equip:HasTag("projectile")
        or equip:HasTag("rangedweapon")
    then
        return false
    end

    local range = GetWeaponAttackRange(equip)
    return range ~= nil and range <= 1
end

local function ApplyKeiVaultPillarGuardSpinAttack(inst, state)
    if inst.sg == nil
        or inst.sg.currentstate ~= state
        or not ShouldUseKeiVaultPillarGuardSpinAttack(inst)
    then
        return
    end

    inst.sg.statemem.kei_vault_pillar_guard_spin = true
    inst.AnimState:PlayAnimation("wx_spin_attack_loop_slow")
    inst.AnimState:PushAnimation("wx_spin_attack_pst", false)
end

local KEI_VAULT_PILLAR_GUARD_SPIN_MUST_TAGS = { "_combat" }
local KEI_VAULT_PILLAR_GUARD_SPIN_CANT_TAGS = {
    "INLIMBO",
    "NOCLICK",
    "FX",
    "decor",
    "companion",
    "flight",
    "invisible",
    "notarget",
    "noattack",
    "playerghost",
}

local function DoKeiVaultPillarGuardSpinAOE(inst)
    if TheWorld == nil
        or not TheWorld.ismastersim
        or inst.sg == nil
        or inst.sg.statemem == nil
        or not inst.sg.statemem.kei_vault_pillar_guard_spin
        or inst.components == nil
        or inst.components.combat == nil
    then
        return
    end

    local x, y, z = inst.Transform:GetWorldPosition()
    local attacktarget = inst.sg.statemem.attacktarget
    local radius = TUNING.WX78_SPIN_RADIUS or 2.1
    for _, target in ipairs(TheSim:FindEntities(
        x, y, z,
        radius + 3,
        KEI_VAULT_PILLAR_GUARD_SPIN_MUST_TAGS,
        KEI_VAULT_PILLAR_GUARD_SPIN_CANT_TAGS
    )) do
        if target ~= inst
            and target ~= attacktarget
            and target:IsValid()
            and target.entity:IsVisible()
            and target.components.health ~= nil
            and not target.components.health:IsDead()
            and inst.components.combat:CanTarget(target)
            and not inst.components.combat:IsAlly(target)
        then
            local range = radius + target:GetPhysicsRadius(0)
            if target:GetDistanceSqToPoint(x, y, z) < range * range then
                inst.components.combat:DoAttack(target)
            end
        end
    end
end

local function InsertStateTimelineEvent(timeline, event)
    if timeline == nil then
        return
    end
    local insert_index = #timeline + 1
    for index, timeline_event in ipairs(timeline) do
        if timeline_event.time > event.time then
            insert_index = index
            break
        end
    end
    table.insert(timeline, insert_index, event)
end

local function AddKeiAttackStateOverridesToStategraph(sg)
    local state = sg.states ~= nil and sg.states.attack or nil
    if state == nil then
        return
    end

    local old_onenter = state.onenter
    state.onenter = function(inst, ...)
        if old_onenter ~= nil then
            old_onenter(inst, ...)
        end
        ApplyKeiVaultPillarGuardSpinAttack(inst, state)
        ApplyKeiAttackSpeedToAttackState(inst, state)
    end

    local old_onexit = state.onexit
    state.onexit = function(inst, ...)
        if old_onexit ~= nil then
            old_onexit(inst, ...)
        end
        ClearKeiAttackSpeedFromAttackState(inst)
    end

    InsertStateTimelineEvent(state.timeline, TimeEvent(8 * FRAMES, DoKeiVaultPillarGuardSpinAOE))
end

AddStategraphPostInit("wilson", AddKeiAttackStateOverridesToStategraph)
AddStategraphPostInit("wilson_client", AddKeiAttackStateOverridesToStategraph)

KeiTimeScale.InstallStateGraphHook()

