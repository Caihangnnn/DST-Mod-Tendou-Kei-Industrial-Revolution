local Image = require "widgets/image"
local ImageButton = require "widgets/imagebutton"
local NineSlice = require "widgets/nineslice"
local Spinner = require "widgets/spinner"
local Text = require "widgets/text"
local Widget = require "widgets/widget"

local Skin = {
    atlas = "images/hud/kei_task_book.xml",
    ink = { .12, .23, .33, 1 },
    muted = { .29, .39, .47, 1 },
    accent = { .02, .40, .55, 1 },
    success = { .03, .44, .39, 1 },
    white = { 1, 1, 1, 1 },
    cyan = { .43, .91, .98, 1 },
    rarity = {
        white = { .58, .68, .75, 1 },
        blue = { .09, .57, .85, 1 },
        gold = { .85, .57, .12, 1 },
        purple = { .64, .40, .82, 1 },
    },
}

function Skin.Font(font)
    -- Small Textures omits CJK glyphs from the standard font fallback chain.
    local graphics = TheFrontEnd and TheFrontEnd:GetGraphicsOptions()
    return graphics and graphics:IsSmallTexturesMode() and FALLBACK_FONT_FULL or font
end

function Skin.Label(font, size, value, colour)
    return Text(Skin.Font(font), size, value, colour)
end

function Skin.Art(parent, name, width, height, x, y, atlas)
    local image = parent:AddChild(Image(atlas or Skin.atlas, name .. ".tex"))
    image:SetSize(width, height)
    image:SetPosition(x or 0, y or 0)
    image:SetClickable(false)
    return image
end

function Skin.Icon(parent, name, size, x, y, colour)
    local image = Skin.Art(parent, "icon_" .. name, size, size, x, y)
    image:SetTint(unpack(colour or Skin.ink))
    return image
end

local function SlicedFrame(parent, family, clickable)
    local prefix = family .. "_"
    local frame = parent:AddChild(NineSlice(Skin.atlas,
        prefix .. "tl.tex", prefix .. "tm.tex", prefix .. "tr.tex",
        prefix .. "ml.tex", prefix .. "mm.tex", prefix .. "mr.tex",
        prefix .. "bl.tex", prefix .. "bm.tex", prefix .. "br.tex"))
    frame:SetScale(.5, .5)
    for part in pairs(frame.children) do part:SetClickable(clickable == true) end
    return frame
end

function Skin.Panel(parent, width, height, x, y, clickable)
    local frame = SlicedFrame(parent, "panel", clickable)
    frame:SetSize(width - 52, height - 44)
    frame:SetPosition(x or 0, y or 0)
    return frame
end

function Skin.Divider(parent, width, x, y)
    local rule = parent:AddChild(Widget("book_divider"))
    local span = (width - 12) / 2
    Skin.Art(rule, "rule_stroke", span, 3, -(span + 12) / 2)
    Skin.Art(rule, "rule_diamond", 12, 7)
    Skin.Art(rule, "rule_stroke", span, 3, (span + 12) / 2)
    rule:SetPosition(x or 0, y or 0)
    return rule
end

local function Textures(family, atlas)
    local prefix = family .. "_"
    local selected = family:sub(1, 6) == "arrow_" and "focus" or "selected"
    return atlas or Skin.atlas, prefix .. "normal.tex", prefix .. "focus.tex", prefix .. "disabled.tex",
        prefix .. "down.tex", prefix .. selected .. ".tex"
end

local function SizeButton(button, width, height)
    button.scale_on_focus = false
    button.move_on_click = false
    button:ForceImageSize(width, height)
end

function Skin.Button(parent, family, width, height, label, size, atlas)
    local button = parent:AddChild(ImageButton(Textures(family, atlas)))
    SizeButton(button, width, height)
    local primary = family:sub(1, 7) == "action_" or family:sub(1, 6) == "media_"
    local font = Skin.Font(NEWFONT)
    button:SetFont(font)
    button:SetDisabledFont(font)
    button:SetTextSize(size or 18)
    button:SetTextColour(primary and Skin.white or Skin.ink)
    button:SetTextFocusColour(primary and Skin.white or Skin.accent)
    button:SetTextSelectedColour((primary or family == "tab" or family == "amount") and Skin.white or Skin.ink)
    button:SetTextDisabledColour(Skin.muted)
    if label then button:SetText(label) end
    return button
end

-- Reuse the live HUD and scrollbar buttons so their click, hold and drag handlers survive.
function Skin.ReskinButton(button, family, width, height)
    button:SetTextures(Textures(family))
    SizeButton(button, width, height)
end

local function ShowHint(hint, widget)
    if not hint.book_frame then
        hint.book_frame = SlicedFrame(hint, "hint")
        hint.book_frame:MoveToBack()
    end
    local tw, th = widget.hovertext:GetRegionSize()
    local sx, sy = widget.hovertext:GetLooseScale()
    -- NineSlice sizes its centre; the corners add seven units on each side.
    local w = math.max(4, math.ceil(tw * sx) + 10)
    local h = math.max(4, math.ceil(th * sy) - 2)
    hint.book_frame:SetSize(w, h)

    local sw, sh = TheSim:GetScreenSize()
    local scale = math.min(sw / RESOLUTION_X, sh / RESOLUTION_Y)
    local hw, hh = (w + 14) * scale / 2, (h + 14) * scale / 2
    local anchor = widget:GetWorldPosition()
    local y = anchor.y + hint.book_offset * scale
    if y + hh > sh - 4 then y = anchor.y - hint.book_offset * scale end
    hint:SetPosition(math.clamp(anchor.x, hw + 4, sw - hw - 4), math.clamp(y, hh + 4, sh - hh - 4))
end

function Skin.Hint(widget, message, offset_y)
    if not message or message == "" then widget:ClearHoverText() return end
    offset_y = offset_y or 30
    local root = widget.hovertext_root
    if root and root.book_message == message and root.book_offset == offset_y then return end
    if widget.hovertext_bg then
        widget.hovertext_bg:Kill()
        widget.hovertext_bg = nil
    end
    local font = Skin.Font(NEWFONT)
    widget:SetHoverText(message, {
        font = font, font_size = 19, colour = Skin.white, offset_y = offset_y, bg = false,
    })
    root = widget.hovertext_root
    if not root then return end
    if not root.book_message then
        widget.hovertext:SetFont(font)
        widget.hovertext:SetSize(19)
        root.OnShow = function(hint) ShowHint(hint, widget) end
    end
    root.book_message, root.book_offset = message, offset_y
    if root.shown then ShowHint(root, widget) end
end

function Skin.SetSelected(button, selected)
    if selected then
        if not button:IsSelected() then button:Select() end
    elseif button:IsSelected() then
        button:Unselect()
    end
end

local function SpinnerTextures(prefix)
    return {
        arrow_left_normal = prefix .. "_left_normal.tex", arrow_left_over = prefix .. "_left_focus.tex",
        arrow_left_disabled = prefix .. "_left_disabled.tex", arrow_left_down = prefix .. "_left_down.tex",
        arrow_right_normal = prefix .. "_right_normal.tex", arrow_right_over = prefix .. "_right_focus.tex",
        arrow_right_disabled = prefix .. "_right_disabled.tex", arrow_right_down = prefix .. "_right_down.tex",
        bg_middle_focus = "pixel.tex",
    }
end

local filter_arrows = SpinnerTextures("arrow_inline")
local priority_arrows = SpinnerTextures("arrow_status")

function Skin.Spinner(parent, options, field, width, height, atlas)
    atlas = atlas or Skin.atlas
    local spinner = parent:AddChild(Spinner(options, width, height, { font = Skin.Font(NEWFONT), size = 18 },
        nil, atlas, field == "field_priority" and priority_arrows or filter_arrows, true))
    spinner:SetTextColour(Skin.ink)
    for _, arrow in ipairs({ spinner.leftimage, spinner.rightimage }) do
        arrow.move_on_click = false
        arrow.scale_on_focus = false
    end
    spinner.UpdateBG = function(self)
        local texture = field .. ((self.focus or self.changing) and "_focus.tex" or "_normal.tex")
        if self.background.texture ~= texture then self.background:SetTexture(atlas, texture) end
        self.background:ScaleToSize(self.width, self.height)
        self.background:SetTint(1, 1, 1, 1)
    end
    spinner:UpdateBG()
    return spinner
end

function Skin.Scrollbar(scroller, track_height, compact)
    local height = track_height or scroller.scrollbar_height - 15
    local arrow_size = compact and 15 or 23
    for _, part in ipairs({ { scroller.up_button, "arrow_up" }, { scroller.down_button, "arrow_down" } }) do
        part[1]:SetScale(1)
        Skin.ReskinButton(part[1], part[2], arrow_size, arrow_size)
    end
    scroller.scroll_bar_line:SetTexture(Skin.atlas, "track.tex")
    scroller.scroll_bar_line:ScaleToSize(5, height)
    scroller.scroll_bar:ForceImageSize(32, height)

    local marker = scroller.position_marker
    marker:SetScale(1)
    marker.OnLoseFocus = function(button)
        if not scroller.dragging then ImageButton.OnLoseFocus(button) end
    end
    Skin.ReskinButton(marker, "thumb", compact and 10 or 15, compact and 15 or 26)
end

return Skin
