local Screen = require("widgets/screen")
local Skin = require("widgets/kei_sensor_panel_skin")
local Signal = require("kei/power/signal")

local ATLAS = "images/hud/kei_temperature_sensor_panel.xml"
local MIN, MAX = Signal.TEMPERATURE_MIN, Signal.TEMPERATURE_MAX
local BLUE = { .65, .87, .91, 1 }

-- The scale runs from the bottom graduation to the top one.
local function ScaleY(value)
    return 267 - 156 * (math.clamp(value, MIN, MAX) - MIN) / (MAX - MIN)
end

local TemperatureScreen = Class(Screen, function(self, owner, target)
    Screen._ctor(self, "KeiTemperatureSensorScreen")
    self.owner, self.target = owner, target
    local ok, settings = pcall(json.decode, target._kei_signal_settings:value())
    local initial = ok and type(settings) == "table" and settings.threshold or Signal.TEMPERATURE_DEFAULT
    local root, font = Skin.Panel(self, "温度传感器", ATLAS)

    self.column = Skin.Art(root, "column", 92, 267, 10, 1, nil, ATLAS)
    for value = MIN, MAX, 25 do
        Skin.Label(root, font, 18, tostring(value), 143, ScaleY(value), Skin.MUTED, 64)
    end
    self.marker = Skin.Art(root, "setpoint", 70, ScaleY(initial), 21, 14, nil, ATLAS)
    Skin.Art(root, "setpoint", 126, 300, 15, 10, nil, ATLAS)
    Skin.Label(root, font, 17, "设定值", 140, 300, Skin.MUTED, 85)

    Skin.Label(root, font, 21, "当前温度", 307, 98, Skin.MUTED, 205)
    self.reading = Skin.Label(root, font, 36, "", 306, 133, BLUE, 265)
    local controls = Skin.Stepper(root, font, 239, "设定温度", Skin.GOLD, initial, MIN, MAX, "°C", tostring)
    self.field = controls[2]
    Skin.Label(root, font, 18, "可设范围   −50 至 100 °C", 310, 289, Skin.MUTED, 268)
    self.summary = Skin.Label(root, font, 20, "", 34, 371, Skin.INK, 420)
    self.apply = Skin.Button(root, font, "apply", "应用设置", 524, 372, 130, 42, function() self:Apply() end)

    for _, control in ipairs(controls) do
        control:SetFocusChangeDir(MOVE_UP, self.close_button)
        control:SetFocusChangeDir(MOVE_DOWN, self.apply)
    end
    self.close_button:SetFocusChangeDir(MOVE_DOWN, controls[3])
    self.apply:SetFocusChangeDir(MOVE_UP, self.field)
    self.default_focus = self.field
    self.field:SetFn(function() self:RefreshThreshold() end)
    self:RefreshThreshold()
    self:UpdateReading()
end)

function TemperatureScreen:RefreshThreshold()
    local value = tonumber(self.field:GetString())
    if value == nil or value < MIN or value > MAX or value ~= value then
        self.marker:Hide()
        self.summary:SetColour(unpack(Skin.RED))
        self.summary:SetString("请输入 −50 至 100 °C 之间的温度")
        self.apply:Disable()
        return
    end
    self.marker:Show()
    Skin.Place(self.marker, 70, ScaleY(value))
    self.summary:SetColour(unpack(Skin.INK))
    self.summary:SetString("高于 " .. tostring(value) .. " °C 发绿，否则发红")
    self.apply:Enable()
end

function TemperatureScreen:UpdateReading()
    local sample = self.target._kei_temperature_centi:value()
    if self.sample ~= sample then
        self.sample = sample
        local value = sample / 100
        self.reading:SetString(string.format("%.2f °C", value))
        local top, bottom = ScaleY(value), 276
        self.column:SetSize(10, bottom - top)
        Skin.Place(self.column, 92, (bottom + top) / 2)
    end
    Skin.UpdateOutput(self)
end

function TemperatureScreen:OnUpdate(dt)
    if not self.target:IsValid() or not self.owner:IsValid() or self.owner:GetDistanceSqToInst(self.target) > 64 then
        self:Close()
    else
        self:UpdateReading()
    end
end

function TemperatureScreen:Apply()
    if self.apply:IsEnabled() and self.target:IsValid() then
        SendModRPCToServer(MOD_RPC.TendouKei.ConfigureAutomation, self.target, self.field:GetString())
        self:Close()
    end
end

function TemperatureScreen:Close()
    self.field:SetEditing(false)
    TheFrontEnd:PopScreen(self)
end

function TemperatureScreen:OnControl(control, down)
    if TemperatureScreen._base.OnControl(self, control, down) then return true end
    if not down and (control == CONTROL_CANCEL or control == CONTROL_MENU_BACK) then
        self:Close()
        return true
    end
    return false
end

return TemperatureScreen
