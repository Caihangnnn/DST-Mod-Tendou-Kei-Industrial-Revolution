if TheNet:IsDedicated() then return end

local KeiProtocolSidebar = require("widgets/kei_protocol_sidebar")

local function GetSidebar(inventorybar)
    local hud = inventorybar.owner ~= nil and inventorybar.owner.HUD or nil
    return hud ~= nil and hud.controls ~= nil and hud.controls.kei_protocol_sidebar or nil
end

local function BindInspectToggle(inventorybar)
    local button = inventorybar.inspectcontrol
    if button == nil or button._kei_protocol_toggle_bound then return end
    button._kei_protocol_toggle_bound = true

    local old_OnControl = button.OnControl
    button.OnControl = function(widget, control, down, ...)
        if control == CONTROL_SECONDARY then
            local sidebar = GetSidebar(inventorybar)
            if widget.focus and widget:IsEnabled() and widget:IsVisible()
                and sidebar ~= nil and sidebar:IsVisible()
            then
                if down then
                    widget._kei_protocol_right_down = true
                elseif widget._kei_protocol_right_down then
                    widget._kei_protocol_right_down = nil
                    sidebar:ToggleExpanded()
                end
                -- Consume both edges so right-click does not reach world actions.
                return true
            end
            widget._kei_protocol_right_down = nil
        end
        return old_OnControl(widget, control, down, ...)
    end

    local old_OnLoseFocus = button.OnLoseFocus
    button.OnLoseFocus = function(widget, ...)
        widget._kei_protocol_right_down = nil
        return old_OnLoseFocus(widget, ...)
    end
end

local function EnsureSidebar(controls)
    if controls.owner == nil or not controls.owner:HasTag("kei")
        or controls.kei_protocol_sidebar ~= nil or controls.inv.toprow_inv == nil
    then
        return
    end
    -- This is the same preserved container layer used by WX-78. Vanilla
    -- inventory Rebuild calls RefreshPosition on all of its children.
    controls.kei_protocol_sidebar = controls.inv.toprow_inv:AddChild(KeiProtocolSidebar(controls.owner, controls))
    controls.kei_protocol_sidebar:RefreshSlots()
    controls.kei_protocol_sidebar:RefreshPosition()
end

AddClassPostConstruct("widgets/controls", EnsureSidebar)

AddClassPostConstruct("widgets/inventorybar", function(self)
    if self.owner == nil or not self.owner:HasTag("kei") then return end

    BindInspectToggle(self)
    local old_Rebuild = self.Rebuild
    self.Rebuild = function(inventorybar, ...)
        local result = old_Rebuild(inventorybar, ...)
        -- Rebuild replaces the inspection button, so bind the new instance too.
        BindInspectToggle(inventorybar)
        local hud = inventorybar.owner.HUD
        if hud ~= nil and hud.controls ~= nil then EnsureSidebar(hud.controls) end
        return result
    end

    -- Protocol slots inherit the inventory scale once, just like the adjacent
    -- inventory tiles. Do not apply ContainerWidget's additional scale to them.
    local function MatchInventoryScale(widget)
        local container = widget.container
        if container and (container:HasTag("kei_protocol_slot") or container:HasTag("kei_mini_alice")) then
            widget:CancelScaleTo()
            widget:SetScale(1)
        end
    end
    local function MatchOpenInventoryChildren(inventorybar)
        local hud = inventorybar.owner.HUD
        if hud and hud.controls then
            for _, widget in pairs(hud.controls.containers) do MatchInventoryScale(widget) end
        end
    end
    local old_OnNewContainerWidget = self.OnNewContainerWidget
    self.OnNewContainerWidget = function(inventorybar, widget, ...)
        local result = old_OnNewContainerWidget(inventorybar, widget, ...)
        MatchInventoryScale(widget)
        return result
    end

    -- Real ContainerWidgets already participate in vanilla controller navigation.
    -- Exclude the six collapsed rows when choosing the next slot.
    local old_GetClosestWidget = self.GetClosestWidget
    self.GetClosestWidget = function(inventorybar, lists, ...)
        local visible_lists, originals = {}, {}
        for key, list in pairs(lists) do
            local visible = {}
            for index, slot in pairs(list) do
                if slot:IsVisible() then visible[index] = slot end
            end
            visible_lists[key] = visible
            originals[visible] = list
        end
        local slot, list = old_GetClosestWidget(inventorybar, visible_lists, ...)
        return slot, originals[list]
    end

    local old_OpenControllerInventory = self.OpenControllerInventory
    self.OpenControllerInventory = function(inventorybar, ...)
        local result = old_OpenControllerInventory(inventorybar, ...)
        MatchOpenInventoryChildren(inventorybar)
        return result
    end
    local old_CloseControllerInventory = self.CloseControllerInventory
    self.CloseControllerInventory = function(inventorybar, ...)
        local result = old_CloseControllerInventory(inventorybar, ...)
        MatchOpenInventoryChildren(inventorybar)
        return result
    end
end)
