local Screen = require("widgets/screen")
local Widget = require("widgets/widget")
local Image = require("widgets/image")
local Text = require("widgets/text")
local TextEdit = require("widgets/textedit")
local TextButton = require("widgets/textbutton")

local AutomationScreen = Class(Screen, function(self, owner, target)
    Screen._ctor(self, "KeiAutomationScreen")
    self.owner, self.target = owner, target
    local root = self:AddChild(Widget("root"))
    root:SetScaleMode(SCALEMODE_PROPORTIONAL)
    root:SetHAnchor(ANCHOR_MIDDLE)
    root:SetVAnchor(ANCHOR_MIDDLE)
    local background = root:AddChild(Image("images/global.xml", "square.tex"))
    background:ScaleToSize(580, 340)
    background:SetTint(0.08, 0.1, 0.12, 0.96)
    local title = root:AddChild(Text(HEADERFONT, 28, STRINGS.NAMES[target.prefab:upper()] or "信号设置"))
    title:SetPosition(0, 125)
    local kind = target.kei_signal_type
    local ok, settings = pcall(json.decode, target._kei_signal_settings:value())
    settings = ok and type(settings) == "table" and settings or {}
    local labels, values
    if kind == "temperature" then
        labels, values = { "环境温度阈值（-50 至 100°C）" }, { settings.threshold or 30 }
    elseif kind == "light" then
        labels, values = { "光照阈值（2 至 98%）" }, { (settings.threshold or 0.2) * 100 }
    elseif kind == "battery" then
        labels, values = { "低电量开启（%）", "高电量关闭（%）" }, { (settings.low or 0.1) * 100, (settings.high or 1) * 100 }
    else
        labels, values = { "每天开启时刻（0 至 99%）", "每天关闭时刻（0 至 100%）" }, { (settings.start or 0.5) * 100, (settings.finish or 1) * 100 }
    end
    self.fields = {}
    for index, label in ipairs(labels) do
        local y = 58 - (index - 1) * 65
        local caption = root:AddChild(Text(BODYTEXTFONT, 23, label))
        caption:SetPosition(-70, y)
        local bg = root:AddChild(Image("images/global.xml", "square.tex"))
        bg:ScaleToSize(95, 38)
        bg:SetPosition(190, y)
        bg:SetTint(0.9, 0.88, 0.8, 1)
        local field = root:AddChild(TextEdit(BODYTEXTFONT, 25, tostring(values[index])))
        field:SetPosition(190, y)
        field:SetRegionSize(90, 36)
        field:SetTextLengthLimit(6)
        self.fields[index] = field
    end
    self.message = root:AddChild(Text(BODYTEXTFONT, 20,
        kind == "time" and "时段可跨天；0% 是一天开始，100% 是一天结束。"
        or "达到阈值输出绿色；可串联非门反转。"))
    self.message:SetPosition(0, -65)
    local save = root:AddChild(TextButton())
    save:SetText("应用")
    save:SetPosition(-100, -120)
    save:SetOnClick(function()
        local a, b = tonumber(self.fields[1]:GetString()), self.fields[2] ~= nil and tonumber(self.fields[2]:GetString()) or nil
        if a == nil or (#self.fields == 2 and b == nil) then
            self.message:SetString("请输入有效数字。")
            return
        end
        if kind ~= "temperature" then a, b = a / 100, b ~= nil and b / 100 or nil end
        -- Reuse validation on a disposable table; only the server changes the device.
        if not require("kei/signal_system").Configure({ kei_signal_type = kind }, a, b) then
            self.message:SetString("数值超出范围，或上下限顺序不正确。")
            return
        end
        SendModRPCToServer(MOD_RPC.TendouKei.ConfigureAutomation, target, a, b)
        TheFrontEnd:PopScreen(self)
    end)
    local close = root:AddChild(TextButton())
    close:SetText("取消")
    close:SetPosition(100, -120)
    close:SetOnClick(function() TheFrontEnd:PopScreen(self) end)
    self.default_focus = self.fields[1]
    self.fields[1]:SetFocusChangeDir(MOVE_DOWN, self.fields[2] or save)
    if self.fields[2] ~= nil then
        self.fields[2]:SetFocusChangeDir(MOVE_UP, self.fields[1])
        self.fields[2]:SetFocusChangeDir(MOVE_DOWN, save)
    end
    save:SetFocusChangeDir(MOVE_UP, self.fields[#self.fields])
    close:SetFocusChangeDir(MOVE_UP, self.fields[#self.fields])
    save:SetFocusChangeDir(MOVE_RIGHT, close)
    close:SetFocusChangeDir(MOVE_LEFT, save)
end)

function AutomationScreen:OnControl(control, down)
    if AutomationScreen._base.OnControl(self, control, down) then return true end
    if not down and (control == CONTROL_CANCEL or control == CONTROL_MENU_BACK) then
        TheFrontEnd:PopScreen(self)
        return true
    end
    return false
end

return AutomationScreen
