local Screen = require("widgets/screen")
local Widget = require("widgets/widget")
local ImageButton = require("widgets/imagebutton")
local Skin = require("widgets/kei_sensor_panel_skin")
local Signal = require("kei/power/signal")

local ATLAS = "images/hud/kei_smart_battery_panel.xml"
local TRACK_X, TRACK_WIDTH = 442, 258

local function Percent(value)
    return (string.format("%.9f", value):gsub("0+$", ""):gsub("%.$", ""))
end

local function ReadLimits(raw)
    local ok, saved = pcall(json.decode, raw)
    saved = ok and type(saved) == "table" and saved or {}
    return (saved.low or Signal.BATTERY_LOW) * 100, (saved.high or Signal.BATTERY_HIGH) * 100
end

local function MakeLimit(self, root, font, y, caption, colour, value, low)
    local controls = Skin.Stepper(root, font, y, caption, colour, value, 0, 100, "%", Percent)
    local row = { controls = controls, field = controls[2], y = y + 37, low = low }
    row.track = root:AddChild(ImageButton(ATLAS, "track.tex", "track_hi.tex"))
    row.track.scale_on_focus = false
    row.track.move_on_click = false
    row.track.clickoffset = Vector3(0, 0, 0)
    row.track:ForceImageSize(272, 30)
    Skin.Place(row.track, TRACK_X, row.y)
    row.right_edge = row.track:AddChild(Widget("TrackEnd"))
    row.right_edge:SetPosition(TRACK_WIDTH / 2, 0)
    row.fill = Skin.Art(root, "line", TRACK_X, row.y - 1, 1, 3, colour, ATLAS)
    row.thumb = Skin.Art(root, "thumb", TRACK_X, row.y - 2, 16, 22, colour, ATLAS)
    row.marker = Skin.Art(root, low and "lowmark" or "highmark", low and 39 or 113, 140, 13, 12, colour, ATLAS)
    row.track:SetOnDown(function()
        if TheInput:IsMouseDown(MOUSEBUTTON_LEFT) then
            self.dragging = row
            self:DragAt(row, TheInput:GetScreenPosition().x)
        end
    end)
    return row
end

local BatteryScreen = Class(Screen, function(self, owner, target)
    Screen._ctor(self, "KeiSmartBatteryScreen")
    self.owner, self.target = owner, target
    self.saved_settings = target._kei_signal_settings:value()
    local low, high = ReadLimits(self.saved_settings)
    local root, font = Skin.Panel(self, "智能电池", ATLAS)

    Skin.Label(root, font, 22, "当前电量", 44, 103, Skin.INK, 184)
    self.reading = Skin.Label(root, font, 41, "", 176, 184, Skin.GREEN)
    self.energy = Skin.Label(root, font, 18, "", 174, 221, Skin.MUTED)
    self.cells = {}
    for i = 1, 10 do
        self.cells[i] = Skin.Art(root, "cell", 76, 274 - (i - 1) * 14, 40, 10, nil, ATLAS)
    end

    self.low = MakeLimit(self, root, font, 140, "低电量开启", Skin.GREEN, low, true)
    self.high_limit = MakeLimit(self, root, font, 255, "高电量关闭", Skin.RED, high, false)
    self.message = Skin.Label(root, font, 20, "", 34, 371, Skin.INK, 418)
    self.apply = Skin.Button(root, font, "apply", "应用设置", 524, 372, 130, 42, function() self:Apply() end)
    for i, control in ipairs(self.low.controls) do
        control:SetFocusChangeDir(MOVE_UP, self.close_button)
        control:SetFocusChangeDir(MOVE_DOWN, self.high_limit.controls[i])
        self.high_limit.controls[i]:SetFocusChangeDir(MOVE_UP, control)
        self.high_limit.controls[i]:SetFocusChangeDir(MOVE_DOWN, self.apply)
    end
    self.close_button:SetFocusChangeDir(MOVE_DOWN, self.low.controls[3])
    self.apply:SetFocusChangeDir(MOVE_UP, self.high_limit.field)
    self.default_focus = self.low.field
    local function changed()
        self.edited = true
        self:RefreshLimits()
    end
    self.low.field:SetFn(changed)
    self.high_limit.field:SetFn(changed)
    self:RefreshLimits()
    self:UpdateMeter()
end)

local function DrawLimit(row, value)
    if value == nil or not (value >= 0 and value <= 100) then
        row.thumb:Hide()
        row.marker:Hide()
        row.fill:Hide()
        return
    end
    local left = TRACK_X - TRACK_WIDTH / 2
    local x = left + TRACK_WIDTH * value / 100
    Skin.Place(row.thumb, x, row.y - 2)
    Skin.Place(row.marker, row.low and 39 or 113, 279 - 1.36 * value)
    row.thumb:Show()
    row.marker:Show()
    local edge = row.low and left or left + TRACK_WIDTH
    if edge == x then
        row.fill:Hide()
    else
        row.fill:SetSize(math.abs(x-edge), 3)
        Skin.Place(row.fill, (edge+x)/2, row.y - 1)
        row.fill:Show()
    end
end

function BatteryScreen:RefreshLimits()
    local low, high = tonumber(self.low.field:GetString()), tonumber(self.high_limit.field:GetString())
    DrawLimit(self.low, low)
    DrawLimit(self.high_limit, high)
    local in_range = low and high and low >= 0 and low <= 100 and high >= 0 and high <= 100
    local valid = in_range and low < high
    self.message:SetColour(unpack(valid and Skin.MUTED or Skin.RED))
    if valid then
        self.message:SetString("两个阈值之间保持上次信号")
        self.apply:Enable()
    else
        self.message:SetString(in_range and "开启阈值必须小于关闭阈值" or "请输入 0% 至 100% 的电量")
        self.apply:Disable()
    end
end

function BatteryScreen:DragAt(row, screen_x)
    local center = row.track:GetWorldPosition().x
    local half_width = row.right_edge:GetWorldPosition().x - center
    if half_width <= 0 then return end
    local value = math.floor(50 + 50 * (screen_x - center) / half_width + .5)
    local other = tonumber((row.low and self.high_limit or self.low).field:GetString())
    local minimum, maximum = 0, 100
    if row.low then
        maximum = math.clamp(math.ceil(other or 100) - 1, 0, 99)
    else
        minimum = math.clamp(math.floor(other or 0) + 1, 1, 100)
    end
    local text = tostring(math.clamp(value, minimum, maximum))
    if row.field:GetString() ~= text then row.field:SetString(text) end
end

function BatteryScreen:UpdateMeter()
    local energy = self.target._kei_battery_level:value()
    if self.last_energy ~= energy then
        self.last_energy = energy
        local capacity = self.target.kei_power_battery_capacity
        local fraction = math.clamp(energy / capacity, 0, 1)
        local tenths = math.floor(fraction * 1000 + .5)
        self.reading:SetString(Percent(tenths / 10) .. "%")
        self.energy:SetString(string.format("%.0f / %.0f J", energy, capacity))
        for i, cell in ipairs(self.cells) do
            local height = 10 * math.clamp(fraction * 10 - (i - 1), 0, 1)
            if height > 0 then
                cell:SetSize(40, height)
                Skin.Place(cell, 76, 279 - (i - 1) * 14 - height / 2)
                cell:Show()
            else
                cell:Hide()
            end
        end
    end
    Skin.UpdateOutput(self)
end

function BatteryScreen:OnUpdate(dt)
    if not self.target:IsValid() or not self.owner:IsValid() or self.owner:GetDistanceSqToInst(self.target) > 64
        or self.owner:HasTag("playerghost") or self.owner:HasTag("kei_dormant") then
        self:Close()
        return
    end
    if self.dragging then
        if TheInput:IsMouseDown(MOUSEBUTTON_LEFT) then
            self:DragAt(self.dragging, TheInput:GetScreenPosition().x)
        else
            self.dragging = nil
        end
    end
    local raw = self.target._kei_signal_settings:value()
    if self.saved_settings ~= raw then
        self.saved_settings = raw
        if not self.edited then
            local low, high = ReadLimits(raw)
            self.low.field:SetString(Percent(low))
            self.high_limit.field:SetString(Percent(high))
            self.edited = false
        end
    end
    self:UpdateMeter()
end

function BatteryScreen:Apply()
    if self.apply:IsEnabled() and self.target:IsValid() then
        SendModRPCToServer(MOD_RPC.TendouKei.ConfigureAutomation, self.target,
            self.low.field:GetString(), self.high_limit.field:GetString())
        self:Close()
    end
end

function BatteryScreen:Close()
    self.dragging = nil
    self.low.field:SetEditing(false)
    self.high_limit.field:SetEditing(false)
    TheFrontEnd:PopScreen(self)
end

function BatteryScreen:OnMouseButton(button, down, x, y)
    if button == MOUSEBUTTON_LEFT and not down and self.dragging then
        self:DragAt(self.dragging, x)
        self.dragging = nil
    end
    return BatteryScreen._base.OnMouseButton(self, button, down, x, y)
end

function BatteryScreen:OnControl(control, down)
    if BatteryScreen._base.OnControl(self, control, down) then return true end
    if not down and (control == CONTROL_CANCEL or control == CONTROL_MENU_BACK) then
        self:Close()
        return true
    end
    return false
end

return BatteryScreen
