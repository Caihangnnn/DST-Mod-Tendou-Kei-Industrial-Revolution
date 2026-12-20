local Screen = require("widgets/screen")
local Skin = require("widgets/kei_sensor_panel_skin")
local Signal = require("kei/power/signal")

local Art, Place, Label, Button = Skin.Art, Skin.Place, Skin.Label, Skin.Button
local INK, MUTED, GREEN, RED, GOLD = Skin.INK, Skin.MUTED, Skin.GREEN, Skin.RED, Skin.GOLD
local Percentage = Skin.Number
local CX, CY = 151, 190

local function DialPosition(fraction, radius)
    local angle = fraction * 2 * math.pi
    return CX + radius * math.sin(angle), CY - radius * math.cos(angle)
end

local TimeScreen = Class(Screen, function(self, owner, target)
    Screen._ctor(self, "KeiTimeSensorScreen")
    self.owner, self.target = owner, target
    local ok, settings = pcall(json.decode, target._kei_signal_settings:value())
    settings = ok and type(settings) == "table" and settings or {}
    local root, font = Skin.Panel(self, "时间传感器")

    self.ticks = {}
    for i = 1, 100 do
        local fraction = (i - .5) / 100
        local x, y = DialPosition(fraction, 88)
        local tick = Art(root, "segment", x, y, 4.5, 15)
        tick:SetRotation(fraction * 360)
        self.ticks[i] = tick
    end
    for i = 0, 3 do
        local x, y = DialPosition(i / 4, 62)
        Label(root, font, 14, tostring(i * 25), x, y, MUTED)
    end
    self.hand = Art(root, "hand", CX, CY - 95, 15, 15)
    self.clock = Label(root, font, 38, "", CX, CY - 7, GOLD)
    Label(root, font, 17, "当前时刻", CX, CY + 21, MUTED)
    Art(root, "led", 50, 322, 12, 12, GREEN)
    Art(root, "led", 162, 322, 12, 12, RED)
    self.green = Label(root, font, 17, "", 61, 322, INK, 98)
    self.red = Label(root, font, 17, "", 173, 322, INK, 98)

    local first = Skin.Stepper(root, font, 145, "开启时刻", GREEN, (settings.start or .5) * 100, 0, 99, "%")
    local last = Skin.Stepper(root, font, 240, "关闭时刻", RED, (settings.finish or 1) * 100, 0, 100, "%")
    self.first, self.last = first[2], last[2]
    self.summary = Label(root, font, 20, "", 34, 371, INK, 420)
    self.apply = Button(root, font, "apply", "应用设置", 524, 372, 130, 42, function() self:Apply() end)
    for i = 1, 3 do
        first[i]:SetFocusChangeDir(MOVE_UP, self.close_button)
        first[i]:SetFocusChangeDir(MOVE_DOWN, last[i])
        last[i]:SetFocusChangeDir(MOVE_UP, first[i])
        last[i]:SetFocusChangeDir(MOVE_DOWN, self.apply)
    end
    self.close_button:SetFocusChangeDir(MOVE_DOWN, first[3])
    self.apply:SetFocusChangeDir(MOVE_UP, self.last)
    self.default_focus = self.first
    self.first:SetFn(function() self:RefreshRange() end)
    self.last:SetFn(function() self:RefreshRange() end)
    self:RefreshRange()
    self:UpdateClock()
end)

function TimeScreen:RefreshRange()
    local first, last = tonumber(self.first:GetString()), tonumber(self.last:GetString())
    if first == nil or last == nil or first < 0 or first >= 100 or last < 0 or last > 100 or first == last then
        self.summary:SetColour(unpack(RED))
        self.summary:SetString(first ~= nil and first == last and "开启与关闭时刻须不同"
            or (first == nil or first < 0 or first >= 100) and "请输入 0% 到 100% 之间的开启时刻（小于 100%）"
            or "请输入 0% 到 100% 之间的关闭时刻")
        self.apply:Disable()
        return
    end
    local a, b = first / 100, last / 100
    for i, tick in ipairs(self.ticks) do
        tick:SetTint(unpack(Signal.IsTimeActive((i - .5) / 100, a, b) and GREEN or RED))
    end
    local duration = last - first + (first > last and 100 or 0)
    self.green:SetString("绿灯 " .. Percentage(duration) .. "%")
    self.red:SetString("红灯 " .. Percentage(100 - duration) .. "%")
    self.summary:SetColour(unpack(INK))
    self.summary:SetString(string.format("绿灯时段    %s%%  →  %s%s%%",
        Percentage(first), first > last and "次日 " or "", Percentage(last)))
    self.apply:Enable()
end

function TimeScreen:UpdateClock()
    local now = (TheWorld.state.time or 0) % 1
    local x, y = DialPosition(now, 88)
    Place(self.hand, x, y)
    local percent = math.floor(now * 100)
    if self.percent ~= percent then
        self.percent = percent
        self.clock:SetString(tostring(percent) .. "%")
    end
    Skin.UpdateOutput(self)
end

function TimeScreen:OnUpdate(dt)
    if not self.target:IsValid() or not self.owner:IsValid() or self.owner:GetDistanceSqToInst(self.target) > 64 then
        self:Close()
    else
        self:UpdateClock()
    end
end

function TimeScreen:Apply()
    if self.apply:IsEnabled() and self.target:IsValid() then
        SendModRPCToServer(MOD_RPC.TendouKei.ConfigureAutomation, self.target,
            tonumber(self.first:GetString()) / 100, tonumber(self.last:GetString()) / 100)
        self:Close()
    end
end

function TimeScreen:Close()
    self.first:SetEditing(false)
    self.last:SetEditing(false)
    TheFrontEnd:PopScreen(self)
end

function TimeScreen:OnControl(control, down)
    if TimeScreen._base.OnControl(self, control, down) then return true end
    if not down and (control == CONTROL_CANCEL or control == CONTROL_MENU_BACK) then
        self:Close()
        return true
    end
    return false
end

return TimeScreen
