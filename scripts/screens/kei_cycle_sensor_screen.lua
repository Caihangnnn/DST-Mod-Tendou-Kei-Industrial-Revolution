local Screen = require("widgets/screen")
local ImageButton = require("widgets/imagebutton")
local Skin = require("widgets/kei_sensor_panel_skin")
local Signal = require("kei/power/signal")

local ATLAS = "images/hud/kei_cycle_sensor_panel.xml"
local PHASES = { "day", "dusk", "night" }
local NAMES = { day = "白天", dusk = "黄昏", night = "夜晚" }

local function ReadSettings(raw)
    local ok, saved = pcall(json.decode, raw)
    return ok and type(saved) == "table" and saved or {}
end

local function MakeOption(self, root, font, phase, high, x, y)
    local button = root:AddChild(ImageButton(ATLAS, "plain.tex", "plain_hi.tex"))
    button.scale_on_focus = false
    button.move_on_click = false
    button:ForceImageSize(128, 44)
    button:SetFont(font)
    button:SetTextSize(23)
    button:SetTextColour(Skin.INK)
    button:SetTextFocusColour(Skin.INK)
    button:SetText(high and "绿色" or "红色")
    button:SetOnClick(function()
        self.edited = true
        self:SetPhase(phase, high)
    end)
    return Skin.Place(button, x, y)
end

local CycleScreen = Class(Screen, function(self, owner, target)
    Screen._ctor(self, "KeiCycleSensorScreen")
    self.owner, self.target = owner, target
    self.saved_settings = target._kei_signal_settings:value()
    local settings = ReadSettings(self.saved_settings)
    local root, font = Skin.Panel(self, "周期传感器", ATLAS)
    self.phase_label = Skin.Label(root, font, 21, "", 34, 372, Skin.MUTED, 300)
    self.apply = Skin.Button(root, font, "apply", "应用设置", 524, 372, 130, 42, function() self:Apply() end)

    self.rows, self.values = {}, {}
    for i, phase in ipairs(PHASES) do
        local y = 119 + 83 * (i - 1)
        Skin.Label(root, font, 27, NAMES[phase], 104, y, Skin.INK, 140)
        local green = MakeOption(self, root, font, phase, true, 355, y)
        local red = MakeOption(self, root, font, phase, false, 506, y)
        self.rows[phase] = { green, red }
        self:SetPhase(phase, Signal.CycleOutput(settings, phase))
        green:SetFocusChangeDir(MOVE_RIGHT, red)
        red:SetFocusChangeDir(MOVE_LEFT, green)
        for j, button in ipairs(self.rows[phase]) do
            local above = i == 1 and self.close_button or self.rows[PHASES[i - 1]][j]
            button:SetFocusChangeDir(MOVE_UP, above)
            above:SetFocusChangeDir(MOVE_DOWN, button)
            if i == #PHASES then button:SetFocusChangeDir(MOVE_DOWN, self.apply) end
        end
    end
    self.apply:SetFocusChangeDir(MOVE_UP, self.rows.night[2])
    local current = Signal.CurrentCyclePhase() or "day"
    self.default_focus = self.rows[current][self.values[current] and 1 or 2]
    self:UpdateStatus()
end)

function CycleScreen:SetPhase(phase, high)
    self.values[phase] = high
    for i, button in ipairs(self.rows[phase]) do
        local name = "plain"
        if (i == 1) == high then name = high and "green" or "red" end
        button:SetTextures(ATLAS, name .. ".tex", name .. "_hi.tex")
    end
end

function CycleScreen:UpdateStatus()
    local phase = Signal.CurrentCyclePhase()
    if phase ~= self.phase then
        self.phase = phase
        self.phase_label:SetString("当前时段  ·  " .. (NAMES[phase] or ""))
    end
    Skin.UpdateOutput(self)
end

function CycleScreen:OnUpdate(dt)
    if not self.target:IsValid() or not self.owner:IsValid() or self.owner:GetDistanceSqToInst(self.target) > 64
        or self.owner:HasTag("playerghost") or self.owner:HasTag("kei_dormant") then
        self:Close()
        return
    end
    local raw = self.target._kei_signal_settings:value()
    if self.saved_settings ~= raw then
        self.saved_settings = raw
        if not self.edited then
            local settings = ReadSettings(raw)
            for _, phase in ipairs(PHASES) do self:SetPhase(phase, Signal.CycleOutput(settings, phase)) end
        end
    end
    self:UpdateStatus()
end

function CycleScreen:Apply()
    if self.target:IsValid() then
        SendModRPCToServer(MOD_RPC.TendouKei.ConfigureAutomation, self.target,
            self.values.day and 1 or 0, self.values.dusk and 1 or 0, self.values.night and 1 or 0)
    end
    self:Close()
end

function CycleScreen:Close()
    TheFrontEnd:PopScreen(self)
end

function CycleScreen:OnControl(control, down)
    if CycleScreen._base.OnControl(self, control, down) then return true end
    if not down and (control == CONTROL_CANCEL or control == CONTROL_MENU_BACK) then
        self:Close()
        return true
    end
    return false
end

return CycleScreen
