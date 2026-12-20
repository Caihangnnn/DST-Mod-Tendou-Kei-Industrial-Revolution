-- The kit and deployed device share a design. Each device keeps its own bank,
-- inventory atlas, replicated flag and save key, including older Glowbell saves.
local Storage = require("kei/power/storage_visual")
local Wood = require("kei/power/wood_visual")
local Petrol = require("kei/power/petrol_visual")
local Cell = require("kei/power/cell_visual")
local Skin = {}

local function Design(device, suffix, name, description, visual, direct)
    -- Direct building recipes use the structure as both product and skin host.
    local kit = not direct and device .. "_item" or nil
    local icon = (kit or device) .. "_" .. suffix
    return {
        DEVICE = device, KIT = kit, VISUAL = visual,
        BUILD = device .. "_" .. suffix, ICON = icon,
        ATLAS = "images/inventoryimages/" .. icon .. ".xml",
        NAME = name, DESCRIPTION = description, RARITY = "Timeless",
        FLAG = "_kei_" .. suffix, SAVE = "kei_" .. suffix,
        NET = (visual == Storage and "kei_storage." or visual and "kei_lab." or "kei_lamp.") .. suffix,
        DIRTY = "kei" .. suffix .. "dirty",
    }
end

Skin.FLOOR = Design("kei_floorlamp_bristle_blossom", "glowbell", "萤花落地灯", "一缕微光，藏在低垂的花瓣里。")
Skin.SUN = Design("kei_sun_lamp", "sunbloom", "扶光日光灯", "两股藤蔓托起了一轮小太阳。")
Skin.LAB = Design("kei_research_center", "songharp", "栖羽琴台", "枝头歇着一位小小的演奏家。", require("kei/skins/songharp"))
Skin.LAB2 = Design("kei_research_center2", "honeyhorn", "蜂鸣花号", "蜜蜂在花间绕了个结。", require("kei/skins/honeyhorn"))
Skin.LAB3 = Design("kei_research_space", "wingchime", "蝶栖风铃", "蝶翅轻扇，四朵花铃依次摇曳。", require("kei/skins/wingchime"))
Skin.LAB4 = Design("kei_material_research_centre", "fireflyqin", "流萤抚琴", "花间三点流萤，拨响五弦清音。", require("kei/skins/fireflyqin"))
Skin.ANALYZER = Design("kei_genetic_analysis_station", "dewbell", "铃露探芽", "铃花垂下一滴露，照见种子里藏着的小秘密。", require("kei/skins/dewbell"), true)
Skin.SMART = Design("kei_smartbattery", "bellfruit", "辉叶金晶", "金光沿着晶面攀升，叶脉悄悄换了颜色。", Storage)
Skin.LARGE = Design("kei_largebattery", "fruitcluster", "金晶簇", "三颗晶石一起蓄电，金光从叶间一路升到晶尖。", Storage)
Skin.SOLAR = Design("kei_solar_panel", "sunseed", "含光叶", "金光沿叶脉汇入花心。根部开两朵花时发电 300 W，四朵全开时发电 600 W。")
Skin.SOLAR.NET = "kei_solar.sunseed"
Skin.SOLAR.SWAP = require("kei/power/solar_visual").Swap
Skin.WIND = Design("kei_wind_turbine", "windbloom", "三叶听风", "风过三叶，花从左边依次亮起。最右一朵半亮时发电 400 W，全亮时 500 W。", require("kei/power/wind"))
Skin.WIND.NET = "kei_wind.windbloom"
Skin.TIDE = Design("kei_turbine_reef", "tidebloom", "潮息海莲", "一呼一吸，盛起一颗潮汐。珠中水位越高，发出的电越多。")
Skin.TIDE.NET = "kei_tide.tidebloom"
Skin.TIDE.SWAP = require("kei/power/tidal").Swap
Skin.WELL = Design("kei_oil_well", "ambercone", "琥珀松塔", "松鳞一张一合，金色的树脂汇进左边的琥珀囊。每当它盛满，井里就多出一份原油。")
Skin.WELL.NET = "kei_oil.ambercone"
Skin.WELL.DEFAULT_BUILD = "kei_geyser_oil_cap"
Skin.WELL.SWAP = require("kei/power/oil_well").Swap
Skin.HEATER = Design("kei_space_heater", "emberbloom", "炽苞暖莲", "朱红的花瓣藏着一颗琥珀色的火种。通电后，花苞舒展，暖意也跟着冒了出来。")
Skin.HEATER.NET = "kei_thermal.emberbloom"
Skin.HEATER.SWAP = require("kei/power/thermal_visual").SwapHeater
Skin.FAN = Design("kei_fanice", "frostlotus", "霜轮冰莲", "冰块凝成一高一低两颗冰晶，冰鱼在右侧结出一颗青蓝晶芽。")
Skin.FAN.NET = "kei_thermal.frostlotus"
Skin.FAN.SWAP = require("kei/power/thermal_visual").SwapFan
Skin.WOOD = Design("kei_generator_wood", "smokecap", "木烟孢炉菌", "菌褶间藏着一炉暖火。右侧琥珀色的树汁越满，剩下的木料就越多。")
Skin.WOOD.NET = "kei_wood.smokecap"
Skin.WOOD.SWAP = Wood.Swap
Skin.PETROL = Design("kei_generator_petrol", "emberbamboo", "鸣焰竹", "左边的竹缝里藏着油量，金光越高，余油越多。发电时，三根斜口竹轮流吐烟。")
Skin.PETROL.NET = "kei_petrol.emberbamboo"
Skin.PETROL.SWAP = Petrol.Swap
Skin.NUCLEAR = Design("kei_generator_nuclear", "moonlotus", "月核穹环莲", "一枚启迪碎片浮上莲心。星环转动时，藤上的四朵月光花一同亮起。", require("kei/skins/moonlotus"))
Skin.NUCLEAR.NET = "kei_reactor.moonlotus"
Skin.WHEEL = Design("kei_rabbit_wheel", "acornwheel", "橡果竹轮", "兔子跑得正欢，轴心的橡果也亮了起来。")
Skin.WHEEL.NET = "kei_wheel.acornwheel"
Skin.PORTABLE = Design("kei_portable_generator", "starlotus", "折瓣星莲环", "收起时，一滴露珠藏在花苞上。展开后，三朵白莲托起一颗星。")
Skin.PORTABLE.NET = "kei_portable.starlotus"
Skin.CHARGER = Design("kei_electrobank_charger_small", "dewlotus", "凝露金莲", "清水绕茎而上，莲子随充电进度一颗颗点亮。充满的金露停在右前方的荷叶上。")
Skin.CHARGER.NET = "kei_cell.dewlotus"
Skin.CHARGER.SWAP = Cell.Swap
Skin.DISCHARGER = Design("kei_electrobank_discharger_large", "rilllotus", "流泉青莲", "莲子映出剩余电量。供电时，清泉沿花瓣落到荷叶上，再流回盆中。")
Skin.DISCHARGER.NET = "kei_cell.rilllotus"
Skin.DISCHARGER.SWAP = Cell.Swap
Skin.MINER = Design("kei_data_miner", "lightcore", "悬浮光核", "根尖拾起微光，沿着叶脉凝成一颗光核。根间亮起金星时，就有磁盘可取了。")
Skin.MINER.NET = "kei_miner.lightcore"
Skin.MINER.SWAP = require("kei/power/miner_visual").Swap
Skin.PROJECTOR = Design("kei_plant_projector", "heartwood", "年轮幻圃", "树桩托起翠绿的植影，木纹里的金芽随它一起生长。", nil, true)
Skin.PROJECTOR.NET = "kei_plant_projector.heartwood"
Skin.PROJECTOR.SWAP = require("kei/crops/projection_field").Swap
-- Keep the two lamp lookups used by existing appearance tools.
Skin.FLOOR.LAMP, Skin.SUN.LAMP = Skin.FLOOR.DEVICE, Skin.SUN.DEVICE
Skin.LAMPS = { [Skin.FLOOR.LAMP] = Skin.FLOOR, [Skin.SUN.LAMP] = Skin.SUN }
Skin.ALL = { Skin.FLOOR, Skin.SUN, Skin.LAB, Skin.LAB2, Skin.LAB3, Skin.LAB4, Skin.SMART, Skin.LARGE, Skin.SOLAR, Skin.WIND, Skin.TIDE, Skin.WELL, Skin.HEATER, Skin.FAN, Skin.WOOD, Skin.PETROL, Skin.NUCLEAR, Skin.WHEEL, Skin.PORTABLE, Skin.ANALYZER, Skin.CHARGER, Skin.DISCHARGER, Skin.MINER, Skin.PROJECTOR }
Skin.KITS, Skin.DEVICES = {}, {}
for _, style in ipairs(Skin.ALL) do
    if style.KIT then Skin.KITS[style.KIT] = style end
    Skin.DEVICES[style.DEVICE] = style
end

function Skin.IsEnabled(inst)
    local style = inst._kei_device_style
    return style ~= nil and inst[style.FLAG]:value()
end

local function RefreshIdentity(inst)
    local style = inst._kei_device_style
    local enabled = Skin.IsEnabled(inst)
    inst.override_skinname = enabled and (inst.prefab == style.KIT and style.ICON or style.BUILD) or nil
    inst.skin_build_name = enabled and style.BUILD or nil
    if inst.prefab == style.KIT then
        -- The controller caches placers by name. Swap the preview as well.
        inst.overridedeployplacername = enabled and (style.ICON .. "_placer") or nil
    elseif style == Skin.CHARGER or style == Skin.DISCHARGER then
        if not TheWorld.ismastersim then Cell.RefreshAppearance(inst) end
    elseif style == Skin.WOOD then
        Wood.ApplyAppearance(inst, enabled)
    elseif style == Skin.PETROL then
        Petrol.ApplyAppearance(inst, enabled)
    elseif style.VISUAL or style == Skin.HEATER or style == Skin.MINER then
        -- The next lighting tick must also refresh a swap in constant light.
        inst._kei_lab_red = nil
        -- Match the new bank on the first visible frame of a sweeper swap.
        if inst.RefreshReactorLighting and inst._kei_lab_light_task then
            inst:RefreshReactorLighting()
        end
    end
end

function Skin.Attach(inst, style)
    inst._kei_device_style = style
    inst[style.FLAG] = net_bool(inst.GUID, style.NET, style.DIRTY)
    if not TheWorld.ismastersim then
        inst:ListenForEvent(style.DIRTY, RefreshIdentity)
        inst:DoTaskInTime(0, RefreshIdentity)
    end
end

function Skin.Set(inst, enabled)
    local style = inst._kei_device_style
    if not TheWorld.ismastersim or style == nil then return end
    if not enabled and (inst.skinname == style.ICON or inst.skinname == style.BUILD) then
        inst.skinname, inst.skin_id = nil, nil
    end
    if Skin.IsEnabled(inst) == enabled then return end
    inst[style.FLAG]:set(enabled)
    RefreshIdentity(inst)
    local anim = inst.AnimState
    local default = style.DEFAULT_BUILD or style.DEVICE
    local bank = enabled and style.BUILD or default
    -- The folded generator keeps a socket, its own clip and two inventory images.
    if style == Skin.PORTABLE then return inst:SwapKeiGeneratorSkin(bank, enabled) end
    if inst.prefab == style.KIT then
        anim:SetBank(bank)
        anim:SetBuild(bank)
        anim:PlayAnimation(style.ITEM_ANIM, true)
        local item = inst.components.inventoryitem
        item.atlasname = enabled and style.ATLAS or style.DEFAULT_ATLAS
        item:ChangeImageName(enabled and style.ICON or default)
        return
    end

    -- Matching clips retain their current animation time when changing banks.
    if style.SWAP then
        return style.SWAP(inst, bank)
    end
    if style.VISUAL then
        return style.VISUAL.Swap(inst, bank, enabled)
    end

    -- Deployment, warm-up and the lit loop share frame indices within each pair.
    -- The default unlit poses are shorter than the plants' idle animations.
    local powered = inst._kei_powered:value()
    local deploying = anim:IsCurrentAnimation("deploy") or anim:IsCurrentAnimation("deploy_lit")
    local warming = powered and anim:IsCurrentAnimation("warm_up")
    local loop = powered and "on" or "off"
    local frame = (deploying or warming or (powered and anim:IsCurrentAnimation(loop))) and anim:GetCurrentAnimationFrame() or 0
    anim:SetBank(bank)
    anim:SetBuild(bank)
    anim:SetSymbolLightOverride("lamp_lit", 1)
    if deploying or warming then
        anim:PlayAnimation(warming and "warm_up" or (powered and "deploy_lit" or "deploy"), false)
        anim:SetFrame(frame)
        anim:PushAnimation(loop, true)
    else
        anim:PlayAnimation(loop, true)
        anim:SetFrame(frame)
    end
end

function Skin.Save(inst, data)
    if Skin.IsEnabled(inst) then data[inst._kei_device_style.SAVE] = true end
end

function Skin.Load(inst, data)
    if data and data[inst._kei_device_style.SAVE] then Skin.Set(inst, true) end
end

function Skin.OnPreBuilt(inst, builder)
    if builder.components.builder._kei_device_build == inst._kei_device_style then Skin.Set(inst, true) end
end

local function ClearDeviceSkin(inst)
    Skin.Set(inst, false)
end

function Skin.MakePrefab(base, id)
    local style = Skin.KITS[base] or Skin.DEVICES[base]
    -- CreatePrefabSkin resolves this callback immediately under strict.lua.
    rawset(_G, base .. "_clear_fn", ClearDeviceSkin)
    return CreatePrefabSkin(id, {
        base_prefab = base,
        type = "item",
        rarity = style.RARITY,
        skin_tags = { "KEI", "CRAFTABLE", "NATURE" },
        build_name_override = style.BUILD,
        init_fn = function(inst) Skin.Set(inst, true) end,
    })
end

return Skin
