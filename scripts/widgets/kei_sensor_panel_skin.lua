local Widget = require("widgets/widget")
local Image = require("widgets/image")
local ImageButton = require("widgets/imagebutton")
local Text = require("widgets/text")
local TextEdit = require("widgets/textedit")

local ATLAS = "images/hud/kei_time_sensor_panel.xml"
local INK = { .96, .94, .89, 1 }
local MUTED = { .75, .80, .81, 1 }
local GREEN = { .45, .83, .64, 1 }
local RED = { .90, .53, .48, 1 }
local GOLD = { 1, .84, .60, 1 }

-- Positions are measured from the top-left of the instrument plate.
local function Place(widget, x, y)
    widget:SetPosition(x - 310, 206 - y)
    return widget
end

local function Art(root, name, x, y, w, h, tint, atlas)
    local image = root:AddChild(Image(atlas or ATLAS, name .. ".tex"))
    image:SetSize(w, h)
    image:SetClickable(false)
    if tint then image:SetTint(unpack(tint)) end
    return Place(image, x, y)
end

local function Label(root, font, size, value, x, y, colour, width)
    local label = root:AddChild(Text(font, size, value, colour))
    label:SetClickable(false)
    if width then
        label:SetRegionSize(width, size + 8)
        label:SetHAlign(ANCHOR_LEFT)
        x = x + width / 2
    end
    return Place(label, x, y)
end

local function Button(root, font, name, caption, x, y, w, h, callback)
    local normal = name .. ".tex"
    local button = root:AddChild(ImageButton(ATLAS, normal, name .. "_hi.tex",
        name == "apply" and "apply_off.tex" or normal))
    button.scale_on_focus = false
    button.move_on_click = false
    button:ForceImageSize(w, h)
    if caption then
        local colour = name == "apply" and { .17, .15, .16, 1 } or INK
        button:SetFont(font)
        button:SetDisabledFont(font)
        button:SetTextSize(name == "apply" and 22 or 28)
        button:SetTextColour(colour)
        button:SetTextFocusColour(colour)
        button:SetTextDisabledColour(MUTED)
        button:SetText(caption)
    end
    button:SetOnClick(callback)
    return Place(button, x, y)
end

local function Number(value)
    -- Network numbers arrive as floats. Hide transport noise in editable numbers.
    return (string.format("%.5f", value):gsub("0+$", ""):gsub("%.$", ""))
end

local function Panel(self, title, atlas)
    local anchor = self:AddChild(Widget("SensorAnchor"))
    anchor:SetScaleMode(SCALEMODE_PROPORTIONAL)
    anchor:SetHAnchor(ANCHOR_MIDDLE)
    anchor:SetVAnchor(ANCHOR_MIDDLE)
    local root = anchor:AddChild(Widget("SensorPanel"))
    root:SetScale(.85)
    local small = TheFrontEnd:GetGraphicsOptions():IsSmallTexturesMode()
    local font = small and FALLBACK_FONT_FULL or DEFAULTFONT
    local heading = small and FALLBACK_FONT_FULL or HEADERFONT

    Art(root, "panel", 310, 206, 620, 412, nil, atlas)
    Label(root, heading, 30, title, 75, 35, INK, 210)
    self.led = Art(root, "led", 451, 35, 14, 14)
    self.output = Label(root, font, 20, "", 465, 35, INK, 88)
    self.close_button = Button(root, font, "close", nil, 585, 35, 32, 32, function() self:Close() end)
    return root, font
end

local function Stepper(root, font, y, caption, tint, initial, minimum, maximum, unit, format)
    format = format or Number
    Art(root, "led", 314, y - 41, 11, 11, tint)
    Label(root, font, 23, caption, 327, y - 41, INK, 215)
    local field = root:AddChild(TextEdit(font, 27, format(initial)))
    Place(field, 431, y)
    field:SetRegionSize(116, 38)
    field:SetHAlign(ANCHOR_MIDDLE)
    field:SetIdleTextColour(unpack(INK))
    field:SetEditTextColour(unpack(GOLD))
    field:SetEditCursorColour(unpack(GOLD))
    field:SetCharacterFilter(minimum < 0 and "-0123456789." or "0123456789.")
    field:SetTextLengthLimit(10)
    Label(root, font, 18, unit, 507, y, MUTED)
    local function Step(delta)
        local n = tonumber(field:GetString()) or initial
        field:SetEditing(false)
        field:SetString(format(math.clamp(n + delta, minimum, maximum)))
    end
    local minus = Button(root, font, "key", "−", 333, y, 40, 36, function() Step(-1) end)
    local plus = Button(root, font, "key", "+", 552, y, 40, 36, function() Step(1) end)
    minus:SetFocusChangeDir(MOVE_RIGHT, field)
    field:SetFocusChangeDir(MOVE_LEFT, minus)
    field:SetFocusChangeDir(MOVE_RIGHT, plus)
    plus:SetFocusChangeDir(MOVE_LEFT, field)
    return { minus, field, plus }
end

local function UpdateOutput(self)
    local high = self.target._kei_signal_high:value()
    if self.high ~= high then
        self.high = high
        self.led:SetTint(unpack(high and GREEN or RED))
        self.output:SetString(high and "绿信号" or "红信号")
    end
end

return {
    Art = Art, Place = Place, Label = Label, Button = Button, Stepper = Stepper,
    Panel = Panel, Number = Number, UpdateOutput = UpdateOutput,
    INK = INK, MUTED = MUTED, GREEN = GREEN, RED = RED, GOLD = GOLD,
}
