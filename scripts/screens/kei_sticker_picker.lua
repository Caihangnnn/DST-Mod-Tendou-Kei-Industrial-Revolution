local Screen = require("widgets/screen")
local Image = require("widgets/image")
local Skin = require("widgets/kei_task_book_skin")
local Templates = require("widgets/redux/templates")
local Stickers = require("kei/stickers")

local COLUMNS = 9

local Picker = Class(Screen, function(self, whisper, send)
    Screen._ctor(self, "KeiStickerPicker")
    self:AddChild(Templates.BackgroundTint(.65))
    local root = self:AddChild(Templates.ScreenRoot())
    Skin.Art(root, "blueprint", 990, 408)
    local title = root:AddChild(Skin.Label(NEWFONT, 28,
        whisper and "凯伊表情 · 悄悄话" or "凯伊表情 · 公开聊天", Skin.ink))
    title:SetPosition(0, 172)
    self.close_button = Skin.Button(root, "pause_research", 70, 32, "关闭", 18)
    self.close_button:SetPosition(439, 172)
    self.close_button:SetOnClick(function() TheFrontEnd:PopScreen(self) end)

    self.buttons = {}
    for i, sticker in ipairs(Stickers.list) do
        local col, row = (i - 1) % COLUMNS, math.floor((i - 1) / COLUMNS)
        local button = Skin.Button(root, "pause_research", 102, 104, sticker.name, 16)
        button:SetPosition((col - 4) * 106, 89 - row * 110)
        button.text:SetPosition(0, -36)
        local icon = button:AddChild(Image(Stickers.atlas, sticker.texture))
        icon:SetSize(72, 72)
        icon:SetPosition(0, 10)
        icon:SetClickable(false)
        button:SetOnClick(function()
            TheFrontEnd:PopScreen(self)
            send(sticker)
        end)
        self.buttons[i] = button
    end
    for i, button in ipairs(self.buttons) do
        if (i - 1) % COLUMNS > 0 then button:SetFocusChangeDir(MOVE_LEFT, self.buttons[i - 1]) end
        if i % COLUMNS > 0 then button:SetFocusChangeDir(MOVE_RIGHT, self.buttons[i + 1]) end
        button:SetFocusChangeDir(MOVE_UP, self.buttons[i - COLUMNS] or self.close_button)
        if self.buttons[i + COLUMNS] then button:SetFocusChangeDir(MOVE_DOWN, self.buttons[i + COLUMNS]) end
    end
    self.close_button:SetFocusChangeDir(MOVE_DOWN, self.buttons[COLUMNS])
    self.default_focus = self.buttons[1]
end)

function Picker:OnControl(control, down)
    if Picker._base.OnControl(self, control, down) then return true end
    if control == CONTROL_CANCEL then
        if not down then TheFrontEnd:PopScreen(self) end
        return true
    end
end

return Picker
