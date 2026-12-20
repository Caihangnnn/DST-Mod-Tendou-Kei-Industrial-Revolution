local Screen = require "widgets/screen"
local Widget = require "widgets/widget"
local KeiTaskBookWidget = require "widgets/kei_task_book_widget"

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

local KeiTaskBookScreen = Class(Screen, function(self, owner, embedded)
    self.owner = owner
    -- The live selection is newer than an asynchronous disk read. Only load
    -- persisted history when this player has no in-memory selection yet.
    local has_saved_tab = owner ~= nil and owner._kei_taskbook_selected_tab ~= nil
    Screen._ctor(self, "KeiTaskBookScreen")

    self.embedded = embedded
    self.is_screen = not embedded

    local root = self:AddChild(Widget("root"))
    root:SetScaleMode(SCALEMODE_PROPORTIONAL)
    root:SetHAnchor(ANCHOR_MIDDLE)
    root:SetVAnchor(ANCHOR_MIDDLE)
    root:SetPosition(0, -14)
    self.book = root:AddChild(KeiTaskBookWidget(owner, GetSavedTab(owner), function() self:Close() end))
    self.default_focus = self.book
    if not has_saved_tab then LoadSavedTab(self) end
end)

function KeiTaskBookScreen:Close()
    if self.embedded then
        self:Kill()
    else
        TheFrontEnd:PopScreen(self)
    end
end

function KeiTaskBookScreen:Kill()
    local owner = self.owner
    if owner ~= nil and owner.HUD ~= nil and owner.HUD.kei_taskbookscreen == self then
        owner.HUD.kei_taskbookscreen = nil
    end
    TheSim:SetPersistentString(TASK_BOOK_UI_SAVE_KEY, json.encode({ tab = self.book.selected_tab }), false)
    if owner ~= nil and owner:IsValid() then POPUPS.KEI_TASK_BOOK:Close(owner) end
    KeiTaskBookScreen._base.Kill(self)
end

-- Called by the HUD even when the pointer is outside the book.
function KeiTaskBookScreen:HandleDismissControl(control, down)
    if TheFrontEnd.isprimary then
        if down then
            self.pressed_outside = not self.book.focus
        end
        if self.pressed_outside then
            if not down then
                self.pressed_outside = false
                if not self.book.focus then self:Close() end
            end
            return true
        end
    elseif (self.embedded and control == CONTROL_PAUSE)
        or (not self.embedded and (control == CONTROL_MENU_BACK or control == CONTROL_CANCEL)) then
        if not down then
            TheFrontEnd:GetSound():PlaySound("dontstarve/HUD/click_move")
            local panel = self.book.panel
            if panel ~= nil and panel.music_list_open then
                panel:CloseMusicList()
                panel.music_track_button:SetFocus()
            else
                self:Close()
            end
        end
        return true
    end
    return false
end

function KeiTaskBookScreen:OnControl(control, down)
    if not self.embedded then
        if self:HandleDismissControl(control, down) then return true end
    elseif not TheFrontEnd.isprimary and control ~= CONTROL_SCROLLFWD and control ~= CONTROL_SCROLLBACK then
        return false
    end
    return KeiTaskBookScreen._base.OnControl(self, control, down) or (TheFrontEnd.isprimary and self.book.focus)
end

function KeiTaskBookScreen:OnFocusMove(dir, down)
    -- The front end also uses held movement keys to navigate focused widgets.
    if self.embedded then return false end
    return KeiTaskBookScreen._base.OnFocusMove(self, dir, down)
end

return KeiTaskBookScreen
