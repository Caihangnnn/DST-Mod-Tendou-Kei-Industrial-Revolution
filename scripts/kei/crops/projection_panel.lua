local Plants = require("kei/crops/projection_plants")
local Slots = require("kei/crops/projection_slots")
local ATLAS = "images/hud/kei_plant_projector.xml"
local Panel = {}

local function CanToggle(inst)
    if inst._projection_count:value() > 0 then return true end
    local input = inst.replica.container:GetItemInSlot(1)
    return not inst._projection_full:value() and input ~= nil and Plants.Get(input.prefab) ~= nil
end

local function Toggle(inst, doer)
    if not TheWorld.ismastersim then
        SendRPCToServer(RPC.DoWidgetButtonAction, nil, inst, nil)
    elseif inst.components.container:IsOpenedBy(doer) and CanToggle(inst) then
        local projector = inst.components.kei_plantprojector
        if projector.input then projector:Stop() else projector:Start() end
    end
end

local port = { atlas = ATLAS, image = "port.tex" }
local widget = {
    bgatlas = ATLAS, bgimage = "panel.tex", side_align_tip = 260,
    pos = Vector3(0, 180, 0),
    slotpos = { Vector3(-182, 52, 0) }, slotbg = { port },
    buttoninfo = { text = "投影", position = Vector3(137, 52, 0), fn = Toggle, validfn = CanToggle },
    -- Keep the tall central projection visible even when zoomed out.
    plate_width = 500, plate_height = 244, roof = Vector3(410, -145, 0), anchor_side = true,
}
for i = 1, Slots.OUTPUTS do
    table.insert(widget.slotpos, Vector3((i - (Slots.OUTPUTS + 1) / 2) * 76, -56, 0))
    table.insert(widget.slotbg, port)
end
Panel.params = {
    widget = widget, type = "chest", usespecificslotsforitems = true,
    itemtestfn = Slots.ItemTest, openlimit = 1,
}

local stages = { "萌发", "生长", "将熟" }
function Panel.Open(ui, inst)
    local Text = require("widgets/text")
    local font = TheFrontEnd:GetGraphicsOptions():IsSmallTexturesMode() and FALLBACK_FONT_FULL or DEFAULTFONT
    ui.bgimage:SetSize(widget.plate_width, widget.plate_height)
    local title = ui.bgimage:AddChild(Text(font, 33, STRINGS.NAMES.KEI_PLANT_PROJECTOR, { .93, 1, 1, 1 }))
    local state = ui.bgimage:AddChild(Text(font, 28, "", { .46, 1, .87, 1 }))
    title:SetPosition(-40, 72)
    state:SetPosition(-40, 36)
    title:SetClickable(false)
    state:SetClickable(false)
    ui._kei_machine_labels = { title, state }
    local button = ui.button
    button:SetTextures(ATLAS, "start.tex", "hover.tex", "disabled.tex")
    button:ForceImageSize(154, 66)
    button:SetFont(font)
    button:SetDisabledFont(font)
    button:SetTextSize(29)
    button:SetTextColour(.06, .13, .26, 1)
    button:SetTextFocusColour(.03, .10, .27, 1)
    button:SetTextDisabledColour(.38, .48, .63, 1)
    button.text:SetPosition(0, 1)
    local function Refresh()
        local count = inst._projection_count:value()
        local running = count > 0
        local status = inst._projection_full:value() and "请腾出收获格"
            or running and inst._projection_signal_off:value() and "信号暂停"
            or running and not inst._kei_powered:value() and "缺电 400 W"
            or running and (count .. " 株 · " .. (stages[inst._projection_stage:value()] or stages[1]))
            or inst.replica.container:GetItemInSlot(1) and "需电 400 W" or "放入移植株"
        state:SetString(status)
        button:SetText(running and "停止投影" or "投影")
        if CanToggle(inst) then button:Enable() else button:Disable() end
    end
    for _, event in ipairs({ "keiprojectiondirty", "itemget", "itemlose", "refresh" }) do
        button.inst:ListenForEvent(event, Refresh, inst)
    end
    Refresh()

    -- Suppress local split/drag predictions as well as the server-side checks.
    local input = ui.inv[1]
    for _, method in ipairs({ "Click", "TradeItem", "DropItem", "UseItem" }) do
        local original = input[method]
        input[method] = function(slot, ...)
            if inst._projection_count:value() == 0 then return original(slot, ...) end
            TheFocalPoint.SoundEmitter:PlaySound("dontstarve/HUD/click_negative")
        end
    end
end

return Panel
