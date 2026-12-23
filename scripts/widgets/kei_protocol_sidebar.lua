local Widget = require("widgets/widget")
local Image = require("widgets/image")
local Skin = require("widgets/kei_container_frame")
local ProtocolSlotUnlocks = require("kei/protocols/slot_unlocks")
local ProtocolContainers = require("kei/protocols/containers")
local MINI_ALICE_WIDGET = require("containers").params.kei_mini_alice_box.widget

-- Use the same pitch as the preset box so the orbits clear one another.
local binder_slots = require("containers").params.kei_protocol_binder.widget.slotpos
local SLOT_SPACING = binder_slots[2] and (binder_slots[1].y - binder_slots[2].y) or 80
local FIRST_ROW_Y = MINI_ALICE_WIDGET.pos.y
local SLIDE_TIME = .2
local PANEL_PADDING = 8

local KeiProtocolSidebar = Class(Widget, function(self, owner, controls)
    Widget._ctor(self, "KeiProtocolSidebar")
    self.owner = owner
    self.controls = controls
    self.expanded = false
    self.slide = 0
    self.rows = {}
    self.request_time = 0

    self.background = self:AddChild(Skin("rail"))

    for index = 1, ProtocolSlotUnlocks.GetMaxSlots() do
        local row = self:AddChild(Widget("protocol_slot_" .. index))
        row.placeholder = row:AddChild(Image("images/hud.xml", "inv_slot.tex"))
        self.slot_art_size = row.placeholder:GetSize()
        -- Consume clicks while locked, or while the real container is arriving.
        row.placeholder.OnControl = function(_, control)
            return control == CONTROL_ACCEPT or control == CONTROL_SECONDARY
        end
        if index > 1 then row:Hide() end
        self.rows[index] = row
    end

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
    if self:GetParent() ~= nil then
        self:MoveToBack()
    end
    self:UpdateSlotLayout()
end

function KeiProtocolSidebar:UpdateSlotLayout()
    local unlocked = ProtocolSlotUnlocks.GetUnlockedSlots(self.owner)
    for index, row in ipairs(self.rows) do
        row:SetPosition(self:GetSlotPosition(index))
        if index == 1 or self.slide > 0 then row:Show() else row:Hide() end
        if row.widget ~= nil and row.widget.inst:IsValid() and row.widget.isopen then
            -- The inventory parent supplies the scale for every slot.
            row.widget:CancelScaleTo()
            row.widget:SetScale(1)
            row.widget:RefreshPosition()
            if index <= unlocked and row:IsVisible() then row.widget:Show() else row.widget:Hide() end
        end
    end
    local bottom = -self.slot_art_size * .5 - PANEL_PADDING
    local top = self:GetSlotPosition(#self.rows).y - bottom
    self.background:SetBounds(self.slot_art_size + PANEL_PADDING * 2, bottom, top)
end

function KeiProtocolSidebar:RequestContainers()
    local rpc = MOD_RPC ~= nil and MOD_RPC.TendouKei or nil
    if rpc ~= nil and rpc.SetProtocolPanelExpanded ~= nil then
        SendModRPCToServer(rpc.SetProtocolPanelExpanded, self.expanded)
        self.request_time = 1
    end
end

function KeiProtocolSidebar:ToggleExpanded()
    self.expanded = not self.expanded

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
            Skin.SetProtocolSlotTexture(row.placeholder, state)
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
