local Screen = require "widgets/screen"
local Widget = require "widgets/widget"
local ImageButton = require "widgets/imagebutton"
local KeiTaskBookWidget = require "widgets/kei_task_book_widget"
local Skin = require "widgets/kei_task_book_skin"

local TASK_BOOK_UI_SAVE_KEY = "tendou_kei_task_book_ui"

local function GetSavedTab(owner)
    return owner ~= nil and owner._kei_taskbook_selected_tab or 1
end

local function LoadSavedTab(screen)
    local selection_revision = screen.book._tab_selection_revision
    TheSim:GetPersistentString(TASK_BOOK_UI_SAVE_KEY, function(success, data)
        if not success or data == nil or screen == nil or not screen.inst:IsValid() then
            return
        end

        local ok, saved = pcall(json.decode, data)
        local tab = ok and type(saved) == "table" and tonumber(saved.tab) or nil
        if tab ~= nil and screen.book ~= nil and screen.book.inst:IsValid()
            and screen.book._tab_selection_revision == selection_revision
            and tab >= 1 and tab <= #screen.book.tabs and tab == math.floor(tab)
        then
            screen.book:SelectTab(tab)
        end
    end)
end

local KeiTaskBookScreen = Class(Screen, function(self, owner)
    self.owner = owner
    -- The live selection is newer than an asynchronous disk read. Only load
    -- persisted history when this player has no in-memory selection yet.
    local has_saved_tab = owner ~= nil and owner._kei_taskbook_selected_tab ~= nil
    Screen._ctor(self, "KeiTaskBookScreen")

    local black = self:AddChild(ImageButton(Skin.atlas, "pixel.tex"))
    black.scale_on_focus = false
    black.move_on_click = false
    black.image:SetVRegPoint(ANCHOR_MIDDLE)
    black.image:SetHRegPoint(ANCHOR_MIDDLE)
    black.image:SetVAnchor(ANCHOR_MIDDLE)
    black.image:SetHAnchor(ANCHOR_MIDDLE)
    black.image:SetScaleMode(SCALEMODE_FILLSCREEN)
    black.image:SetTint(.05, .12, .20, .67)
    black:SetOnClick(function() TheFrontEnd:PopScreen() end)
    black:SetHelpTextMessage("")

    local root = self:AddChild(Widget("root"))
    root:SetScaleMode(SCALEMODE_PROPORTIONAL)
    root:SetHAnchor(ANCHOR_MIDDLE)
    root:SetVAnchor(ANCHOR_MIDDLE)
    root:SetPosition(0, -14)
    self.book = root:AddChild(KeiTaskBookWidget(owner, GetSavedTab(owner)))
    self.default_focus = self.book
    -- Keep the live research clock running on the technology page.
    self.book_autopaused = false
    self.book.on_tab_selected = function(index)
        local pause = index ~= 4
        if pause ~= self.book_autopaused then
            self.book_autopaused = pause
            SetAutopaused(pause)
        end
    end
    self.book.on_tab_selected(self.book.selected_tab)
    if not has_saved_tab then LoadSavedTab(self) end
end)

function KeiTaskBookScreen:OnDestroy()
    if self.book_autopaused then SetAutopaused(false) end
    local selected_tab = self.book ~= nil and self.book.selected_tab or GetSavedTab(self.owner)
    TheSim:SetPersistentString(TASK_BOOK_UI_SAVE_KEY, json.encode({ tab = selected_tab }), false)
    POPUPS.KEI_TASK_BOOK:Close(self.owner)
    KeiTaskBookScreen._base.OnDestroy(self)
end

function KeiTaskBookScreen:OnControl(control, down)
    if KeiTaskBookScreen._base.OnControl(self, control, down) then return true end
    if not down and (control == CONTROL_MENU_BACK or control == CONTROL_CANCEL) then
        TheFrontEnd:GetSound():PlaySound("dontstarve/HUD/click_move")
        if self.book.panel ~= nil and self.book.panel.music_list_open then
            self.book.panel:CloseMusicList()
            self.book.panel.music_track_button:SetFocus()
            return true
        end
        TheFrontEnd:PopScreen()
        return true
    end
    return false
end

return KeiTaskBookScreen
