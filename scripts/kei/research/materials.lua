local Alice = require("kei/mini_alice")
local Slots = require("kei/protocols/slot_unlocks")
local Armor = require("kei/protocols/analysis/armor_upgrade")
local Materials = {}

-- Shared by the research panel and the server. Disks replace items only.
function Materials.ExperienceCost(player, def)
    local unit = TUNING.KEI_EXPERIENCE_COST_PER_SLOT or 1000
    if def.upgrade == "slots" then return Slots.GetUnlockedSlots(player) * unit, true end
    if def.upgrade == "alice" then return Alice.GetUnlockedPages(player) * unit end
    if def.upgrade == "armor" then return Armor.GetExperienceCost(player) end
end

-- Both the client and a dedicated server may load English game strings.
local NAMES = {
    footballhat = "橄榄球头盔", armormarble = "大理石盔甲",
    armorskeleton = "骨头盔甲", ruins_bat = "铥矿棒",
    armorgrass = "草甲", armorwood = "木甲", bandage = "蜂蜜药膏",
    batwing = "蝙蝠翅膀", beefalowool = "牛毛", birdtrap = "捕鸟器",
    bluegem = "蓝宝石", boards = "木板", bugnet = "捕虫网",
    armorsnurtleshell = "蜗壳护甲", charcoal = "木炭", compass = "指南针", compost = "堆肥",
    cookiecuttershell = "饼干切割机壳", cutlichen = "苔藓", cutstone = "石砖", dragon_scales = "鳞片",
    dreadstone = "绝望石", driftwood_log = "浮木桩", dug_berrybush = "浆果丛",
    dug_grass = "草丛", dug_sapling = "小树苗", feather_crow = "乌鸦羽毛",
    featherpencil = "羽毛笔", fireflies = "萤火虫", fishingrod = "淡水钓竿",
    flint = "燧石", foliage = "蕨叶", fossil_piece = "化石碎片",
    froglegs = "蛙腿", malbatross_feather = "邪天翁羽毛",
    gears = "齿轮", golden_farm_hoe = "黄金园艺锄", goldnugget = "金块",
    redmooneye = "红色月眼", opalpreciousgem = "彩虹宝石", messagebottleempty = "空瓶子",
    gunpowder = "火药", purplemooneye = "紫色月眼", greenmooneye = "绿色月眼", yellowmooneye = "黄色月眼",
    healingsalve = "治疗药膏", healingsalve_fumarole = "避火膏", heatrock = "暖石",
    honey = "蜂蜜", houndstooth = "犬牙", ice = "冰",
    townportaltalisman = "沙之石",
    horrorfuel = "纯粹恐惧", wagpunk_bits = "废料",
    kei_crude_oil = "石油", kei_data_disk = "数据磁盘", lifeinjector = "强心针",
    wormlight_lesser = "小发光浆果", wormlight = "发光浆果",
    lightninggoathorn = "电羊角", manrabbit_tail = "兔绒",
    lightbulb = "荧光果", livinglog = "活木头", shroom_skin = "蘑菇皮", log = "木头",
    icehat = "冰帽", watermelonicle = "西瓜冰棍", sweettea = "舒缓茶",
    mandrake = "曼德拉草", supertacklecontainer = "超级钓具箱",
    marble = "大理石", minifan = "风车", mitegland = "火腺",
    meat = "大肉", smallmeat = "小肉",
    monstermeat = "怪物肉", moonglass = "月亮碎片", moonrockcrater = "带孔月岩",
    moonrocknugget = "月岩", mosquitosack = "蚊子血囊", nightmarefuel = "噩梦燃料",
    nitre = "硝石", ocean_trawler_kit = "海洋拖网捕鱼器套装", oceanfishingrod = "海钓竿",
    orangegem = "橙宝石", papyrus = "莎草纸", petals = "花瓣",
    petals_evil = "恶魔花瓣", pigskin = "猪皮", poop = "粪肥",
    purebrilliance = "纯粹辉煌", purplegem = "紫宝石", redgem = "红宝石",
    reviver = "告密的心", rope = "绳索", seeds = "种子",
    silk = "蜘蛛丝", slurtle_shellpieces = "蜗牛壳碎片", slurtleslime = "蜗牛黏液",
    soil_amender_fermented = "超级催长剂", fertilizer = "便便桶",
    soil_amender = "生长公式", spoiled_food = "腐烂食物", stinger = "蜂刺",
    telestaff = "传送法杖", orangestaff = "懒人法杖", vault_orb_refined = "传送宝珠碎片",
    alterguardianhatshard = "启迪碎片", thurible = "暗影香炉",
    tentaclespots = "触手皮", thulecite = "铥矿", thulecite_pieces = "铥矿碎片",
    tophat = "高礼帽", transistor = "电子元件", trap = "陷阱",
    trinket_6 = "烂电线", twigs = "树枝", waterballoon = "水球",
    yellowgem = "黄宝石",
}

function Materials.Describe(cost)
    local parts = {}
    for prefab, count in pairs(cost) do
        table.insert(parts, string.format("%s ×%d", NAMES[prefab] or STRINGS.NAMES[prefab:upper()] or prefab, count))
    end
    table.sort(parts)
    return table.concat(parts, "、")
end

local function Quantity(item)
    local stack = item.components.stackable
    return stack and stack:StackSize() or 1
end

-- Plan the entire bill before splitting any stack. Closed Alice pages remain
-- available, while pages above the player's unlock limit are never touched.
local function PayItems(player, def, use_disk)
    local cost = def.materials
    if use_disk then
        if not def.disk_cost then return false, "此研究没有磁盘替代价格。" end
        cost = { kei_data_disk = def.disk_cost }
    end
    if not cost or not next(cost) then
        return true
    end
    local bag = Alice.GetContainer(player)
    if not bag or bag.readonlycontainer then return false, "需要随身携带娇小爱丽丝。" end

    local missing, plan = {}, {}
    local occupied_box = false
    for name, amount in pairs(cost) do missing[name] = amount end
    for slot = 1, math.min(Alice.GetAccessibleSlotCount(player), bag:GetNumSlots()) do
        local item = bag:GetItemInSlot(slot)
        local needed = item and missing[item.prefab]
        if needed and not item.components.inventoryitem.islockedinslot and not item:HasTag("nocrafting") then
            if item.prefab == "supertacklecontainer" and not item.components.container:IsEmpty() then
                occupied_box = true
            else
                local take = math.min(needed, Quantity(item))
                plan[#plan+1] = { slot = slot, item = item, count = take }
                missing[item.prefab] = needed > take and needed - take or nil
                if not next(missing) then break end
            end
        end
    end
    if occupied_box and missing.supertacklecontainer then return false, "请先清空超级钓具箱。" end
    if next(missing) then return false, "娇小爱丽丝缺少 " .. Materials.Describe(missing) end

    local held = {}
    for _, entry in ipairs(plan) do
        local item = bag:GetItemInSlot(entry.slot)
        local piece
        if item == entry.item and Quantity(item) >= entry.count then
            if Quantity(item) == entry.count then
                piece = bag:RemoveItemBySlot(entry.slot)
            else
                piece = item.components.stackable:Get(entry.count)
            end
        end
        if not piece then
            -- Item callbacks may have moved a later stack. Restore anything
            -- already reserved, even if its original slot became occupied.
            for index, reserved in ipairs(held) do
                if not bag:GiveItem(reserved, plan[index].slot, nil, false) then
                    player.components.inventory:GiveItem(reserved, nil, player:GetPosition())
                end
            end
            return false, "娇小爱丽丝里的物品已变动，请重试。"
        end
        held[#held+1] = piece
    end
    for _, item in ipairs(held) do item:Remove() end
    return true
end

function Materials.Pay(player, def, use_disk)
    local amount, full = Materials.ExperienceCost(player, def)
    local xp = player.components.kei_experience
    if amount and (not xp or xp.current < amount or (full and not xp:IsFull())) then
        return false, string.format(full and "需要经验满格（%d 点）。" or "经验不足，需要 %d 点。", amount)
    end
    local paid, reason = PayItems(player, def, use_disk)
    if not paid then return false, reason end
    if amount then xp:DoDelta(-amount) end
    return true
end

return Materials
