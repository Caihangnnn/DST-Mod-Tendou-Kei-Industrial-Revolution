if TheNet:IsDedicated() then return end

local Image = require("widgets/image")
local Picker = require("screens/kei_sticker_picker")
local Skin = require("widgets/kei_task_book_skin")
local Stickers = require("kei/stickers")

AddClassPostConstruct("screens/chatinputscreen", function(chat)
    local function open()
        if chat.runtask or TheFrontEnd:GetActiveScreen() ~= chat then return end
        chat.chat_edit:SetEditing(false)
        TheFrontEnd:PushScreen(Picker(chat.whisper, function(sticker)
            if TheFrontEnd:GetActiveScreen() ~= chat then return end
            TheNet:Say(sticker.message, chat.whisper)
            if not chat:HasMessageToSend() then
                chat.chat_edit:SetEditing(false)
                chat:Close()
            end
        end))
    end

    -- The stock chat keeps the draft when focus moves into chat_queue_root.
    local button = Skin.Button(chat.chat_queue_root, "pause_research", 106, 40, "凯伊表情", 20)
    button:SetPosition(620, -665 + chat.chat_edit:GetLocalPosition().y)
    button:SetOnClick(open)
    chat.kei_sticker_button = button

    chat.chat_edit:SetPassControlToScreen(CONTROL_MENU_MISC_3, true)
    local oncontrol = chat.OnControl
    function chat:OnControl(control, down, ...)
        if control == CONTROL_MENU_MISC_3 and TheInput:ControllerAttached() then
            if not down then open() end
            return true
        end
        return oncontrol(self, control, down, ...)
    end
    local gethelp = chat.GetHelpText
    function chat:GetHelpText()
        local help = gethelp(self)
        if TheInput:ControllerAttached() then
            return help .. "  " .. TheInput:GetLocalizedControl(TheInput:GetControllerID(), CONTROL_MENU_MISC_3) .. " 凯伊表情"
        end
        return help
    end
end)

local function SetStickerImage(parent, sticker, size)
    local image = parent.kei_sticker_image
    if not image then
        image = parent:AddChild(Image(Stickers.atlas, sticker.texture))
        image:SetClickable(false)
        parent.kei_sticker_image = image
    elseif image.texture ~= sticker.texture then
        image:SetTexture(Stickers.atlas, sticker.texture)
    end
    image:SetSize(size, size)
    image:Show()
    return image
end

-- Both the live HUD and scrollback recycle these rows. Keep the sender,
-- whisper colours, text filtering and expiry under the native chat system.
AddClassPostConstruct("widgets/redux/chatline", function(line)
    local setdata = line.SetChatData
    function line:SetChatData(kind, alpha, message, ...)
        local sticker = kind == ChatTypes.Message and Stickers.by_message[message]
        setdata(self, kind, alpha, sticker and "" or message, ...)
        if sticker and alpha > 0 then
            local pos = self.message:GetLocalPosition()
            local width = self.message:GetRegionSize()
            local image = SetStickerImage(self.root, sticker, 31)
            image:SetPosition(pos.x - width / 2 + 15, pos.y)
            image:SetTint(1, 1, 1, alpha)
        elseif self.root.kei_sticker_image then
            self.root.kei_sticker_image:Hide()
        end
    end
    local updatealpha = line.UpdateAlpha
    function line:UpdateAlpha(alpha)
        updatealpha(self, alpha)
        local image = self.root.kei_sticker_image
        if image and image.shown then image:SetTint(1, 1, 1, alpha) end
    end
end)

-- Use the player's own speech widget so the sticker follows them and is
-- removed by the normal speech timeout, replacement and despawn paths.
AddPlayerPostInit(function(player)
    player:ListenForEvent("ontalk", function()
        local talker = player.components.talker
        local text = talker and talker.widget and talker.widget.text
        if not text then return end
        local sticker = Stickers.by_message[text:GetString()]
        if sticker then
            text:SetString("")
            SetStickerImage(text, sticker, 92):SetPosition(0, 30)
        elseif text.kei_sticker_image then
            text.kei_sticker_image:Hide()
        end
    end)
end)
