local Stickers = { atlas = "images/hud/kei_stickers.xml", list = {}, by_message = {} }

-- The order matches the numbered atlas elements; the readable message also
-- survives chat history and can be displayed by the game's text-only views.
local names = {
    "开心比耶", "比心贴贴", "委屈哭哭",
    "无语喝茶", "震惊炸毛", "生气傲娇",
    "吃瓜看戏", "晚安睡觉", "点赞加油",
    "问号思考", "害羞脸红", "张手抱抱",
    "得意叉腰", "害怕发抖", "打叉拒绝",
    "托腮期待", "认真画画", "摸鱼奶茶",
    "地铁老人看手机", "报警了", "盯",
    "敲木鱼", "狂敲键盘", "燃尽了",
    "给你一拳", "滑跪认错", "欧皇出金",
}

for index, name in ipairs(names) do
    local sticker = {
        name = name,
        texture = string.format("kei_sticker_%02d.tex", index),
        message = "[凯伊·" .. name .. "]",
    }
    Stickers.list[index] = sticker
    Stickers.by_message[sticker.message] = sticker
end

return Stickers
