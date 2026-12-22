local containers = require("containers")
local MachineWidgets = require("kei/machine_container_widgets")
local ProjectionPanel = require("kei/crops/projection_panel")
containers.params.kei_plant_projector = ProjectionPanel.params
local BatterySlots = require("kei/power/battery_slots")
local OutputSlot = require("kei/power/output_slot")
local DiscPress = require("kei/power/disc_press")
local MiniAlice = require("kei/mini_alice")

-- 物理槽位按配置支持的最大页数分配。
-- 可见页数和物品访问权限仍按当前配置及已解锁页数限制。
local mini_alice_max_slots = MiniAlice.HARD_MAX_PAGES * MiniAlice.SLOTS_PER_PAGE
containers.MAXITEMSLOTS = math.max(containers.MAXITEMSLOTS or 0, mini_alice_max_slots)

for prefab in pairs(BatterySlots.devices) do
    containers.params[prefab] = {
        widget = MachineWidgets[prefab],
        type = "chest",
        openlimit = 1,
        usespecificslotsforitems = true,
        acceptsstacks = true,
        itemtestfn = BatterySlots.ItemTest,
    }
end

local function SingleDeviceSlotWidget(image, height)
    return {
        slotpos = { Vector3(0, 0, 0) },
        pos = Vector3(0, height or 100, 0),
        side_align_tip = 58,
        bgatlas = "images/inventoryimages/transparent_slot.xml",
        bgimage = "transparent_slot.tex",
        slotbg = { { atlas = "images/hud/" .. image .. ".xml", image = image .. ".tex" } },
        slotscale = .82,
        slothighlightscale = .9,
    }
end

containers.params.kei_star_forge = {
    type = "chest",
    widget = SingleDeviceSlotWidget("kei_data_miner_slot"),
    acceptsstacks = true,
    openlimit = 1,
    itemtestfn = OutputSlot.ItemTest("kei_star_orb"),
}

containers.params.kei_battery_synth = {
    type = "chest",
    widget = MachineWidgets.kei_battery_synth,
    usespecificslotsforitems = true,
    acceptsstacks = true,
    openlimit = 1,
    itemtestfn = require("kei/power/battery_synth").ItemTest,
}

containers.params.kei_disc_press = {
    type = "chest",
    widget = MachineWidgets.kei_disc_press,
    usespecificslotsforitems = true,
    acceptsstacks = true,
    openlimit = 1,
    itemtestfn = DiscPress.ItemTest,
}

containers.params.kei_data_miner = {
    type = "chest",
    widget = SingleDeviceSlotWidget("kei_data_miner_slot"),
    itemtestfn = OutputSlot.ItemTest("kei_data_disk"),
}

containers.params.kei_oil_well = {
    type = "chest",
    widget = SingleDeviceSlotWidget("kei_oil_well_slot"),
    itemtestfn = OutputSlot.ItemTest("kei_crude_oil"),
}

containers.params.kei_rabbit_wheel = {
    widget = MachineWidgets.kei_rabbit_wheel,
    type = "chest",
    acceptsstacks = false,
    usespecificslotsforitems = true,
    openlimit = 1,
    itemtestfn = function(container, item, slot)
        return (slot == nil or slot == 1) and item ~= nil and item.prefab == "rabbit"
            and (item.components.health == nil or not item.components.health:IsDead())
    end,
}

containers.params.kei_generator_petrol = {
    type = "chest",
    widget = SingleDeviceSlotWidget("kei_petrol_fuel_slot"),
    itemtestfn = function(container, item, slot)
        return (slot == nil or slot == 1) and item.prefab == "kei_crude_oil"
    end,
}

containers.params.kei_generator_nuclear = {
    type = "chest",
    widget = SingleDeviceSlotWidget("kei_nuclear_shard_slot", 200),
    acceptsstacks = false,
    itemtestfn = function(container, item, slot)
        return (slot == nil or slot == 1) and item.prefab == "alterguardianhatshard"
    end,
}

local function IsFanIceFish(item)
    if item == nil then
        return false
    end
    local name = item.prefab
    if name == "oceanfish_medium_8_inv"
        or name == "oceanfish_medium_8"
        or name == "oceanfish_small_8_inv"
        or name == "oceanfish_small_8"
    then
        return true
    end
    if item.HasTag ~= nil and (item:HasTag("ice_fish") or item:HasTag("icefish")) then
        return true
    end
    return false
end

local function IsFanIceBlock(item)
    return item ~= nil and item.prefab == "ice"
end

containers.params.kei_fanice = {
    widget = MachineWidgets.kei_fanice,
    usespecificslotsforitems = true,
    type = "chest",
    openlimit = 1,
}

function containers.params.kei_fanice.itemtestfn(container, item, slot)
    if slot == 1 then
        return IsFanIceBlock(item) == true
    elseif slot == 2 then
        return IsFanIceFish(item) == true
    elseif slot == nil then
        return IsFanIceBlock(item) == true or IsFanIceFish(item) == true
    end
    return false
end

containers.params.kei_fanIce = containers.params.kei_fanice

containers.params.kei_protocol_container = {
    type = "kei_protocol", -- Do not close Alice or other inventory containers.
    typefn = function() return "inv" end,
    widget = {
        slotpos = { Vector3(0, 0, 0) },
        bgatlas = "images/inventoryimages/transparent_slot.xml",
        bgimage = "transparent_slot.tex",
        top_align_tip = 50,
    },
}
containers.params.kei_protocol_container.itemtestfn = function(container, item, slot)
    local inst = container.inst
    return item ~= nil and item:HasTag("kei_protocol_cd")
        and (inst._kei_loading_contents == true
            or (inst._kei_protocol_unlocked ~= nil and inst._kei_protocol_unlocked:value()))
end

local function IsMiniAliceContainer(container)
    return container ~= nil
        and container.inst ~= nil
        and container.inst:HasTag("kei_mini_alice")
end

local function IsAccessibleMiniAliceSlot(container, slot)
    -- A nested Alice is loaded before its inventory owner is restored.
    -- Do not apply the owner's unlocked-page limit during that pass.
    if container ~= nil and container._kei_mini_alice_loading then
        return true
    end
    return not IsMiniAliceContainer(container)
        or MiniAlice.IsSlotAccessible(container, slot)
end

local function IsMiniAliceEffectivelyFull(container)
    if not IsMiniAliceContainer(container) then
        return nil
    end

    local accessible_slots = 0
    local occupied_slots = 0
    for slot = 1, container:GetNumSlots() do
        if IsAccessibleMiniAliceSlot(container, slot) then
            accessible_slots = accessible_slots + 1
            if container:GetItemInSlot(slot) ~= nil then
                occupied_slots = occupied_slots + 1
            end
        end
    end

    return occupied_slots >= accessible_slots
end

local function ContainerHasRoomForItem(container, item)
    if container == nil
        or item == nil
        or not container:CanTakeItemInSlot(item)
    then
        return false
    end

    for slot = 1, container:GetNumSlots() do
        local stored = container:GetItemInSlot(slot)
        if stored == nil then
            if container:CanTakeItemInSlot(item, slot) then
                return true
            end
        elseif container:AcceptsStacks()
            and stored.components.stackable ~= nil
            and not stored.components.stackable:IsFull()
            and stored.components.stackable:CanStackWith(item)
            and container:CanTakeItemInSlot(item, slot)
        then
            return true
        end
    end

    return false
end

local function FindOpenProtocolBinderWithRoom(opener, item)
    local inventory = opener ~= nil and opener.components.inventory or nil
    if inventory == nil then
        return nil
    end

    for container_inst in pairs(inventory.opencontainers) do
        local container = container_inst.components.container
        if container_inst:HasTag("kei_protocol_binder")
            and container ~= nil
            and container:IsOpenedBy(opener)
            and ContainerHasRoomForItem(container, item)
        then
            return container_inst
        end
    end
end

local function FindOpenMiniAliceWithRoom(opener, item)
    local inventory = opener ~= nil and opener.components.inventory or nil
    if inventory == nil then
        return nil
    end

    for container_inst in pairs(inventory.opencontainers) do
        local container = container_inst.components.container
        if container_inst:HasTag("kei_mini_alice")
            and container ~= nil
            and container:IsOpenedBy(opener)
            and ContainerHasRoomForItem(container, item)
        then
            return container_inst
        end
    end
end

local function InventoryHasMainRoomForItem(inventory, item)
    if inventory == nil
        or item == nil
        or not inventory:IsOpenedBy(inventory.inst)
    then
        return false
    end

    for slot = 1, inventory.maxslots do
        local stored = inventory:GetItemInSlot(slot)
        if stored == nil then
            if inventory:CanTakeItemInSlot(item, slot) then
                return true
            end
        elseif stored.components.stackable ~= nil
            and not stored.components.stackable:IsFull()
            and stored.components.stackable:CanStackWith(item)
            and inventory:CanTakeItemInSlot(item, slot)
        then
            return true
        end
    end

    return false
end

local function FindProtocolMoveDestination(opener, item)
    local inventory = opener ~= nil and opener.components.inventory or nil
    if inventory == nil or item == nil then
        return nil
    end

    -- Keep this order identical to the client-side prediction below.
    local binder = FindOpenProtocolBinderWithRoom(opener, item)
    if binder ~= nil then
        return binder
    end

    if InventoryHasMainRoomForItem(inventory, item) then
        return opener
    end

    local alice = FindOpenMiniAliceWithRoom(opener, item)
    if alice ~= nil then
        return alice
    end

    local overflow = inventory:GetOverflowContainer()
    if overflow ~= nil
        and overflow:IsOpenedBy(opener)
        and ContainerHasRoomForItem(overflow, item)
    then
        return overflow.inst
    end
end

AddComponentPostInit("container", function(self)
    local old_CanTakeItemInSlot = self.CanTakeItemInSlot
    local old_IsFull = self.IsFull
    local old_MoveItemFromAllOfSlot = self.MoveItemFromAllOfSlot
    local old_MoveItemFromHalfOfSlot = self.MoveItemFromHalfOfSlot
    local old_MoveItemFromCountOfSlot = self.MoveItemFromCountOfSlot
    local old_GiveItem = self.GiveItem
    local old_RemoveItemBySlot = self.RemoveItemBySlot
    local old_DropItemBySlot = self.DropItemBySlot
    local old_RemoveItem = self.RemoveItem
    local old_OnLoad = self.OnLoad

    function self:OnLoad(data, newents)
        local is_mini_alice = IsMiniAliceContainer(self)
        if is_mini_alice then
            self._kei_mini_alice_loading = true
        end

        local result = old_OnLoad(self, data, newents)

        if is_mini_alice then
            self._kei_mini_alice_loading = nil
        end
        return result
    end

    -- Vanilla FindBestContainer uses IsFull before it searches for a target.
    -- Locked Alice slots are intentionally empty, so count only unlocked slots
    -- or vanilla will select Alice even though it cannot receive the item.
    function self:IsFull()
        if IsMiniAliceContainer(self) then
            return IsMiniAliceEffectivelyFull(self)
        end
        return old_IsFull(self)
    end

    local function FindAccessibleMiniAliceSlot(container, item)
        if not IsMiniAliceContainer(container) or item == nil then
            return nil
        end

        if container:AcceptsStacks() and item.components.stackable ~= nil then
            for slot = 1, container:GetNumSlots() do
                local stored = container:GetItemInSlot(slot)
                if stored ~= nil
                    and stored.components.stackable ~= nil
                    and not stored.components.stackable:IsFull()
                    and stored.components.stackable:CanStackWith(item)
                    and container:CanTakeItemInSlot(item, slot)
                then
                    return slot
                end
            end
        end

        for slot = 1, container:GetNumSlots() do
            if container:GetItemInSlot(slot) == nil
                and container:CanTakeItemInSlot(item, slot)
            then
                return slot
            end
        end
    end

    function self:CanTakeItemInSlot(item, slot)
        if not IsAccessibleMiniAliceSlot(self, slot) then
            return false
        end
        return old_CanTakeItemInSlot(self, item, slot)
    end

    function self:GiveItem(item, slot, src_pos, drop_on_fail)
        if IsMiniAliceContainer(self) then
            if slot ~= nil then
                if not MiniAlice.IsSlotAccessible(self, slot) then
                    return false
                end
            else
                slot = FindAccessibleMiniAliceSlot(self, item)
                if slot == nil then
                    return false
                end
            end
        end
        return old_GiveItem(self, item, slot, src_pos, drop_on_fail)
    end

    function self:RemoveItemBySlot(slot, ...)
        if not IsAccessibleMiniAliceSlot(self, slot) then
            return nil
        end
        return old_RemoveItemBySlot(self, slot, ...)
    end

    function self:DropItemBySlot(slot, ...)
        if not IsAccessibleMiniAliceSlot(self, slot) then
            return nil
        end
        return old_DropItemBySlot(self, slot, ...)
    end

    function self:RemoveItem(item, ...)
        if IsMiniAliceContainer(self) and item ~= nil then
            local slot = self:GetItemSlot(item)
            if slot ~= nil and not IsAccessibleMiniAliceSlot(self, slot) then
                return nil
            end
        end
        return old_RemoveItem(self, item, ...)
    end

    function self:MoveItemFromAllOfSlot(slot, container, opener, ...)
        if not IsAccessibleMiniAliceSlot(self, slot) then
            return
        end

        local item = self:GetItemInSlot(slot)
        if opener ~= nil
            and self.inst:HasTag("kei_protocol_slot")
            and item ~= nil
            and item:HasTag("kei_protocol_cd")
            and item.components.inventoryitem ~= nil
            and not item.components.inventoryitem.islockedinslot
        then
            local destination = FindProtocolMoveDestination(opener, item)
            if destination ~= nil then
                old_MoveItemFromAllOfSlot(self, slot, destination, opener, ...)
                return
            end

            return
        end

        old_MoveItemFromAllOfSlot(self, slot, container, opener, ...)
    end

    function self:MoveItemFromHalfOfSlot(slot, container, opener, ...)
        if not IsAccessibleMiniAliceSlot(self, slot) then
            return
        end

        return old_MoveItemFromHalfOfSlot(self, slot, container, opener, ...)
    end

    function self:MoveItemFromCountOfSlot(slot, container, count, opener, ...)
        if not IsAccessibleMiniAliceSlot(self, slot) then
            return
        end

        return old_MoveItemFromCountOfSlot(self, slot, container, count, opener, ...)
    end
end)

local function ClientContainerHasRoomForItem(container, item)
    if container == nil
        or item == nil
        or not container:CanTakeItemInSlot(item)
    then
        return false
    end

    local item_stackable = item.replica.stackable
    if container:AcceptsStacks() and item_stackable ~= nil then
        for slot = 1, container:GetNumSlots() do
            local stored = container:GetItemInSlot(slot)
            local stored_stackable = stored ~= nil and stored.replica.stackable or nil
            if stored ~= nil
                and stored_stackable ~= nil
                and not stored_stackable:IsFull()
                and stored_stackable:CanStackWith(item)
                and container:CanTakeItemInSlot(item, slot)
            then
                return true
            end
        end
    end

    for slot = 1, container:GetNumSlots() do
        if container:GetItemInSlot(slot) == nil and container:CanTakeItemInSlot(item, slot) then
            return true
        end
    end

    return false
end

local function ClientFindOpenProtocolBinderWithRoom(character, item)
    local inventory = character ~= nil and character.replica.inventory or nil
    local opencontainers = inventory ~= nil and inventory:GetOpenContainers() or nil
    if opencontainers == nil then
        return nil
    end

    for container_inst in pairs(opencontainers) do
        local container = container_inst.replica.container
        if container_inst:HasTag("kei_protocol_binder")
            and container ~= nil
            and container:IsOpenedBy(character)
            and ClientContainerHasRoomForItem(container, item)
        then
            return container_inst
        end
    end
end

local function ClientFindOpenMiniAliceWithRoom(character, item)
    local inventory = character ~= nil and character.replica.inventory or nil
    local opencontainers = inventory ~= nil and inventory:GetOpenContainers() or nil
    if opencontainers == nil then
        return nil
    end

    for container_inst in pairs(opencontainers) do
        local container = container_inst.replica.container
        if container_inst:HasTag("kei_mini_alice")
            and container ~= nil
            and container:IsOpenedBy(character)
            and ClientContainerHasRoomForItem(container, item)
        then
            return container_inst
        end
    end
end

local function ClientInventoryHasMainRoomForItem(character, item)
    local inventory = character ~= nil and character.replica.inventory or nil
    if inventory == nil or item == nil or not inventory:IsOpenedBy(character) then
        return false
    end

    return ClientContainerHasRoomForItem(inventory, item)
end

local function ClientFindProtocolMoveDestination(character, item)
    local inventory = character ~= nil and character.replica.inventory or nil
    if inventory == nil or item == nil then
        return nil
    end

    -- Keep this order identical to the server-side validation above.
    local binder = ClientFindOpenProtocolBinderWithRoom(character, item)
    if binder ~= nil then
        return binder
    end

    if ClientInventoryHasMainRoomForItem(character, item) then
        return character
    end

    local alice = ClientFindOpenMiniAliceWithRoom(character, item)
    if alice ~= nil then
        return alice
    end

    local overflow = inventory:GetOverflowContainer()
    if overflow ~= nil
        and overflow:IsOpenedBy(character)
        and ClientContainerHasRoomForItem(overflow, item)
    then
        return overflow.inst
    end
end

if not TheNet:IsDedicated() then
    local function IsMiniAliceReplica(container)
        return container ~= nil
            and container.inst ~= nil
            and container.inst:HasTag("kei_mini_alice")
    end

    local function FindClientMiniAliceSlot(container, item)
        if not IsMiniAliceReplica(container) or item == nil then
            return nil
        end

        if container:AcceptsStacks() and item.replica.stackable ~= nil then
            for slot = 1, container:GetNumSlots() do
                local stored = container:GetItemInSlot(slot)
                local stored_stackable = stored ~= nil and stored.replica.stackable or nil
                if stored_stackable ~= nil
                    and not stored_stackable:IsFull()
                    and stored_stackable:CanStackWith(item)
                    and MiniAlice.IsSlotAccessible(container, slot)
                    and container:CanTakeItemInSlot(item, slot)
                then
                    return slot
                end
            end
        end

        for slot = 1, container:GetNumSlots() do
            if container:GetItemInSlot(slot) == nil
                and MiniAlice.IsSlotAccessible(container, slot)
                and container:CanTakeItemInSlot(item, slot)
            then
                return slot
            end
        end
    end

    AddClassPostConstruct("components/container_replica", function(self)
        local old_CanTakeItemInSlot = self.CanTakeItemInSlot
        local old_IsFull = self.IsFull

        function self:CanTakeItemInSlot(item, slot)
            if self.inst ~= nil
                and self.inst:HasTag("kei_mini_alice")
                and slot ~= nil
                and not MiniAlice.IsSlotAccessible(self, slot)
            then
                return false
            end
            return old_CanTakeItemInSlot(self, item, slot)
        end

        function self:IsFull()
            if IsMiniAliceContainer(self) then
                return IsMiniAliceEffectivelyFull(self)
            end
            return old_IsFull(self)
        end
    end)

    AddClassPostConstruct("widgets/invslot", function(self)
        local old_TradeItem = self.TradeItem

        function self:TradeItem(stack_mod, ...)
            local slot_number = self.num
            local character = self.owner
            local inventory = character ~= nil and character.replica.inventory or nil
            local container = self.container
            local container_inst = container ~= nil and container.inst or nil
            local container_item = container ~= nil
                and (container.IsReadOnlyContainer == nil or not container:IsReadOnlyContainer())
                and container:GetItemInSlot(slot_number)
                or nil

            if not stack_mod
                and character ~= nil
                and inventory ~= nil
                and container_inst ~= nil
                and container_inst:HasTag("kei_protocol_slot")
                and container_item ~= nil
                and container_item:HasTag("kei_protocol_cd")
                and container_item.replica.inventoryitem ~= nil
                and not container_item.replica.inventoryitem:IsLockedInSlot()
            then
                local dest_inst = ClientFindProtocolMoveDestination(character, container_item)

                if dest_inst ~= nil then
                    container:MoveItemFromAllOfSlot(slot_number, dest_inst)
                    TheFocalPoint.SoundEmitter:PlaySound("dontstarve/HUD/click_object")
                else
                    TheFocalPoint.SoundEmitter:PlaySound("dontstarve/HUD/click_negative")
                end
                return
            end

            return old_TradeItem(self, stack_mod, ...)
        end
    end)

    AddPrefabPostInit("container_classified", function(inst)
        local old_ReceiveItem = inst.ReceiveItem
        if old_ReceiveItem == nil then
            return
        end

        function inst:ReceiveItem(item, count, forceslot, ...)
            local parent = self._parent
            if parent ~= nil and parent:HasTag("kei_mini_alice") then
                local container = parent.replica ~= nil and parent.replica.container or nil
                if forceslot ~= nil then
                    if not MiniAlice.IsSlotAccessible(container, forceslot) then
                        return nil
                    end
                else
                    forceslot = FindClientMiniAliceSlot(container, item)
                    if forceslot == nil then
                        return nil
                    end
                end
            end
            return old_ReceiveItem(self, item, count, forceslot, ...)
        end
    end)
end

local PROTOCOL_BINDER_SLOT_SPACING = 80

local function MakeProtocolBinderSlotPositions(count)
    local slots = {}
    local spacing = PROTOCOL_BINDER_SLOT_SPACING
    local start = -spacing * (count - 1) * 0.5
    for i = 1, count do
        slots[i] = Vector3(0, -start - spacing * (i - 1), 0)
    end
    return slots
end

-- The original Alice bar renders a 72-unit tile on an 82-unit pitch in inventory coordinates.
local MINI_ALICE_SLOT_SIZE = 72
local MINI_ALICE_SLOT_SPACING = MINI_ALICE_SLOT_SIZE + 10
local MINI_ALICE_PAGE_WIDTH = MiniAlice.SLOTS_PER_PAGE * MINI_ALICE_SLOT_SPACING
local MINI_ALICE_SLOT_POSITIONS = {}
for column = 1, MiniAlice.SLOTS_PER_PAGE do
    MINI_ALICE_SLOT_POSITIONS[column] = Vector3(
        (column - (MiniAlice.SLOTS_PER_PAGE + 1) * .5) * MINI_ALICE_SLOT_SPACING, 0, 0)
end

local function MakeMiniAliceAllSlotPositions(max_pages)
    local positions = {}
    for _ = 1, max_pages do
        for i = 1, #MINI_ALICE_SLOT_POSITIONS do
            positions[#positions + 1] = MINI_ALICE_SLOT_POSITIONS[i]
        end
    end
    return positions
end

local MINI_ALICE_UI_OFFSET = Vector3(0, 100, 0)
local MINI_ALICE_PAGE_TWEEN_TIME = 0.1
local MINI_ALICE_PAGE_TWEEN_DISTANCE = MINI_ALICE_PAGE_WIDTH + 44
local MINI_ALICE_PAGE_ROW_SPACING = MINI_ALICE_SLOT_SPACING
local MINI_ALICE_PAGE_ARROW_X = MINI_ALICE_PAGE_WIDTH * .5 + 38
local MINI_ALICE_TOOLBAR_ATLAS = "images/hud/kei_alice_toolbar.xml"

local function GetProtocolSlotPosition(container, doer)
    local controls = doer ~= nil and doer.HUD ~= nil and doer.HUD.controls or nil
    local sidebar = controls ~= nil and controls.kei_protocol_sidebar or nil
    return sidebar ~= nil and sidebar:GetContainerPosition(container) or nil
end

-- 不使用 wx78_inventorycontainer 的备份体定位逻辑。
containers.params.kei_protocol_container.widget.posfn = GetProtocolSlotPosition

local function GetContainerOwner(container)
    local inventoryitem = container ~= nil
        and container.inst ~= nil
        and container.inst.components ~= nil
        and container.inst.components.inventoryitem
        or nil
    return inventoryitem ~= nil and inventoryitem.owner or nil
end

local function HasMainInventoryStack(inventory, item)
    if inventory == nil or item == nil then
        return false
    end

    for slot = 1, inventory.maxslots do
        local stored = inventory:GetItemInSlot(slot)
        if stored ~= nil
            and stored.components.stackable ~= nil
            and not stored.components.stackable:IsFull()
            and stored.components.stackable:CanStackWith(item)
            and inventory:CanTakeItemInSlot(item, slot)
        then
            return true
        end
    end

    return false
end

local function HasMainInventoryEmptySlot(inventory, item)
    if inventory == nil or item == nil then
        return false
    end

    for slot = 1, inventory.maxslots do
        if inventory:GetItemInSlot(slot) == nil
            and inventory:CanTakeItemInSlot(item, slot)
        then
            return true
        end
    end

    return false
end

local function HasContainerStack(container, item)
    if container == nil or item == nil or not container:AcceptsStacks() then
        return false
    end

    for slot = 1, container:GetNumSlots() do
        local stored = container:GetItemInSlot(slot)
        if stored ~= nil
            and stored.components.stackable ~= nil
            and not stored.components.stackable:IsFull()
            and stored.components.stackable:CanStackWith(item)
            and container:CanTakeItemInSlot(item, slot)
        then
            return true
        end
    end

    return false
end

local function HasContainerRoom(container, item)
    if container == nil then
        return false
    end

    for slot = 1, container:GetNumSlots() do
        local stored = container:GetItemInSlot(slot)
        if stored == nil and container:CanTakeItemInSlot(item, slot) then
            return true
        end
    end

    return false
end

local function ShouldPrioritizeMiniAlice(container, item)
    local owner = GetContainerOwner(container)
    local inventory = owner ~= nil and owner.components ~= nil and owner.components.inventory or nil
    local has_stack = HasContainerStack(container, item)
    local has_empty_slot = HasContainerRoom(container, item)
    if inventory == nil
        or not container:IsOpenedBy(owner)
        or (not has_stack and not has_empty_slot)
    then
        return false
    end

    -- GetNextAvailableSlot checks the main inventory before specialized
    -- containers.  Alice only needs to be marked as prioritized when it has
    -- a stack that should win over an empty main-inventory slot, or when the
    -- main inventory has no suitable stack/empty slot left.
    if HasMainInventoryStack(inventory, item) then
        return false
    end

    if has_stack then
        return true
    end

    if HasMainInventoryEmptySlot(inventory, item) then
        return false
    end

    local overflow = inventory:GetOverflowContainer()
    return not HasContainerStack(overflow, item)
end

containers.params.kei_mini_alice_box = {
    widget = {
        slotpos = MakeMiniAliceAllSlotPositions(MiniAlice.HARD_MAX_PAGES),
        bgatlas = "images/inventoryimages/transparent_slot.xml",
        bgimage = "transparent_slot.tex",
        pos = MINI_ALICE_UI_OFFSET,
        side_align_tip = 160,
    },
    type = "inv",
    openlimit = 1,
    acceptsstacks = true,
}

function containers.params.kei_mini_alice_box.itemtestfn(container, item, slot)
    return item ~= nil and MiniAlice.IsSlotAccessible(container, slot)
end

containers.params.kei_mini_alice_box.priorityfn = ShouldPrioritizeMiniAlice

-- 服务端使用 WidgetSetup("kei_mini_alice_box")，客户端 replica 则按
-- prefab 名 kei_mini_alice 自动查找 widget。保留两个名字，避免客户端
-- 打开时 GetWidget() 返回 nil。
containers.params.kei_mini_alice = containers.params.kei_mini_alice_box

local protocol_binder_slots = TUNING.KEI_PROTOCOL_SLOT_HARD_MAX or 7
local protocol_binder_span = PROTOCOL_BINDER_SLOT_SPACING * math.max(protocol_binder_slots - 1, 0)
local PROTOCOL_BINDER_BUTTON_COOLDOWN = 0.5

local function RefreshProtocolBinderButton(inst)
    if inst ~= nil and ThePlayer ~= nil then
        inst:PushEvent("itemget", {})
    end
end

local function IsProtocolBinderButtonCoolingDown(inst)
    return inst ~= nil
        and inst._kei_protocol_binder_button_ready_time ~= nil
        and GetTime() < inst._kei_protocol_binder_button_ready_time
end

local function StartProtocolBinderButtonCooldown(inst)
    if inst == nil or IsProtocolBinderButtonCoolingDown(inst) then
        return false
    end

    inst._kei_protocol_binder_button_ready_time = GetTime() + PROTOCOL_BINDER_BUTTON_COOLDOWN
    RefreshProtocolBinderButton(inst)

    if inst._kei_protocol_binder_button_task ~= nil then
        inst._kei_protocol_binder_button_task:Cancel()
    end
    inst._kei_protocol_binder_button_task = inst:DoTaskInTime(PROTOCOL_BINDER_BUTTON_COOLDOWN, function()
        inst._kei_protocol_binder_button_ready_time = nil
        inst._kei_protocol_binder_button_task = nil
        RefreshProtocolBinderButton(inst)
    end)

    return true
end

containers.params.kei_protocol_binder = {
    widget = {
        slotpos = MakeProtocolBinderSlotPositions(protocol_binder_slots),
        bgatlas = "images/inventoryimages/transparent_slot.xml",
        bgimage = "transparent_slot.tex",
        pos = Vector3(-450, 35, 0),
        side_align_tip = 72,
        buttoninfo = {
            text = "交换",
            position = Vector3(0, -protocol_binder_span * .5 - 63, 0),
        },
    },
    type = "kei_protocol_binder",
    openlimit = 1,
    acceptsstacks = false,
}

function containers.params.kei_protocol_binder.itemtestfn(container, item, slot)
    return item ~= nil and item:HasTag("kei_protocol_cd")
end

function containers.params.kei_protocol_binder.widget.buttoninfo.fn(inst, doer)
    if not StartProtocolBinderButtonCooldown(inst) then
        return
    end

    if inst.SwapWithProtocolSlots ~= nil then
        inst:SwapWithProtocolSlots(doer)
    elseif inst.replica.container ~= nil then
        SendRPCToServer(RPC.DoWidgetButtonAction, nil, inst, nil)
    end
end

function containers.params.kei_protocol_binder.widget.buttoninfo.validfn(inst)
    return inst ~= nil
        and inst.replica.container ~= nil
        and not IsProtocolBinderButtonCoolingDown(inst)
end

if not TheNet:IsDedicated() then
    local Skin = require("widgets/kei_container_frame")
    local Image = require("widgets/image")
    local ImageButton = require("widgets/imagebutton")
    local Widget = require("widgets/widget")
    local ClientSettings = require("kei/client_settings")

    local function IsMiniAliceWidgetContainer(container)
        return container ~= nil and container:HasTag("kei_mini_alice")
    end

    local function SyncMiniAliceVisibility(widget, inventoryshown)
        if not inventoryshown and widget.shown then
            widget._kei_hidden_with_inventory = true
            widget:Hide()
        elseif inventoryshown and widget._kei_hidden_with_inventory then
            widget._kei_hidden_with_inventory = nil
            widget:Show()
        end
    end

    -- An auto-opened container can precede the first inventory rebuild. PlayerHud
    -- parents it to the screen centre in that case, with a different inherited scale.
    local function AlignMiniAlice(widget, controls)
        local inventory = controls.inv
        local row = inventory and inventory.toprow_inv
        local anchor = row or (inventory and inventory.root)
        if anchor ~= nil then
            if widget:GetParent() ~= anchor then
                anchor:AddChild(widget)
                widget:MoveToBack()
            end
            widget:SetPosition(MINI_ALICE_UI_OFFSET)
        end
        widget:CancelScaleTo()
        widget:SetScale(1)
        SyncMiniAliceVisibility(widget, row ~= nil and controls.craftingandinventoryshown)
    end

    -- Mini Alice stays open while the inventory is hidden. Hide its floating panel with the inventory.
    AddClassPostConstruct("widgets/controls", function(controls)
        local function SyncOpenAlice()
            for container, widget in pairs(controls.containers) do
                if IsMiniAliceWidgetContainer(container) then
                    AlignMiniAlice(widget, controls)
                end
            end
        end
        local show, hide = controls.ShowCraftingAndInventory, controls.HideCraftingAndInventory
        function controls:ShowCraftingAndInventory(...)
            show(self, ...)
            SyncOpenAlice()
        end
        function controls:HideCraftingAndInventory(...)
            hide(self, ...)
            SyncOpenAlice()
        end
    end)

    local function IsProtocolWidgetContainer(container)
        return container ~= nil and container:HasTag("kei_protocol_slot")
    end

    local function IsProtocolBinderWidgetContainer(container)
        return container ~= nil and container:HasTag("kei_protocol_binder")
    end

    local function HideMiniAliceSlots(widget)
        for _, slot in ipairs(widget.inv or {}) do
            if slot.CancelMoveTo ~= nil then
                slot:CancelMoveTo()
            end
            slot:Hide()
        end
    end

    local function InstallMiniAliceSlotClip(widget)
        if widget._kei_mini_alice_slot_clip ~= nil then
            return
        end

        local clip = widget:AddChild(Widget("MiniAliceSlotClip"))
        -- 随每页列数扩展裁剪区，保留原先边框内侧的留白。
        -- 纵向留出足够空间，只裁剪翻页时左右越界的格子。
        local clip_width = MINI_ALICE_PAGE_WIDTH + 8
        clip:SetScissor(
            -clip_width * .5 - 2,
            -60,
            clip_width,
            MINI_ALICE_PAGE_ROW_SPACING * MiniAlice.GetMaxPages() + 120
        )

        for _, slot in ipairs(widget.inv or {}) do
            local position = slot:GetPosition()
            clip:AddChild(slot)
            slot:SetPosition(position)
        end

        widget._kei_mini_alice_slot_clip = clip
    end

    local function UpdateMiniAlicePageButtons(widget, page, unlocked_pages)
        local display_mode = MiniAlice.GetDisplayMode()
        local transition = widget._kei_mini_alice_page_transition == true
        local visible_page_limit = display_mode == MiniAlice.DISPLAY_MODE_FUSED
            and MiniAlice.GetFusionPages()
            or 1
        local has_multiple_pages = unlocked_pages > visible_page_limit

        if display_mode == MiniAlice.DISPLAY_MODE_EXPANDED then
            if widget._kei_mini_alice_previous_button ~= nil then
                widget._kei_mini_alice_previous_button:Disable()
                widget._kei_mini_alice_previous_button:Hide()
            end
            if widget._kei_mini_alice_next_button ~= nil then
                widget._kei_mini_alice_next_button:Disable()
                widget._kei_mini_alice_next_button:Hide()
            end
            return
        end

        if widget._kei_mini_alice_previous_button ~= nil then
            if not MiniAlice.HasLeftArrow() then
                widget._kei_mini_alice_previous_button:Disable()
                widget._kei_mini_alice_previous_button:Hide()
            elseif not transition and (page > 1 or (MiniAlice.IsArrowLooping() and has_multiple_pages)) then
                widget._kei_mini_alice_previous_button:Show()
                widget._kei_mini_alice_previous_button:Enable()
            else
                widget._kei_mini_alice_previous_button:Show()
                widget._kei_mini_alice_previous_button:Disable()
            end
        end
        if widget._kei_mini_alice_next_button ~= nil then
            if not MiniAlice.HasRightArrow() then
                widget._kei_mini_alice_next_button:Disable()
                widget._kei_mini_alice_next_button:Hide()
            elseif not transition and (page < unlocked_pages or (MiniAlice.IsArrowLooping() and has_multiple_pages)) then
                widget._kei_mini_alice_next_button:Show()
                widget._kei_mini_alice_next_button:Enable()
            else
                widget._kei_mini_alice_next_button:Show()
                widget._kei_mini_alice_next_button:Disable()
            end
        end
    end

    local function UpdateMiniAliceFrame(widget, visible_pages)
        local top = (visible_pages - 1) * MINI_ALICE_PAGE_ROW_SPACING + 44
        widget._kei_frame:SetBounds(MINI_ALICE_PAGE_WIDTH + 18, -44, top)
        widget._kei_mini_alice_toolbar:SetPosition(0, top)
    end

    local function ShowMiniAlicePage(widget, page, owner)
        local unlocked_pages = MiniAlice.GetUnlockedPages(owner)
        page = math.clamp(page or 1, 1, unlocked_pages)
        local display_mode = MiniAlice.GetDisplayMode()
        if display_mode == MiniAlice.DISPLAY_MODE_FUSED then
            page = MiniAlice.GetFusionPageStart(page, unlocked_pages, MiniAlice.GetFusionPages())
        end

        if widget._kei_mini_alice_page_transition_task ~= nil then
            widget._kei_mini_alice_page_transition_task:Cancel()
            widget._kei_mini_alice_page_transition_task = nil
        end
        widget._kei_mini_alice_page_transition = false
        HideMiniAliceSlots(widget)

        local first_page = display_mode == MiniAlice.DISPLAY_MODE_EXPANDED and 1 or page
        local visible_pages = display_mode == MiniAlice.DISPLAY_MODE_EXPANDED
            and unlocked_pages
            or (display_mode == MiniAlice.DISPLAY_MODE_FUSED
                and math.min(MiniAlice.GetFusionPages(), unlocked_pages - first_page + 1)
                or 1)
        local last_page = math.min(first_page + visible_pages - 1, unlocked_pages)

        for visible_page = first_page, last_page do
            local row = visible_page - first_page
            local first_slot = (visible_page - 1) * MiniAlice.SLOTS_PER_PAGE + 1
            local last_slot = first_slot + MiniAlice.SLOTS_PER_PAGE - 1
            for slot_index = first_slot, last_slot do
                if widget.inv[slot_index] ~= nil then
                    local base_position = MINI_ALICE_SLOT_POSITIONS[slot_index - first_slot + 1]
                    local position = Vector3(
                        base_position.x,
                        base_position.y + row * MINI_ALICE_PAGE_ROW_SPACING,
                        0
                    )
                    widget.inv[slot_index]:SetPosition(position)
                    widget.inv[slot_index]:Show()
                end
            end
        end

        widget._kei_mini_alice_page = page
        widget._kei_mini_alice_unlocked_pages = unlocked_pages
        widget._kei_mini_alice_visible_pages = last_page - first_page + 1
        if widget.container ~= nil then
            widget.container._kei_mini_alice_page = page
        end
        UpdateMiniAliceFrame(widget, widget._kei_mini_alice_visible_pages)
        UpdateMiniAlicePageButtons(widget, page, unlocked_pages)
    end

    local function AnimateMiniAlicePage(widget, page, owner)
        if widget._kei_mini_alice_page_transition then
            return
        end

        local current_page = widget._kei_mini_alice_page or 1
        local unlocked_pages = MiniAlice.GetUnlockedPages(owner)
        page = math.clamp(page or current_page, 1, unlocked_pages)
        local display_mode = MiniAlice.GetDisplayMode()

        if display_mode == MiniAlice.DISPLAY_MODE_EXPANDED then
            ShowMiniAlicePage(widget, page, owner)
            return
        elseif display_mode == MiniAlice.DISPLAY_MODE_FUSED then
            local fusion_pages = MiniAlice.GetFusionPages()
            current_page = MiniAlice.GetFusionPageStart(current_page, unlocked_pages, fusion_pages)
            page = MiniAlice.GetFusionPageStart(page, unlocked_pages, fusion_pages)
        end

        if page == current_page then
            UpdateMiniAlicePageButtons(widget, current_page, unlocked_pages)
            return
        end

        local direction = page > current_page and 1 or -1
        local offset = Vector3(direction * MINI_ALICE_PAGE_TWEEN_DISTANCE, 0, 0)
        local visible_pages = display_mode == MiniAlice.DISPLAY_MODE_FUSED
            and MiniAlice.GetFusionPages()
            or 1

        widget._kei_mini_alice_page_transition = true
        UpdateMiniAlicePageButtons(widget, current_page, unlocked_pages)

        for row = 0, visible_pages - 1 do
            local position_page = current_page + row
            local new_position_page = page + row
            local position_y = row * MINI_ALICE_PAGE_ROW_SPACING

            if position_page <= unlocked_pages then
                local old_first_slot = (position_page - 1) * MiniAlice.SLOTS_PER_PAGE + 1
                for i = 1, MiniAlice.SLOTS_PER_PAGE do
                    local old_slot = widget.inv[old_first_slot + i - 1]
                    if old_slot ~= nil then
                        local base_position = MINI_ALICE_SLOT_POSITIONS[i]
                        local position = Vector3(base_position.x, position_y, 0)
                        old_slot:SetPosition(position)
                        old_slot:Show()
                        old_slot:MoveTo(position, position - offset, MINI_ALICE_PAGE_TWEEN_TIME)
                    end
                end
            end

            if new_position_page <= unlocked_pages then
                local new_first_slot = (new_position_page - 1) * MiniAlice.SLOTS_PER_PAGE + 1
                for i = 1, MiniAlice.SLOTS_PER_PAGE do
                    local new_slot = widget.inv[new_first_slot + i - 1]
                    if new_slot ~= nil then
                        local base_position = MINI_ALICE_SLOT_POSITIONS[i]
                        local position = Vector3(base_position.x, position_y, 0)
                        local start_position = position + offset
                        new_slot:SetPosition(start_position)
                        new_slot:Show()
                        new_slot:MoveTo(start_position, position, MINI_ALICE_PAGE_TWEEN_TIME)
                    end
                end
            end
        end

        widget._kei_mini_alice_page_transition_task = widget.inst:DoTaskInTime(
            MINI_ALICE_PAGE_TWEEN_TIME,
            function()
                widget._kei_mini_alice_page_transition_task = nil
                widget._kei_mini_alice_page_transition = false
                ShowMiniAlicePage(widget, page, owner)
            end
        )
    end

    local function InstallMiniAlicePageControls(widget, owner)
        if widget._kei_mini_alice_controls ~= nil then
            ShowMiniAlicePage(widget, widget._kei_mini_alice_page, owner)
            return
        end

        local previous_button = widget:AddChild(Skin.Button("prev"))
        previous_button:SetPosition(Vector3(-MINI_ALICE_PAGE_ARROW_X, 0, 0))
        previous_button:SetOnClick(function()
            local page = widget._kei_mini_alice_page or 1
            local page_count = MiniAlice.GetUnlockedPages(owner)
            local target = MiniAlice.GetDisplayMode() == MiniAlice.DISPLAY_MODE_FUSED
                and MiniAlice.GetPreviousFusionPage(page, page_count, MiniAlice.GetFusionPages())
                or MiniAlice.GetPreviousPage(page, page_count)
            AnimateMiniAlicePage(widget, target, owner)
        end)

        local next_button = widget:AddChild(Skin.Button("next"))
        next_button:SetPosition(Vector3(MINI_ALICE_PAGE_ARROW_X, 0, 0))
        next_button:SetOnClick(function()
            local page = widget._kei_mini_alice_page or 1
            local page_count = MiniAlice.GetUnlockedPages(owner)
            local target = MiniAlice.GetDisplayMode() == MiniAlice.DISPLAY_MODE_FUSED
                and MiniAlice.GetNextFusionPage(page, page_count, MiniAlice.GetFusionPages())
                or MiniAlice.GetNextPage(page, page_count)
            AnimateMiniAlicePage(widget, target, owner)
        end)

        widget._kei_mini_alice_controls = true
        widget._kei_mini_alice_previous_button = previous_button
        widget._kei_mini_alice_next_button = next_button
        widget._kei_mini_alice_page_owner = owner
        widget._kei_mini_alice_client_settings_listener = ClientSettings:Subscribe(function()
            if widget._kei_mini_alice_controls then
                ShowMiniAlicePage(widget, widget._kei_mini_alice_page or 1, owner)
            end
        end)

        if owner ~= nil then
            widget._kei_mini_alice_slots_dirty_fn = function()
                ShowMiniAlicePage(widget, widget._kei_mini_alice_page, owner)
            end
            owner:ListenForEvent("kei_protocol_slots_dirty", widget._kei_mini_alice_slots_dirty_fn)
            widget._kei_mini_alice_pages_dirty_fn = function()
                local page = widget._kei_mini_alice_page or 1
                local pages = MiniAlice.GetUnlockedPages(owner)
                if page > pages then
                    page = pages
                end
                ShowMiniAlicePage(widget, page, owner)
            end
            owner:ListenForEvent("kei_mini_alice_pages_dirty", widget._kei_mini_alice_pages_dirty_fn)
        end

        local container = widget.container
        local stored_page = container ~= nil
            and tonumber(container._kei_mini_alice_page)
            or nil
        local unlocked_pages = MiniAlice.GetUnlockedPages(owner)
        if stored_page == nil
            or stored_page < 1
            or stored_page > unlocked_pages
        then
            stored_page = 1
        end
        ShowMiniAlicePage(widget, stored_page, owner)
    end

    local function InstallMiniAliceActionButtons(widget)
        local toolbar = widget:AddChild(Widget("MiniAliceToolbar"))
        toolbar:MoveToBack()
        widget._kei_frame:MoveToBack()
        widget._kei_mini_alice_toolbar = toolbar

        -- The housing overlaps the top cap by 14 units. Buttons and their sockets
        -- share this origin and render at the atlas's native aspect ratio.
        local housing = toolbar:AddChild(Image(MINI_ALICE_TOOLBAR_ATLAS, "housing.tex"))
        housing:SetPosition(0, 21)
        housing:SetClickable(false)
        local function MakeActionButton(tooltip, action, x)
            local button = toolbar:AddChild(ImageButton(MINI_ALICE_TOOLBAR_ATLAS,
                action .. "_normal.tex", action .. "_hover.tex", action .. "_off.tex",
                action .. "_down.tex", nil, { 1, 1 }, { 0, 0 }))
            button.scale_on_focus = false
            button.move_on_click = false
            button:SetPosition(x, 24)
            button:SetHoverText(tooltip, { offset_y = 42 })
            button:SetOnClick(function()
                local rpc = MOD_RPC ~= nil and MOD_RPC["TendouKei"] or nil
                if ThePlayer ~= nil
                    and widget.container ~= nil
                    and widget.container:HasTag("kei_mini_alice")
                    and rpc ~= nil
                    and rpc.MiniAliceAction ~= nil
                then
                    SendModRPCToServer(rpc.MiniAliceAction, action)
                end
            end)
            return button
        end

        widget._kei_mini_alice_action_buttons = {
            takeout = MakeActionButton("取出", "takeout", -97),
            store = MakeActionButton("存入", "store", 0),
            sort = MakeActionButton("整理", "sort", 97),
        }
    end

    -- Put the stack count beside the item. Use ItemTile's quantity callback
    -- so split-stack previews and server updates have the same presentation.
    local function SetUpBatterySlot(slot, label, x, y, font)
        slot.bgimage:SetSize(64, 64)
        local count = label:AddChild(require("widgets/text")(font, 27, "", { .91, .87, .74, 1 }))
        count:SetPosition(0, -32)
        count:SetClickable(false)
        local function ShowCount(tile, amount)
            label:SetPosition(x, y + 15)
            count:SetString("×" .. tostring(amount))
            count:Show()
            return true
        end
        local function SetCell(_, tile)
            local stack = tile and tile.item and tile.item.replica.stackable
            if stack then
                tile:SetOnQuantityChangedFn(ShowCount)
                tile:SetQuantity(stack:StackSize())
            else
                count:Hide()
                label:SetPosition(x, y)
            end
        end
        slot:SetOnTileChangedFn(SetCell)
        SetCell(slot, slot.tile)
    end

    -- Fit the 67-unit freshness meter inside the 56-unit inset. The silhouette
    -- and the original item icon share a scale, independent of the hit area.
    local INPUT_TILE_SCALE = 56 / 67
    local function SetUpTraySlot(slot, texture, atlas)
        slot.bgimage:SetSize(64, 64)
        local hint
        if texture then
            slot:SetBGImage2(atlas or GetInventoryItemAtlas(texture), texture, { 0, 0, 0, .56 })
            hint = slot.bgimage2
            -- Custom inventory atlases include high-resolution disk artwork.
            if atlas then hint:SetSize(63, 63) end
            hint:SetScale(INPUT_TILE_SCALE)
            hint:SetClickable(false)
        end
        local function UpdateTile(tile)
            if tile then
                if hint then hint:Hide() end
                if atlas and tile.image then tile.image:SetSize(63, 63) end
                tile:SetBaseScale(INPUT_TILE_SCALE)
            elseif hint then
                hint:Show()
            end
        end
        local previous = slot.ontilechangedfn
        slot:SetOnTileChangedFn(function(self, tile)
            if previous then previous(self, tile) end
            UpdateTile(tile)
        end)
        UpdateTile(slot.tile)
    end

    -- The single output slot clears the rack at every zoom. Its upper rim
    -- is 671 source pixels above the pivot at an animation scale of .33.
    local STAR_TRAY = { roof = Vector3(0, -414, 0), plate_width = 128, plate_height = 128 }
    local MINER_TRAY = { roof = Vector3(0, -222, 0), plate_width = 128, plate_height = 128 }
    local OIL_WELL_TRAY = { roof = Vector3(0, -320, 0), plate_width = 128, plate_height = 128 }
    local PETROL_TRAY = { roof = Vector3(0, -280, 0), plate_width = 128, plate_height = 128 }
    local NUCLEAR_TRAY = { roof = Vector3(0, -560, 0), plate_width = 128, plate_height = 128 }

    -- Project the roof like FollowText, then convert screen pixels to the
    -- container parent's units. The panel itself stays at the player's HUD scale.
    local function FollowMachineTray(widget, container, plate)
        -- 阻止能力勋章“所有容器可拖拽”为跟随建筑的面板挂载拖拽与提示。
        widget.candrag = true
        local tracker = widget:AddChild(Widget("MachineTrayAnchor"))
        function tracker:OnUpdate()
            local parent = widget:GetParent()
            if not parent or not widget.isopen or not container:IsValid() then return end
            local x, y = TheSim:GetScreenPos(container.AnimState:GetSymbolPosition("", plate.roof:Get()))
            local width, height = TheSim:GetScreenSize()
            local origin, scale = parent:GetWorldPosition(), parent:GetScale()
            if scale.x <= 0 or scale.y <= 0 then return end
            local sx, sy = widget:GetLooseScale()
            local half_w = plate.plate_width * sx * scale.x * .5
            local half_h = plate.plate_height * sy * scale.y * .5
            if plate.anchor_side then
                -- Align the near edge with the world anchor, flipping at the screen edge.
                local center = TheSim:GetScreenPos(container.Transform:GetWorldPosition())
                local offset = math.abs(x - center) + half_w
                local left = center > width * .5 and center + offset + half_w + 6 > width
                x = center + (left and -offset or offset)
            end
            x = math.max(half_w + 6, math.min(width - half_w - 6, x))
            y = math.max(half_h + 6, math.min(height - half_h - 6, y + half_h + 6))
            widget:SetPosition((x - origin.x) / scale.x, (y - origin.y) / scale.y)
        end
        tracker:OnUpdate()
        tracker:StartUpdating()
        widget._kei_machine_anchor = tracker
    end

    AddClassPostConstruct("widgets/containerwidget", function(self)
        local old_Open = self.Open
        local old_Close = self.Close

        local function GetMiniAliceWidget(container)
            local replica = container ~= nil and container.replica ~= nil
                and container.replica.container or nil
            if replica == nil then
                return nil
            end

            local widget = replica:GetWidget()
            if widget == nil then
                -- 兼容部分客户端/其他模组改变 replica 初始化顺序的情况。
                -- 显式传入服务端使用的配置名，避免按 prefab 名查找失败。
                containers.widgetsetup(replica, "kei_mini_alice_box")
                widget = replica:GetWidget()
            end
            return widget
        end

        self.Open = function(widget, container, doer, ...)
            if IsMiniAliceWidgetContainer(container)
                and GetMiniAliceWidget(container) == nil
            then
                -- 不把空 widget 传入原版 ContainerWidget.Open，避免与
                -- Legion/Medal 等同样包装 Open 的模组叠加时客户端崩溃。
                return
            end

            old_Open(widget, container, doer, ...)
            if BatterySlots.devices[container.prefab] then
                -- Prevent the client from predicting partial withdrawals from the locked stack.
                local input = widget.inv[1]
                local deposit = input.Click
                local function reject()
                    TheFocalPoint.SoundEmitter:PlaySound("dontstarve/HUD/click_negative")
                end
                input.Click = function(slot, ...)
                    if slot.owner.replica.inventory:GetActiveItem() ~= nil then return deposit(slot, ...) end
                    reject()
                end
                input.TradeItem = reject
                input.DropItem = reject
                input.UseItem = reject
            end
            local plate = MachineWidgets[container.prefab]
            if plate then
                widget.bgimage:SetSize(plate.plate_width, plate.plate_height)
                if not plate.labels then
                    for i, bg in ipairs(plate.slotbg) do
                        SetUpTraySlot(widget.inv[i], plate.silhouettes and plate.silhouettes[i], bg.icon_atlas)
                    end
                else
                    local Text = require("widgets/text")
                    local font = TheFrontEnd:GetGraphicsOptions():IsSmallTexturesMode() and FALLBACK_FONT_FULL or DEFAULTFONT
                    widget._kei_machine_labels = {}
                    for i, caption in ipairs(plate.labels) do
                        local is_battery = BatterySlots.devices[container.prefab] ~= nil
                        local label = widget.bgimage:AddChild(Text(font, is_battery and 31 or 27, caption, { 1, .95, .84, 1 }))
                        if is_battery then
                            SetUpBatterySlot(widget.inv[i], label, plate.label_x, plate.slotpos[i].y, font)
                        else
                            label:SetPosition(plate.label_x, plate.slotpos[i].y)
                        end
                        label:SetClickable(false)
                        widget._kei_machine_labels[i] = label
                    end
                end
                if plate.roof then
                    FollowMachineTray(widget, container, plate)
                end
            elseif container.prefab == "kei_star_forge" then
                FollowMachineTray(widget, container, STAR_TRAY)
            elseif container.prefab == "kei_data_miner" then
                FollowMachineTray(widget, container, MINER_TRAY)
            elseif container.prefab == "kei_oil_well" then
                FollowMachineTray(widget, container, OIL_WELL_TRAY)
            elseif container.prefab == "kei_generator_petrol" then
                FollowMachineTray(widget, container, PETROL_TRAY)
            elseif container.prefab == "kei_generator_nuclear" then
                FollowMachineTray(widget, container, NUCLEAR_TRAY)
            elseif container.prefab == "kei_plant_projector" then
                ProjectionPanel.Open(widget, container)
                FollowMachineTray(widget, container, ProjectionPanel.params.widget)
            end
            if IsProtocolWidgetContainer(container) then
                -- 协议槽由 KeiProtocolSidebar 统一排版，禁止外部容器拖拽接管。
                widget.candrag = true
                Skin.SetProtocolSlotTexture(widget.inv[1].bgimage, "unlocked")
                local owner = doer or widget.owner
                local controls = owner ~= nil and owner.HUD ~= nil and owner.HUD.controls or nil
                if controls ~= nil and controls.kei_protocol_sidebar ~= nil then
                    controls.kei_protocol_sidebar:AttachContainerWidget(widget, container)
                else
                    widget:Hide()
                end
            end
            if IsMiniAliceWidgetContainer(container) then
                -- 娇小爱丽丝锚定在物品栏上方，禁止能力勋章容器拖拽并防止旧缓存坐标覆盖。
                widget.candrag = true
                for _, slot in ipairs(widget.inv) do
                    slot.bgimage:SetTexture("images/inventoryimages/kei_alice_slot.xml", "kei_alice_slot.tex")
                    slot.bgimage:SetSize(MINI_ALICE_SLOT_SIZE, MINI_ALICE_SLOT_SIZE)
                end
                InstallMiniAliceSlotClip(widget)
                widget._kei_frame = widget:AddChild(Skin("alice"))
                widget._kei_frame:MoveToBack()
                InstallMiniAliceActionButtons(widget)
                InstallMiniAlicePageControls(widget, doer or widget.owner)
                local owner = doer or widget.owner
                if owner ~= nil and owner.HUD ~= nil then
                    widget._kei_mini_alice_hud = owner.HUD.inst
                    widget._kei_align_mini_alice = function() AlignMiniAlice(widget, owner.HUD.controls) end
                    widget.inst:ListenForEvent("kei_inventory_row_ready", widget._kei_align_mini_alice, widget._kei_mini_alice_hud)
                    widget._kei_align_mini_alice()
                    if widget._kei_align_mini_alice_task ~= nil then
                        widget._kei_align_mini_alice_task:Cancel()
                    end
                    widget._kei_align_mini_alice_task = widget.inst:DoTaskInTime(0, function()
                        widget._kei_align_mini_alice_task = nil
                        if widget.isopen and widget._kei_align_mini_alice ~= nil then
                            widget._kei_align_mini_alice()
                        end
                    end)
                end
            elseif IsProtocolBinderWidgetContainer(container) then
                for _, slot in ipairs(widget.inv) do Skin.StyleSlot(slot, "protocol") end
                widget._kei_frame = widget:AddChild(Skin("rail"))
                widget._kei_frame:MoveToBack()
                widget._kei_frame:SetBounds(106, -protocol_binder_span * .5 - 91, protocol_binder_span * .5 + 44)
                Skin.SetButton(widget.button, "swap")
                widget.button:SetText("")
                widget.button:SetHoverText("交换协议")
            end
        end

        self.Close = function(widget, ...)
            if widget._kei_machine_anchor then
                widget._kei_machine_anchor:Kill()
                widget._kei_machine_anchor = nil
            end
            if widget._kei_machine_labels then
                for _, label in ipairs(widget._kei_machine_labels) do label:Kill() end
                widget._kei_machine_labels = nil
            end
            if IsProtocolWidgetContainer(widget.container) then
                local controls = widget.owner ~= nil and widget.owner.HUD ~= nil and widget.owner.HUD.controls or nil
                local inventorybar = controls ~= nil and controls.inv or nil
                if inventorybar ~= nil and inventorybar.active_slot ~= nil and inventorybar.active_slot == widget.inv[1] then
                    inventorybar:SelectDefaultSlot()
                    inventorybar:UpdateCursor()
                end
                widget:Hide()
            end
            if widget._kei_align_mini_alice_task ~= nil then
                widget._kei_align_mini_alice_task:Cancel()
                widget._kei_align_mini_alice_task = nil
            end
            if widget._kei_align_mini_alice ~= nil then
                widget.inst:RemoveEventCallback("kei_inventory_row_ready", widget._kei_align_mini_alice, widget._kei_mini_alice_hud)
                widget._kei_align_mini_alice = nil
                widget._kei_mini_alice_hud = nil
            end

            if widget._kei_mini_alice_slots_dirty_fn ~= nil
                and widget._kei_mini_alice_page_owner ~= nil
            then
                widget._kei_mini_alice_page_owner:RemoveEventCallback(
                    "kei_protocol_slots_dirty",
                    widget._kei_mini_alice_slots_dirty_fn
                )
                widget._kei_mini_alice_slots_dirty_fn = nil
            end
            if widget._kei_mini_alice_pages_dirty_fn ~= nil
                and widget._kei_mini_alice_page_owner ~= nil
            then
                widget._kei_mini_alice_page_owner:RemoveEventCallback(
                    "kei_mini_alice_pages_dirty",
                    widget._kei_mini_alice_pages_dirty_fn
                )
                widget._kei_mini_alice_pages_dirty_fn = nil
            end
            widget._kei_mini_alice_page_owner = nil
            if widget._kei_mini_alice_client_settings_listener ~= nil then
                ClientSettings:Unsubscribe(widget._kei_mini_alice_client_settings_listener)
                widget._kei_mini_alice_client_settings_listener = nil
            end

            if widget._kei_mini_alice_page_transition_task ~= nil then
                widget._kei_mini_alice_page_transition_task:Cancel()
                widget._kei_mini_alice_page_transition_task = nil
            end
            widget._kei_mini_alice_page_transition = false

            local container = widget.container
            if IsMiniAliceWidgetContainer(container)
                and widget._kei_mini_alice_page ~= nil
            then
                container._kei_mini_alice_page = widget._kei_mini_alice_page
            end
            widget._kei_mini_alice_controls = nil
            widget._kei_mini_alice_page = nil
            widget._kei_mini_alice_unlocked_pages = nil
            widget._kei_mini_alice_visible_pages = nil
            if widget._kei_mini_alice_previous_button then widget._kei_mini_alice_previous_button:Kill() end
            if widget._kei_mini_alice_next_button then widget._kei_mini_alice_next_button:Kill() end
            widget._kei_mini_alice_previous_button = nil
            widget._kei_mini_alice_next_button = nil
            if widget._kei_mini_alice_toolbar then
                widget._kei_mini_alice_toolbar:Kill()
                widget._kei_mini_alice_toolbar = nil
                widget._kei_mini_alice_action_buttons = nil
            end
            local result = old_Close(widget, ...)
            if IsMiniAliceWidgetContainer(container)
                and widget._kei_mini_alice_slot_clip ~= nil
            then
                widget._kei_mini_alice_slot_clip:Kill()
                widget._kei_mini_alice_slot_clip = nil
            end
            if widget._kei_frame then
                widget._kei_frame:Kill()
                widget._kei_frame = nil
            end
            return result
        end
    end)
end
