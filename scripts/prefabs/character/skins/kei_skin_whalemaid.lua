local RegisterKeiSkin = require("kei/skins/registry")

local assets = {
    Asset("ANIM", "anim/kei_skin_whalemaid.zip"),
}

local skin = CreatePrefabSkin("kei_skin_whalemaid", {
    base_prefab = "kei",
    type = "base",
    skins = {
        normal_skin = "kei_skin_whalemaid",
        ghost_skin = "ghost_kei_build",
    },
    assets = assets,
    skin_tags = { "NORMAL", "KEI", "CHARACTER" },
    build_name_override = "kei_skin_whalemaid",
    share_bigportrait_name = "kei_none",
    rarity = "Character",
})

STRINGS.SKIN_NAMES = STRINGS.SKIN_NAMES or {}
STRINGS.SKIN_DESCRIPTIONS = STRINGS.SKIN_DESCRIPTIONS or {}
STRINGS.SKIN_QUOTES = STRINGS.SKIN_QUOTES or {}
STRINGS.SKIN_NAMES.kei_skin_whalemaid = "DS娘"
STRINGS.SKIN_DESCRIPTIONS.kei_skin_whalemaid = ""
STRINGS.SKIN_QUOTES.kei_skin_whalemaid = ""

RegisterKeiSkin("kei_skin_whalemaid")
return skin
