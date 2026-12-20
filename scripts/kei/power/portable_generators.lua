local Cores = require("kei/power/generator_cores")
local Charging = require("kei/power/generator_charging")
local Skin = require("kei/skins/floorlamp")
local Lotus = require("kei/skins/starlotus")
local Generator = {}
local BANK = "kei_portable_generator"
local ATLAS = "images/inventoryimages/kei_portable_generators.xml"
local FIELD_LAYERS = {
    "holo_beam_back", "holo_beam_front", "holo_mote_1", "holo_mote_2", "holo_mote_3",
    "holo_mote_4", "holo_mote_5", "arc_left", "arc_middle", "arc_right",
}
local SCAN_LAYERS = { "scan_ring_back", "scan_ring_front", "lunar_scan_back", "lunar_scan_front" }
local LUNAR_OVERRIDES = { holo_beam_back = "lunar_beam_back", holo_beam_front = "lunar_beam_front", core_halo = "lunar_halo" }
local COLOURS = {
    redgem = { 1, .25, .31 }, bluegem = { .32, .62, 1 }, purplegem = { .78, .37, 1 },
    orangegem = { 1, .57, .22 }, yellowgem = { 1, .87, .32 }, greengem = { .38, .98, .60 },
    lunar_seed = { .58, 1, .86 }, alterguardianhatshard = { .46, .96, .96 },
}

function Generator.CanInsert(inst, item)
    return Charging.IsGenerator(inst) and inst:HasTag("trader") and not inst:HasTag("INLIMBO")
        and item ~= nil and Cores.IsInsertable(item.prefab)
end

function Generator.CanPackUp(inst, doer)
    return Charging.IsGenerator(inst) and not inst:HasAnyTag("NOCLICK", "INLIMBO")
        and doer ~= nil and doer:HasTag("kei") and not doer:HasTag("playerghost")
end

function Generator.CanRemoveCore(inst, doer)
    return Generator.CanPackUp(inst, doer) and Cores.IsPermanent(Cores.GetName(inst))
end

function Generator.RemoveCore(inst, doer)
    if not Generator.CanRemoveCore(inst, doer) then return false end
    local core = inst.components.kei_generator_coreholder
    if not core:Release(doer) then return false end
    core:Refresh()
    return true
end

local function Show(anim, symbol, enabled)
    if enabled then anim:Show(symbol) else anim:Hide(symbol) end
end

local function SetCoreSymbols(anim, name, shardfx, lotus)
    local gem = name ~= nil and name:sub(-3) == "gem"
    Show(anim, "gem3", gem)
    if lotus then
        anim:ClearOverrideSymbol("gem3")
        Show(anim, "crystal_sheen", name ~= nil)
        Show(anim, "bloom_east", name ~= nil)
    elseif gem then
        anim:OverrideSymbol("gem3", "gems", "swap_" .. name)
    end
    Show(anim, "lunar_seed_core", name == "lunar_seed")
    Show(anim, "shard", name == "alterguardianhatshard" and not shardfx)
    local large = name == "lunar_seed"
    for _, layer in ipairs(FIELD_LAYERS) do Show(anim, layer, name ~= nil) end
    Show(anim, "scan_ring_back", name ~= nil and not large)
    Show(anim, "scan_ring_front", name ~= nil and not large)
    Show(anim, "lunar_scan_back", large)
    Show(anim, "lunar_scan_front", large)
    for symbol, override in pairs(LUNAR_OVERRIDES) do
        if large and not lotus then anim:OverrideSymbol(symbol, BANK, override) else anim:ClearOverrideSymbol(symbol) end
    end
    if name ~= nil then
        anim:OverrideSymbol("folded", lotus and Skin.PORTABLE.BUILD or BANK, "folded_socketed")
    else
        anim:ClearOverrideSymbol("folded")
    end
end

function Generator.SetPlacerCore(anim, id, lotus)
    local name = Cores.FromID(id)
    SetCoreSymbols(anim, name, nil, lotus)
    if lotus then
        Lotus.SetAppearance(anim, true)
        if name then Lotus.Tint(anim, name, COLOURS[name], 1) end
    end
    anim:Hide("core_halo")
end

function Generator.InitializeArt(inst)
    local anim = inst.AnimState
    anim:SetBank(BANK)
    anim:SetBuild(BANK)
    anim:SetSymbolLightOverride("core_halo", 1)
    anim:SetSymbolLightOverride("lunar_seed_core", .5)
    for _, layer in ipairs(FIELD_LAYERS) do anim:SetSymbolLightOverride(layer, 1) end
    for _, layer in ipairs(SCAN_LAYERS) do anim:SetSymbolLightOverride(layer, 1) end
    for _, layer in ipairs({ "arc_left", "arc_middle", "arc_right", "scan_ring_front", "lunar_scan_front" }) do
        anim:SetSymbolBloom(layer)
    end
    Generator.SetPlacerCore(anim, 0)
end

local function SetFieldLight(anim, level, touch, lotus)
    local power = .42 + .58 * level
    if lotus then Lotus.SetFieldLight(anim, power, touch) end
    for _, layer in ipairs(FIELD_LAYERS) do
        local idle = layer:sub(1, 4) == "arc_" and .92 or .79
        anim:SetSymbolMultColour(layer, .87, .98, 1, power * (idle + (1 - idle) * touch))
    end
    for _, layer in ipairs(SCAN_LAYERS) do
        anim:SetSymbolMultColour(layer, .89, .98, 1, power * (.74 + .26 * touch))
    end
end

local function CancelRamp(inst)
    if inst._kei_field_ramp ~= nil then
        inst._kei_field_ramp:Cancel()
        inst._kei_field_ramp = nil
    end
end

-- 扫描沿同一条时间线连续变速。松手或再次触摸时，从当时的速度折返。
function Generator.SetTouching(inst, active)
    CancelRamp(inst)
    local start, target = inst._kei_field_mix or 0, active and 1 or 0
    if start == target then return end
    local since = GetTime()
    local duration = .40 * math.abs(target - start)
    inst._kei_field_ramp = inst:DoPeriodicTask(2 * FRAMES, function()
        local t = math.min(1, (GetTime() - since) / duration)
        local mix = t < 1 and start + (target - start) * t * t * (3 - 2 * t) or target
        inst._kei_field_mix = mix
        inst.AnimState:SetDeltaTimeMultiplier(1 + mix)
        SetFieldLight(inst.AnimState, inst._kei_brightness / 100, mix, Skin.IsEnabled(inst))
        if t >= 1 then CancelRamp(inst) end
    end, 2 * FRAMES)
end

local SPORES = { _red = COLOURS.redgem, _green = COLOURS.greengem, _blue = COLOURS.bluegem }

local function ApplyPower(anim, core, level, touch, lotus)
    local name = core.name
    local rgb = core.item and SPORES[core.item._shardcolour] or COLOURS[name]
    Show(anim, "core_halo", rgb ~= nil)
    if rgb ~= nil then
        SetFieldLight(anim, level, touch or 0, lotus)
        if lotus then
            Lotus.Tint(anim, name, rgb, level)
        else
            local value = .28 + .72 * level
            anim:SetSymbolMultColour("gem3", value * (.32 + .68 * rgb[1]), value * (.32 + .68 * rgb[2]),
                value * (.32 + .68 * rgb[3]), 1)
            anim:SetSymbolLightOverride("gem3", .08 + .62 * level)
            anim:SetSymbolMultColour("core_halo", rgb[1], rgb[2], rgb[3], level)
        end
    end
    return rgb
end

local function ShowShard(inst, item)
    local fx = inst:SpawnChild("alterguardianhatshard_symbol_fx")
    fx:SetupFxFromHatShard(item)
    fx.Follower:FollowSymbol(inst.GUID, "lunar_origin", 0, 0, 0, true)
    fx.AnimState:SetScale(80 / 98, 80 / 98)
    return fx
end

-- An unskinned shard uses the game's follower. The lotus draws its own
-- prism between the two halves of the orbit, preserving the spore colour.
local function RefreshAppearance(inst, core, lotus)
    local item, name = inst.components.inventoryitem, core.name
    local style = Skin.PORTABLE
    local icon = lotus and (item and style.ICON or style.BUILD) or BANK
    if name ~= nil then icon = icon .. "_socketed" end
    if inst._kei_shard_fx ~= nil then
        inst._kei_shard_fx:Remove()
        inst._kei_shard_fx = nil
    end
    if item then
        item.atlasname = lotus and style.ATLAS or ATLAS
        item:ChangeImageName(icon)
    else
        if not lotus and name == "alterguardianhatshard" then
            inst._kei_shard_fx = ShowShard(inst, core.item)
        end
        inst.MiniMapEntity:SetIcon(icon .. ".png")
    end
    SetCoreSymbols(inst.AnimState, name, inst._kei_shard_fx, lotus)
end

function Generator.SwapSkin(inst, bank, enabled)
    local core = inst.components.kei_generator_coreholder
    local idle = inst.components.inventoryitem and "idle_ground" or (core.name and "idle_charge" or "idle_empty")
    Lotus.Switch(inst.AnimState, bank, idle)
    Lotus.SetAppearance(inst.AnimState, enabled)
    RefreshAppearance(inst, core, enabled)
    ApplyPower(inst.AnimState, core, inst._kei_brightness / 100, inst._kei_field_mix, enabled)
end

function Generator.Refresh(inst)
    local core = inst.components.kei_generator_coreholder
    local name = core.name
    local changed = inst._kei_brightness == nil or inst._kei_display_gem ~= name
    local level = math.ceil(100 * core:GetPercent())
    if not changed and inst._kei_brightness == level then return end
    inst._kei_display_gem, inst._kei_brightness = name, level
    local lotus = Skin.IsEnabled(inst)
    if changed then RefreshAppearance(inst, core, lotus) end
    if inst.components.inventoryitem then return end
    if changed then
        CancelRamp(inst)
        inst._kei_field_mix = 0
        inst.AnimState:SetDeltaTimeMultiplier(1)
        inst.AnimState:PlayAnimation(name ~= nil and "idle_charge" or "idle_empty", true)
        if name ~= nil then
            inst.components.trader:Disable()
            if inst._kei_core_fx == nil then
                inst._kei_core_fx = inst:SpawnChild("kei_generator_discharge_fx")
            end
            local anchor = name == "lunar_seed" and "lunar_field_origin" or "field_origin"
            inst._kei_core_fx.Follower:FollowSymbol(inst.GUID, anchor, 0, 0, 0)
        else
            inst.components.trader:Enable()
        end
        Charging.SetAvailable(inst, name ~= nil)
        if name == nil and inst._kei_core_fx ~= nil then
            inst._kei_core_fx:Remove()
            inst._kei_core_fx = nil
        end
    end
    local rgb = ApplyPower(inst.AnimState, core, level / 100, inst._kei_field_mix, lotus)
    if inst._kei_core_fx ~= nil then
        inst._kei_core_fx.Light:SetColour(unpack(rgb))
        inst._kei_core_fx.Light:SetRadius(.30 + 1.55 * level / 100)
        inst._kei_core_fx.Light:SetIntensity(.20 + .35 * level / 100)
    end
end

function Generator.PlayCollapse(inst, item, into_inventory)
    local core = item.components.kei_generator_coreholder
    local fx = item
    local lotus = Skin.IsEnabled(item)
    if into_inventory then
        fx = SpawnPrefab("kei_generator_packup_fx")
        if lotus then
            fx.AnimState:SetBankAndPlayAnimation(Skin.PORTABLE.BUILD, "collapse", false)
            fx.AnimState:SetBuild(Skin.PORTABLE.BUILD)
            Lotus.SetAppearance(fx.AnimState, true)
        end
        local x, y, z = inst.Transform:GetWorldPosition()
        local platform = inst:GetCurrentPlatform()
        if platform ~= nil then
            fx.entity:SetParent(platform.entity)
            x, y, z = platform.entity:WorldToLocalSpace(x, y, z)
        end
        fx.Transform:SetPosition(x, y, z)
    else
        fx.AnimState:PlayAnimation("collapse")
        fx.AnimState:PushAnimation("idle_ground", true)
    end
    local shard = not lotus and core.name == "alterguardianhatshard" and ShowShard(fx, core.item) or nil
    SetCoreSymbols(fx.AnimState, core.name, shard, lotus)
    ApplyPower(fx.AnimState, core, core:GetPercent(), 0, lotus)
    if shard ~= nil and fx == item then
        item._kei_shard_fx = shard
        shard:DoTaskInTime(fx.AnimState:GetCurrentAnimationLength(), function()
            item._kei_shard_fx = nil
            shard:Remove()
        end)
    end
end

return Generator
