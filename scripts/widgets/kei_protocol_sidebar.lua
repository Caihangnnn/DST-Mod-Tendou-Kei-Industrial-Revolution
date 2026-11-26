local Widget = require("widgets/widget")
local Image = require("widgets/image")
local ImageButton = require("widgets/imagebutton")
local ProtocolSlotUnlocks = require("kei/protocols/slot_unlocks")
local ProtocolContainers = require("kei/protocols/containers")
local MINI_ALICE_WIDGET = require("containers").params.kei_mini_alice_box.widget

-- Alice and this panel share toprow_inv. Match its rendered 64px slots and
-- row spacing after ContainerWidget's .6 base scale and Alice's own scale.
local ALICE_SCALE = .6 * (MINI_ALICE_WIDGET.scale or 1)
local SLOT_SIZE = 64 * ALICE_SCALE
local SLOT_SPACING = (MINI_ALICE_WIDGET.slotpos[2].x - MINI_ALICE_WIDGET.slotpos[1].x) * ALICE_SCALE
local FIRST_ROW_Y = MINI_ALICE_WIDGET.pos.y
local TOGGLE_WIDTH, TOGGLE_HEIGHT = 40, 28
local SLIDE_TIME = .2
local ICON_PATH = "images/hud/kei_protocol_slot_"
local PANEL_ATLAS = "images/hud/kei_protocol_panel.xml"
local PANEL_PADDING = 8
local PANEL_WIDTH = SLOT_SIZE + PANEL_PADDING * 2
local PANEL_CAP_HEIGHT = PANEL_WIDTH * .375

local KeiProtocolSidebar = Class(Widget, function(self, owner, controls)
    Widget._ctor(self, "KeiProtocolSidebar")
    self.owner = owner
    self.controls = controls
    self.expanded = false
    self.slide = 0
    self.rows = {}
    self.request_time = 0

    -- The frame is artwork only. Slots and the arrow keep their own input.
    self.background = self:AddChild(Widget("protocol_panel_background"))
    self.background:SetClickable(false)
    self.background_middle = self.background:AddChild(Image(PANEL_ATLAS, "kei_protocol_panel_middle.tex"))
    self.background_top = self.background:AddChild(Image(PANEL_ATLAS, "kei_protocol_panel_top.tex"))
    self.background_bottom = self.background:AddChild(Image(PANEL_ATLAS, "kei_protocol_panel_bottom.tex"))
    for _, part in ipairs({ self.background_middle, self.background_top, self.background_bottom }) do
        part:SetClickable(false)
    end
    self.background_top:SetSize(PANEL_WIDTH, PANEL_CAP_HEIGHT)
    self.background_bottom:SetSize(PANEL_WIDTH, PANEL_CAP_HEIGHT)

    for index = 1, ProtocolSlotUnlocks.GetHardMaxSlots() do
        local row = self:AddChild(Widget("protocol_slot_" .. index))
        row.placeholder = row:AddChild(Image(ICON_PATH .. "locked.xml", "kei_protocol_slot_locked.tex"))
        row.placeholder:SetSize(SLOT_SIZE, SLOT_SIZE)
        -- Consume clicks while locked, or while the real container is arriving.
        row.placeholder.OnControl = function(_, control)
            return control == CONTROL_ACCEPT or control == CONTROL_SECONDARY
        end
        if index > 1 then row:Hide() end
        self.rows[index] = row
    end

    self.toggle = self:AddChild(ImageButton("images/ui.xml", "arrow2_up.tex", "arrow2_up_over.tex", "arrow2_up_down.tex", "arrow2_up_down.tex"))
    self.toggle.scale_on_focus = false
    self.toggle:ForceImageSize(TOGGLE_WIDTH, TOGGLE_HEIGHT)
    self.toggle:SetHoverText("展开协议槽\n或右键冒险手记")
    self.toggle:SetOnClick(function() self:SetExpanded(not self.expanded) end)

    local refresh = function() self:RefreshSlots() end
    self.inst:ListenForEvent("kei_protocol_containers_dirty", refresh, owner)
    self.inst:ListenForEvent("kei_protocol_slots_dirty", refresh, owner)
    self:RefreshSlots()
    self:RefreshPosition()
    self:StartUpdating()
end)

function KeiProtocolSidebar:GetAnchorPosition()
    local inventorybar = self.controls.inv
    local anchor = inventorybar.inspectcontrol
    local extra_x = 0
    if anchor == nil then
        -- The controller layout does not create the self-inspection button.
        anchor = inventorybar.inv[#inventorybar.inv]
        for _, slot in pairs(inventorybar.equip) do
            if anchor == nil or slot:GetPosition().x > anchor:GetPosition().x then
                anchor = slot
            end
        end
        extra_x = 80
    elseif anchor.icon ~= nil then
        -- The portrait sits left of the button centre (-4 at scale 1.25).
        -- Include that local offset so the entire column lines up with it.
        local scale_x = anchor:GetLooseScale()
        extra_x = anchor.icon:GetPosition().x * scale_x
    end
    -- Like WX-78's inventory container: the reference tile and toprow_inv
    -- share local coordinates. Keep the self-inspection column, but align the
    -- height with Alice instead of inheriting the inspection button's -7 Y.
    local position = anchor ~= nil and anchor:GetPosition() or Vector3(0, 0, 0)
    return Vector3(position.x + extra_x, FIRST_ROW_Y, position.z)
end

function KeiProtocolSidebar:GetSlotPosition(index)
    return Vector3(0, (index - 1) * SLOT_SPACING * self.slide, 0)
end

function KeiProtocolSidebar:RefreshPosition()
    self:SetPosition(self:GetAnchorPosition())
    -- Real ContainerWidgets are siblings; keep this frame underneath them.
    self:MoveToBack()
    self:UpdateSlotLayout()
end

function KeiProtocolSidebar:UpdateSlotLayout()
    local unlocked = ProtocolSlotUnlocks.GetUnlockedSlots(self.owner)
    for index, row in ipairs(self.rows) do
        row:SetPosition(self:GetSlotPosition(index))
        if index == 1 or self.slide > 0 then row:Show() else row:Hide() end
        if row.widget ~= nil and row.widget.inst:IsValid() and row.widget.isopen then
            -- The inventory parent supplies the scale for every slot and arrow.
            row.widget:CancelScaleTo()
            row.widget:SetScale(1)
            row.widget:RefreshPosition()
            if index <= unlocked and row:IsVisible() then row.widget:Show() else row.widget:Hide() end
        end
    end
    local arrow_y = (SLOT_SIZE + TOGGLE_HEIGHT) * .5 + (#self.rows - 1) * SLOT_SPACING * self.slide
    self.toggle:SetPosition(0, arrow_y, 0)

    -- Keep both caps intact while the middle stretches with the slots. The
    -- upper bound includes the separate arrow, even in the one-slot state.
    local bottom = -SLOT_SIZE * .5 - PANEL_PADDING
    local top = arrow_y + TOGGLE_HEIGHT * .5 + PANEL_PADDING
    self.background_top:SetPosition(0, top - PANEL_CAP_HEIGHT * .5, 0)
    self.background_bottom:SetPosition(0, bottom + PANEL_CAP_HEIGHT * .5, 0)
    self.background_middle:SetPosition(0, (top + bottom) * .5, 0)
    -- Overlap half a pixel under each cap to avoid seams at fractional scales.
    self.background_middle:SetSize(PANEL_WIDTH, top - bottom - PANEL_CAP_HEIGHT * 2 + 1)
end

function KeiProtocolSidebar:RequestContainers()
    local rpc = MOD_RPC ~= nil and MOD_RPC.TendouKei or nil
    if rpc ~= nil and rpc.SetProtocolPanelExpanded ~= nil then
        SendModRPCToServer(rpc.SetProtocolPanelExpanded, self.expanded)
        self.request_time = 1
    end
end

function KeiProtocolSidebar:SetExpanded(expanded, instant)
    self.expanded = expanded == true
    local direction = self.expanded and "down" or "up"
    self.toggle:SetTextures("images/ui.xml", "arrow2_" .. direction .. ".tex",
        "arrow2_" .. direction .. "_over.tex", "arrow2_" .. direction .. "_down.tex", "arrow2_" .. direction .. "_down.tex")
    self.toggle:ForceImageSize(TOGGLE_WIDTH, TOGGLE_HEIGHT)
    self.toggle:SetHoverText((self.expanded and "收起协议槽" or "展开协议槽") .. "\n或右键冒险手记")
    if instant then self.slide = self.expanded and 1 or 0 end

    local inventorybar = self.controls.inv
    local active = inventorybar.active_slot
    if not self.expanded and active ~= nil and (active._kei_protocol_sidebar_index or 0) > 1 then
        inventorybar:SelectDefaultSlot()
        inventorybar:UpdateCursor()
    end
    self:RequestContainers()
    self:RefreshPosition()
end

function KeiProtocolSidebar:GetContainerPosition(container)
    for index = 1, #self.rows do
        if ProtocolContainers.Get(self.owner, index) == container then
            -- ContainerWidget.posfn uses the same local anchor as the panel.
            -- Recompute it here because vanilla Rebuild refreshes siblings in
            -- arbitrary order, including before the panel itself is refreshed.
            return self:GetAnchorPosition() + self:GetSlotPosition(index)
        end
    end
end

function KeiProtocolSidebar:AttachContainerWidget(widget, container)
    for index, row in ipairs(self.rows) do
        if ProtocolContainers.Get(self.owner, index) == container then
            -- A close animation lives for .3s. Reopening sooner replaces the
            -- HUD's map entry, so retire the old widget before it is orphaned.
            if row.widget ~= nil and row.widget ~= widget and row.widget.inst:IsValid() then
                row.widget:Close()
                row.widget:Kill()
            end
            row.widget = widget
            local parent = self.controls.inv.toprow_inv
            if widget:GetParent() ~= parent then parent:AddChild(widget) end
            -- PlayerHud moves each new container to the back before Open.
            -- Restore the frame beneath it on attachment, including first join.
            self:MoveToBack()
            widget:CancelScaleTo()
            widget:SetScale(1)
            widget:RefreshPosition()
            widget.bganim:Hide()
            widget.bgimage:Hide()
            local slot = widget.inv[1]
            if slot ~= nil then
                slot._kei_protocol_sidebar_index = index
                slot.bgimage:SetSize(SLOT_SIZE, SLOT_SIZE)
            end
            row.placeholder:Hide()
            if row:IsVisible() then widget:Show() else widget:Hide() end
            return true
        end
    end
    -- net_entity and container classified can arrive in either order.
    widget:Hide()
    return false
end

function KeiProtocolSidebar:RefreshSlots()
    local unlocked = ProtocolSlotUnlocks.GetUnlockedSlots(self.owner)
    for index, row in ipairs(self.rows) do
        local state = index <= unlocked and "unlocked" or "locked"
        if row.state ~= state then
            row.state = state
            row.placeholder:SetTexture(ICON_PATH .. state .. ".xml", "kei_protocol_slot_" .. state .. ".tex")
            row.placeholder:SetSize(SLOT_SIZE, SLOT_SIZE)
            row.placeholder:SetHoverText("协议槽 " .. index .. (state == "locked" and "（未解锁）" or ""))
        end
        local container = ProtocolContainers.Get(self.owner, index)
        local widget = container ~= nil and self.controls.containers[container] or nil
        if not (index <= unlocked and widget ~= nil and widget.isopen and self:AttachContainerWidget(widget, container)) then
            if widget ~= nil then widget:Hide() end
            row.placeholder:Show()
            if index <= unlocked and (index == 1 or self.expanded) and self.request_time <= 0 then
                self:RequestContainers()
            end
        end
    end
end

function KeiProtocolSidebar:OnUpdate(dt)
    local visible = self.owner:IsValid() and not self.owner:HasTag("playerghost")
        and self.owner.replica ~= nil and self.owner.replica.inventory ~= nil
        and self.controls.inv:IsVisible()
    if visible ~= self.shown then
        if visible then
            self:Show()
            self:RefreshPosition()
            self.request_time = 0
        else
            self:SetExpanded(false, true)
            self:Hide()
            self:UpdateSlotLayout()
        end
    end
    if not visible then return end

    self.request_time = math.max(0, self.request_time - dt)
    local slide = math.clamp(self.slide + (self.expanded and dt or -dt) / SLIDE_TIME, 0, 1)
    if slide ~= self.slide then
        self.slide = slide
        self:UpdateSlotLayout()
    end
    self.refresh_time = (self.refresh_time or 0) - dt
    if self.refresh_time <= 0 then
        self.refresh_time = .1
        self:RefreshSlots()
    end
end

return KeiProtocolSidebar
