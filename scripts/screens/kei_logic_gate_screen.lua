local Screen = require("widgets/screen")
local Skin = require("widgets/kei_sensor_panel_skin")
local Signal = require("kei/power/signal")

local GREEN, RED, GOLD = Skin.GREEN, Skin.RED, Skin.GOLD
local DIM = { .26, .32, .36, 1 }
local SEGMENTS = 60
local MIN, MAX = Signal.GATE_MIN, Signal.GATE_MAX
local RANGE = string.format("可设 %g 至 %g 秒，精确到 0.1 秒", MIN, MAX)

local function ReadDelay(raw)
    local ok, settings = pcall(json.decode, raw)
    return ok and type(settings) == "table" and settings.delay or Signal.GATE_DEFAULT
end

local GateScreen = Class(Screen, function(self, owner, target)
    Screen._ctor(self, "KeiLogicGateScreen")
    self.owner, self.target = owner, target
    self.filter = target.kei_signal_type == "filter"
    self.saved_settings = target._kei_signal_settings:value()
    self.delay = ReadDelay(self.saved_settings)
    local root, font = Skin.Panel(self, self.filter and "过滤门" or "缓冲门")

    self.ticks = {}
    for i = 1, SEGMENTS do
        local angle = (i - .5) * 2 * math.pi / SEGMENTS
        local tick = Skin.Art(root, "segment", 151 + 88 * math.sin(angle), 190 - 88 * math.cos(angle), 6, 15)
        tick:SetRotation(angle * 180 / math.pi)
        self.ticks[i] = tick
    end
    self.reading = Skin.Label(root, font, 34, "", 151, 178, GOLD)
    self.state = Skin.Label(root, font, 18, "", 151, 215, Skin.MUTED)
    self.setting = Skin.Label(root, font, 18, "", 151, 321, Skin.MUTED)

    local controls = Skin.Stepper(root, font, 145, self.filter and "过滤时间" or "缓冲时间",
        GOLD, self.delay, MIN, MAX, "秒")
    self.field = controls[2]
    Skin.Label(root, font, 22, "当前信号", 311, 198, Skin.INK, 220)
    self.input_led = Skin.Art(root, "led", 331, 240, 13, 13)
    self.input_text = Skin.Label(root, font, 21, "", 346, 240, Skin.INK, 98)
    self.output_led = Skin.Art(root, "led", 469, 240, 13, 13)
    self.output_text = Skin.Label(root, font, 21, "", 484, 240, Skin.INK, 94)
    Skin.Label(root, font, 18, self.filter and "持续为绿才放行" or "收到绿信号立即放行",
        310, 290, Skin.MUTED, 275)
    Skin.Label(root, font, 18, self.filter and "转红后立即关闭并清零" or "转红后延时关闭，再变绿则取消",
        310, 315, Skin.MUTED, 275)

    self.summary = Skin.Label(root, font, 19, "", 34, 371, Skin.MUTED, 412)
    self.apply = Skin.Button(root, font, "apply", "应用设置", 524, 372, 130, 42, function() self:Apply() end)
    for _, control in ipairs(controls) do
        control:SetFocusChangeDir(MOVE_UP, self.close_button)
        control:SetFocusChangeDir(MOVE_DOWN, self.apply)
    end
    self.close_button:SetFocusChangeDir(MOVE_DOWN, controls[3])
    self.apply:SetFocusChangeDir(MOVE_UP, self.field)
    self.default_focus = self.field
    self.field:SetFn(function()
        self.edited = true
        self:Validate()
    end)
    self:Validate()
    self:UpdateMeter()
end)

function GateScreen:Validate()
    local valid = Signal.ValidDelay(tonumber(self.field:GetString()))
    self.summary:SetString(valid and RANGE or "时间无效，请输入 0.1 至 200 秒，最多一位小数")
    self.summary:SetColour(unpack(valid and Skin.MUTED or RED))
    if valid then self.apply:Enable() else self.apply:Disable() end
end

function GateScreen:UpdateMeter()
    local raw = self.target._kei_signal_settings:value()
    local remaining = self.target._kei_gate_remaining:value()
    local output = self.target._kei_signal_high:value()
    if self.saved_settings ~= raw then
        self.saved_settings = raw
        self.delay = ReadDelay(raw)
        if not self.edited then
            self.field:SetString(Skin.Number(self.delay))
            self.edited = false
        end
    elseif self.remaining == remaining and self.high == output then
        return
    end
    self.remaining = remaining
    Skin.UpdateOutput(self)
    -- During a pending change only, the two ports have opposite colours.
    local waiting = remaining > 0
    local input = output ~= waiting
    self.input_led:SetTint(unpack(input and GREEN or RED))
    self.output_led:SetTint(unpack(output and GREEN or RED))
    self.input_text:SetString(input and "输入  绿" or "输入  红")
    self.output_text:SetString(output and "输出  绿" or "输出  红")
    self.setting:SetString("当前设定   " .. Skin.Number(self.delay) .. " 秒")
    local colour = waiting and GOLD or output and GREEN or RED
    local lit = waiting and math.ceil(SEGMENTS * remaining / (10 * self.delay)) or SEGMENTS
    for i, tick in ipairs(self.ticks) do tick:SetTint(unpack(i <= lit and colour or DIM)) end
    self.reading:SetColour(unpack(colour))
    self.reading:SetString(waiting and string.format("%.1f 秒", remaining / 10) or output and "已放行" or "已关闭")
    self.state:SetString(waiting and (self.filter and "距离放行" or "距离关闭") or "当前状态")
end

function GateScreen:OnUpdate(dt)
    if not self.target:IsValid() or not self.owner:IsValid() or self.owner:GetDistanceSqToInst(self.target) > 64
        or self.owner:HasTag("playerghost") or self.owner:HasTag("kei_dormant") then
        self:Close()
    else
        self:UpdateMeter()
    end
end

function GateScreen:Apply()
    if self.apply:IsEnabled() and self.target:IsValid() then
        SendModRPCToServer(MOD_RPC.TendouKei.ConfigureAutomation, self.target, self.field:GetString())
        self:Close()
    end
end

function GateScreen:Close()
    self.field:SetEditing(false)
    TheFrontEnd:PopScreen(self)
end

function GateScreen:OnControl(control, down)
    if GateScreen._base.OnControl(self, control, down) then return true end
    if not down and (control == CONTROL_CANCEL or control == CONTROL_MENU_BACK) then
        self:Close()
        return true
    end
    return false
end

return GateScreen
