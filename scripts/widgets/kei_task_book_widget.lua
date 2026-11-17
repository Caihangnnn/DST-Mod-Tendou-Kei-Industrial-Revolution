local ImageButton = require "widgets/imagebutton"
local Image = require "widgets/image"
local Widget = require "widgets/widget"
local Text = require "widgets/text"
local TextButton = require "widgets/textbutton"
local UIAnim = require "widgets/uianim"
local Spinner = require "widgets/spinner"
local TrueScrollArea = require "widgets/truescrollarea"
local TEMPLATES = require "widgets/redux/templates"
local PlayerAvatarPortrait = require "widgets/redux/playeravatarportrait"
local TaskBook = require "kei/task_book"
local ClientSettings = require "kei/client_settings"
local MiniAlice = require "kei/mini_alice"
local ProtocolContainers = require "kei/protocol_containers"
local MusicAPI = _G.TENDOU_KEI_MUSIC

local ATLAS = "images/quagmire_recipebook.xml"
local GRID_WIDTH = 390
local GRID_HEIGHT = 390
local PROTOCOL_DETAIL_TEXT_COLOUR = { .95, .95, .95, 1 }

local KEI_SKIN_OPTIONS = {
    { skin = "kei_none", name = "新生" },
    { skin = "kei_skin_decagrammaton", name = "十字神名" },
    { skin = "kei_skin_rulutieh", name = "露露缇耶" },
    { skin = "kei_skin_ema", name = "艾玛" },
    { skin = "kei_skin_whalemaid", name = "DS娘" },
}
local KEI_SKIN_INDEX = {
    kei_none = 1,
    kei_skin_decagrammaton = 2,
    kei_skin_rulutieh = 3,
    kei_skin_ema = 4,
    kei_skin_whalemaid = 5,
}
local KEI_PORTRAIT_FACINGS = {
    FACING_DOWN,
    FACING_RIGHT,
    FACING_UP,
}

local function CreateCompactMusicButton(parent, label, width, height)
    local button = parent:AddChild(ImageButton(
        ATLAS,
        "cookbook_known.tex",
        "cookbook_known.tex",
        "cookbook_known.tex",
        "cookbook_known.tex"
    ))
    button:ForceImageSize(width or 28, height or 24)
    button:SetText(label)
    button:SetFont(HEADERFONT)
    button:SetTextSize(16)
    button:SetTextColour(UICOLOURS.BROWN_DARK)
    button:SetTextFocusColour(UICOLOURS.GOLD)
    button.scale_on_focus = false
    button.move_on_click = false
    return button
end

local MUSIC_RULE_LABELS = {
    sequence = "顺序播放",
    random = "随机播放",
    loop = "循环播放",
}

local function GetOwnerSkinName(owner)
    if owner == nil or owner.userid == nil or TheNet == nil then
        return "kei_none"
    end

    local client_data = TheNet:GetClientTableForUser(owner.userid)
    local skin_name = client_data ~= nil and client_data.base_skin or nil
    return type(skin_name) == "string" and skin_name ~= "" and skin_name or "kei_none"
end

local function CreatePortraitArrow(parent, x, y, is_left, scale)
    local button = parent:AddChild(ImageButton(
        "images/ui.xml",
        is_left and "crafting_inventory_arrow_l_idle.tex" or "crafting_inventory_arrow_r_idle.tex",
        is_left and "crafting_inventory_arrow_l_hl.tex" or "crafting_inventory_arrow_r_hl.tex",
        is_left and "arrow_left_disabled.tex" or "arrow_right_disabled.tex",
        is_left and "crafting_inventory_arrow_l_hl.tex" or "crafting_inventory_arrow_r_hl.tex"
    ))
    button.scale_on_focus = false
    button:SetScale(scale or 1)
    button:SetPosition(x, y)
    return button
end

local function CreateAtlasBackground(parent, atlas, texture, width, height)
    local background = parent:AddChild(Image(atlas, texture))
    background:ScaleToSize(width, height)
    background:MoveToBack()
    return background
end

local function StyleTaskBookScrollbar(scroller, track_height)
    scroller.up_button:SetTextures(ATLAS, "quagmire_recipe_scroll_arrow_hover.tex")
    scroller.up_button:SetScale(.5)
    scroller.down_button:SetTextures(ATLAS, "quagmire_recipe_scroll_arrow_hover.tex")
    scroller.down_button:SetScale(-.5)
    scroller.scroll_bar_line:SetTexture(ATLAS, "quagmire_recipe_scroll_bar.tex")
    if track_height ~= nil then
        local track_width = scroller.scroll_bar_line:GetSize()
        local click_width = scroller.scroll_bar.image:GetScaledSize()
        scroller.scroll_bar_line:ScaleToSize(track_width * .8, track_height)
        scroller.scroll_bar.image:ScaleToSize(click_width, track_height)
    else
        scroller.scroll_bar_line:SetScale(.8)
    end
    scroller.position_marker:SetTextures(ATLAS, "quagmire_recipe_scroll_handle.tex")
    scroller.position_marker.image:SetTexture(ATLAS, "quagmire_recipe_scroll_handle.tex")
    scroller.position_marker:SetScale(.6)
end

-- AnimState cannot enumerate an animation bank. Try the common idle variants
-- in a random order and retain the first one with a valid visual boundary.
local IDLE_ANIM_FALLBACKS = {
    "idle_loop", "idle", "idle1", "idle2", "idle3", "idle4",
    "idle_creepy", "idle_happy", "idle_angry", "idle_scared", "idle_sad", "idle_pre",
}

local function ConfigureTaskAnimalBase(animal, data)
    if animal == nil or type(data) ~= "table" or data.build == nil or data.bank == nil then return nil end
    local success, animstate = pcall(function()
        local state = animal:GetAnimState()
        state:SetBuild(data.build)
        state:SetBank(data.bank)
        if data.facing ~= nil then
            animal:SetFacing(data.facing)
            state:MakeFacingDirty()
        end
        return state
    end)
    return success and animstate or nil
end

local function TryPlayTaskAnimal(animstate, anim)
    local success, valid = pcall(function()
        animstate:PlayAnimation(anim, true)
        return animstate:IsCurrentAnimation(anim)
    end)
    return success and valid
end

local function FitUIAnim(widget, animstate, max_width, max_height, center_x, center_y)
    local success, x1, y1, x2, y2 = pcall(function()
        widget:SetScale(1)
        return animstate:GetVisualBB()
    end)
    if not success or y2 == nil then return false end
    local width, height = x2 - x1, y2 - y1
    if width <= 0 or height <= 0 then return false end
    local scale = math.min(max_width / width, max_height / height)
    widget:SetScale(scale)
    -- AnimState's vertical bounding-box axis is opposite the UI axis.
    widget:SetPosition(center_x - (x1 + x2) * scale / 2, center_y + (y1 + y2) * scale / 2)
    return true
end

local function ShowTaskAnimal(animal, data, max_width, max_height, center_x, center_y)
    local animstate = ConfigureTaskAnimalBase(animal, data)
    if animstate == nil then
        if animal ~= nil then animal:Hide() end
        return false
    end

    local candidates, seen = {}, {}
    local function AddCandidate(anim)
        if type(anim) == "string" and anim ~= "" and not seen[anim] then
            seen[anim] = true
            table.insert(candidates, anim)
        end
    end
    AddCandidate(data.anim)
    for _, anim in ipairs(IDLE_ANIM_FALLBACKS) do AddCandidate(anim) end
    for index = #candidates, 2, -1 do
        local swap = math.random(index)
        candidates[index], candidates[swap] = candidates[swap], candidates[index]
    end
    for _, anim in ipairs(candidates) do
        if TryPlayTaskAnimal(animstate, anim)
            and FitUIAnim(animal, animstate, max_width, max_height, center_x, center_y) then
            animal:Show()
            return true
        end
    end
    animal:Hide()
    return false
end

local function GetSyncedProtocolVisual(owner, slot)
    local visual_var = owner ~= nil and owner._kei_protocol_slot_visuals ~= nil
        and owner._kei_protocol_slot_visuals[slot] or nil
    local value = visual_var ~= nil and visual_var:value() or ""
    local atlas, image = nil, nil
    if type(value) == "string" then
        atlas, image = value:match("^([^\t]+)\t(.+)$")
    end
    if atlas ~= nil then
        if image ~= nil and not image:match("%.tex$") then
            image = image .. ".tex"
        end
    end
    return atlas, image
end

local function GetInsertedProtocols(owner)
    local protocols = {}
    local slot_count = owner ~= nil and owner._kei_unlocked_protocol_slots ~= nil
        and owner._kei_unlocked_protocol_slots:value() or 0

    if owner == nil then
        return protocols
    end

    for slot = 1, math.min(slot_count, 7) do
        local atlas, image = GetSyncedProtocolVisual(owner, slot)
        local slot_container = ProtocolContainers.Get(owner, slot)
        local container = slot_container ~= nil and slot_container.replica ~= nil and slot_container.replica.container or nil
        local protocol = container ~= nil and container:GetItemInSlot(1) or nil
        local inventoryitem = protocol ~= nil and protocol.replica ~= nil and protocol.replica.inventoryitem or nil
        if atlas == nil and protocol ~= nil and protocol:IsValid() and inventoryitem ~= nil then
            atlas = inventoryitem:GetAtlas()
            image = inventoryitem:GetImage()
        end
        if atlas ~= nil and image ~= nil then
            table.insert(protocols, {
                slot = slot,
                atlas = atlas,
                image = image,
            })
        end
    end

    return protocols
end

local function GetProtocolSignature(protocols)
    local signature = {}
    for _, protocol in ipairs(protocols) do
        table.insert(signature, tostring(protocol.slot) .. ":" .. protocol.atlas .. ":" .. protocol.image)
    end
    return table.concat(signature, ",")
end

local function AddDetailPanel(parent)
    local decor = parent:AddChild(Image(ATLAS, "quagmire_recipe_menu_block.tex"))
    decor:ScaleToSize(360, 500)
    local left_corner = parent:AddChild(Image(ATLAS, "quagmire_recipe_corner_decoration.tex"))
    left_corner:ScaleToSize(100, 100)
    left_corner:SetPosition(-120, -190)
    local right_corner = parent:AddChild(Image(ATLAS, "quagmire_recipe_corner_decoration.tex"))
    right_corner:ScaleToSize(-100, 100)
    right_corner:SetPosition(120, -190)
end

local TASK_RARITY_COLOURS = {
    [1] = { 1, 1, 1, 1 },
    [2] = { .38, .65, 1, 1 },
    [3] = UICOLOURS.GOLD,
}

local CREATURE_MARK_DEFS = {
    {
        key = "encountered",
        label = "已遭遇",
        text_width = 45,
        atlas = "images/hud.xml",
        image = "map_button.tex",
        done_hover = "已遭遇：拒绝任务时有33%的概率出现并攻击你",
        todo_hover = "未遭遇：拒绝任务时不会出现该生物",
    },
    {
        key = "scanned",
        label = "已扫描",
        text_width = 45,
        atlas = "images/map_icons/kei_drone.xml",
        image = "kei_drone_128.tex",
        done_hover = "已扫描：曾用无人机调查光束扫描过该生物",
        todo_hover = "未扫描：使用无人机调查光束照射该生物即可达成",
    },
    {
        key = "witnessed_death",
        label = "目击死亡",
        text_width = 60,
        atlas = "images/crafting_menu_icons.xml",
        image = "filter_skull.tex",
        done_hover = "目击死亡：曾在遭遇期间见过该生物死亡",
        todo_hover = "未目击死亡：在遭遇期间见证该生物死亡即可达成",
    },
}

local function GetReplicaStackSize(item)
    local stackable = item ~= nil and item.replica ~= nil and item.replica.stackable or nil
    return stackable ~= nil and stackable:StackSize() or 1
end

local function CountOwnedPrefab(owner, prefab)
    local inventory = owner ~= nil and owner.replica ~= nil and owner.replica.inventory or nil
    if inventory == nil then return 0 end
    local count, visited = 0, {}
    local function Visit(item)
        if item == nil or visited[item] then return end
        visited[item] = true
        if item.prefab == prefab then count = count + GetReplicaStackSize(item) end
        local container = item.replica ~= nil and item.replica.container or nil
        if container ~= nil then
            for slot = 1, container:GetNumSlots() do Visit(container:GetItemInSlot(slot)) end
        end
    end
    for slot = 1, inventory:GetNumSlots() do Visit(inventory:GetItemInSlot(slot)) end
    Visit(inventory:GetActiveItem())
    Visit(inventory:GetEquippedItem(EQUIPSLOTS.BACK))

    -- Match the server: inventory:GetOpenContainers only exposes containers
    -- currently opened by this player.  Do not scan nearby/unopened chests.
    for container_inst in pairs(inventory:GetOpenContainers() or {}) do
        local container = container_inst ~= nil
            and container_inst.replica ~= nil
            and container_inst.replica.container
            or nil
        if container ~= nil and container:IsOpenedBy(owner) then
            Visit(container_inst)
        end
    end

    return count
end

local TaskListPage = Class(Widget, function(self, owner)
    Widget._ctor(self, "KeiTaskBookTaskListPage")
    self.owner = owner
    self.sort_mode = "rarity"
    self.filter_mode = "all"
    self.selected_id = nil
    self.last_signature = nil
    self.grid_signature = nil
    self:CreateLayout()
    self:RefreshEntries(true)
    self:UpdateWhilePaused(true)
    self:StartUpdating()
    if owner ~= nil then
        self.inst:ListenForEvent("kei_taskbook_dirty", function() self:RefreshEntries(true) end, owner)
    end
end)

function TaskListPage:CreateLayout()
    self.gridroot = self:AddChild(Widget("grid_root"))
    self.gridroot:SetPosition(-180, -35)
    self.details_root = self:AddChild(Widget("details_root"))
    self.details_root:SetPosition(GRID_WIDTH / 2 + 30, 0)
    AddDetailPanel(self.details_root)

    local completed_title = self:AddChild(Text(HEADERFONT, 18, "累计完成", UICOLOURS.BROWN_DARK))
    completed_title:SetHAlign(ANCHOR_MIDDLE)
    completed_title:SetPosition(-350, 229)
    local current_title = self:AddChild(Text(HEADERFONT, 18, "当前任务", UICOLOURS.BROWN_DARK))
    current_title:SetHAlign(ANCHOR_MIDDLE)
    current_title:SetPosition(-270, 229)
    local line = self:AddChild(Image(ATLAS, "quagmire_recipe_line_short.tex"))
    line:SetScale(.5, .5)
    line:SetPosition(-310, 216)
    self.completed_count_text = self:AddChild(Text(HEADERFONT, 18, "0", UICOLOURS.BROWN_DARK))
    self.completed_count_text:SetHAlign(ANCHOR_MIDDLE)
    self.completed_count_text:SetPosition(-350, 196)
    self.count_text = self:AddChild(Text(HEADERFONT, 18, "0", UICOLOURS.BROWN_DARK))
    self.count_text:SetHAlign(ANCHOR_MIDDLE)
    self.count_text:SetPosition(-270, 196)
    self.spinner_root = self.gridroot:AddChild(self:BuildSpinners())
end

function TaskListPage:BuildSpinners()
    local root = Widget("spinner_root")
    local function MakeSpinner(label, options, changed)
        local group = Widget("labelspinner")
        local text = group:AddChild(Text(HEADERFONT, 18, label, UICOLOURS.BROWN_DARK))
        text:SetRegionSize(120, 25)
        text:SetHAlign(ANCHOR_RIGHT)
        text:SetPosition(-78, 0)
        local spinner = group:AddChild(Spinner(options, 150, 25, { font = HEADERFONT, size = 18 }, nil, ATLAS, nil, true))
        spinner:SetTextColour(UICOLOURS.BROWN_DARK)
        spinner:SetPosition(60, 0)
        spinner:SetOnChangedFn(changed)
        return group
    end
    local sort = root:AddChild(MakeSpinner("排序", {
        { text = "稀有度", data = "rarity" },
        { text = "未完成", data = "active" },
    }, function(data) self.sort_mode = data self:RefreshEntries(true) end))
    sort:SetPosition(50, 56)
    local filter = root:AddChild(MakeSpinner("筛选条件", {
        { text = "全部", data = "all" },
        { text = "未完成", data = "active" },
        { text = "可提交", data = "submittable" },
        { text = "已完成", data = "completed" },
    }, function(data) self.filter_mode = data self:RefreshEntries(true) end))
    filter:SetPosition(50, 28)
    return root
end

function TaskListPage:UpdateGridDecor()
    if self.grid_border_top ~= nil then self.grid_border_top:Kill() end
    if self.grid_border_bottom ~= nil then self.grid_border_bottom:Kill() end
    local _, height = self.grid:GetScrollRegionSize()
    self.grid_border_top = self.gridroot:AddChild(Image(ATLAS, "quagmire_recipe_line.tex"))
    self.grid_border_top:SetScale(.75, .75)
    self.grid_border_top:SetPosition(-3, height / 2 + 1)
    self.grid_border_bottom = self.gridroot:AddChild(Image(ATLAS, "quagmire_recipe_line.tex"))
    self.grid_border_bottom:SetScale(.75, -.75)
    self.grid_border_bottom:SetPosition(-3, -height / 2)
    self.spinner_root:SetPosition(0, height / 2 + 5)
end

function TaskListPage:BuildGrid(entries)
    if self.grid ~= nil then self.grid:Kill() end
    local function CellCtor(_, index)
        local cell = Widget("task-cell-" .. index)
        cell.root = cell:AddChild(ImageButton(ATLAS, "cookbook_known.tex", "cookbook_known_selected.tex"))
        cell.root:SetNormalScale(73 / 128, 73 / 128)
        cell.root:SetFocusScale(73 / 128 + .05, 73 / 128 + .05)
        cell.icon_root = cell.root.image:AddChild(Widget("icon_root"))
        cell.icon = cell.icon_root:AddChild(Image("images/global.xml", "square.tex"))
        cell.animal = cell.icon_root:AddChild(UIAnim())
        cell.root:SetOnClick(function()
            self.selected_id = cell.data ~= nil and cell.data.id or nil
            self:RefreshDetails()
        end)
        return cell
    end
    local function ApplyCell(_, cell, data)
        cell.data = data
        if data == nil then cell:Hide() return end
        cell:Show()
        local visual = data.visual
        local visual_key = data._visual_key or table.concat({
            data.id, data.atlas or "", data.texture or "",
            tostring(visual ~= nil and visual.bank or ""), visual ~= nil and visual.build or "",
            tostring(visual ~= nil and visual.facing or ""), visual ~= nil and visual.anim or "",
        }, "\t")
        if cell._visual_key ~= visual_key then
            cell._visual_key = visual_key
            if ShowTaskAnimal(cell.animal, visual, 64, 64, 0, 0) then
                cell.icon:Hide()
            else
                cell.icon:Show()
                cell.icon:SetTexture(data.atlas or "images/global.xml", data.texture or "square.tex")
                cell.icon:ScaleToSize(93, 93)
            end
        end
        local meta_key = tostring(data.rarity) .. "\t" .. data.target_name .. "\t" .. data.status
        if cell._meta_key ~= meta_key then
            cell._meta_key = meta_key
            cell.root.image:SetTint(unpack(TASK_RARITY_COLOURS[data.rarity] or { 1, 1, 1, 1 }))
            cell.root:SetHoverText(data.target_name .. "\n" .. data.status)
        end
    end
    self.grid = self.gridroot:AddChild(TEMPLATES.ScrollingGrid(entries, {
        context = {}, widget_width = 78, widget_height = 78, force_peek = true,
        num_visible_rows = 5, num_columns = 5, item_ctor_fn = CellCtor, apply_fn = ApplyCell,
        scrollbar_offset = 20, scrollbar_height_offset = -60,
    }))
    self.grid:SetPosition(-15, 0)
    StyleTaskBookScrollbar(self.grid)
    self:UpdateGridDecor()
end

function TaskListPage:UpdateCreatureMarkControls(selected)
    if selected == nil or self.details_selected_id ~= selected.id then return end
    local marks = selected.marks or {}
    for _, entry in ipairs(self.creature_mark_entries or {}) do
        local done = marks[entry.def.key] == true
        if done then
            entry.status_icon:SetTexture("images/ui.xml", "checkmark.tex")
            entry.status_icon:ScaleToSize(15, 15)
            entry.status_icon:SetTint(.2, .65, .25, 1)
            entry.icon:SetTint(1, 1, 1, 1)
            entry.label:SetColour(unpack(UICOLOURS.BROWN_DARK))
            entry.hit:SetHoverText(entry.def.done_hover)
        else
            entry.status_icon:SetTexture("images/global_redux.xml", "close.tex")
            entry.status_icon:ScaleToSize(12, 12)
            entry.status_icon:SetTint(.72, .24, .22, .85)
            entry.icon:SetTint(.5, .5, .5, .55)
            entry.label:SetColour(.48, .38, .28, .75)
            entry.hit:SetHoverText(entry.def.todo_hover)
        end
    end
end

function TaskListPage:UpdateOfferControls(selected)
    if selected == nil or self.details_selected_id ~= selected.id then return end

    self:UpdateCreatureMarkControls(selected)

    for shares, choice in pairs(self.offer_choices or {}) do
        local selected_choice = selected.offer ~= nil and selected.offer.shares == shares
        choice.image:SetTint(unpack(selected_choice and { .45, .85, .45, 1 } or { 1, 1, 1, 1 }))
        if selected.completed then choice:Disable() else choice:Enable() end
    end

    if self.submit_button ~= nil then
        if selected.completed or not selected.can_submit then self.submit_button:Disable() else self.submit_button:Enable() end
    end

    if self.status_text ~= nil then
        self.status_text:SetString(selected.completed and "已完成" or "未完成")
        self.status_text:SetColour(unpack(selected.completed and { .45, .85, .45, 1 } or UICOLOURS.BROWN_DARK))
    end

    local preview = selected.reward_preview or {}
    for index, widget in ipairs(self.reward_preview_entries or {}) do
        local reward = preview[index]
        if reward ~= nil then
            local atlas, texture = TaskBook.GetPrefabIcon(reward.prefab)
            widget.icon:SetTexture(atlas or "images/global.xml", texture or "square.tex")
            widget.icon:SetHoverText(TaskBook.GetPrefabName(reward.prefab))
            widget.icon:Show()
            widget.text:SetString(reward.is_food and "x" .. tostring(reward.count) or
                (reward.reward_chance > 0 and reward.reward_chance < .005 and "<1%" or
                    tostring(math.floor(reward.reward_chance * 100 + .5)) .. "%"))
            widget.text:Show()
        else
            widget.icon:Hide()
            widget.text:Hide()
        end
    end
end

local function GetDetailSignature(entry)
    if entry == nil then return "" end
    local visual = entry.visual or {}
    return table.concat({
        entry.id, entry.target_prefab or "", tostring(visual.bank or ""), visual.build or "",
        tostring(visual.facing or ""), visual.anim or "",
    }, "\t")
end

function TaskListPage:RefreshDetails()
    if self.details_content ~= nil then self.details_content:Kill() end
    self.details_content = self.details_root:AddChild(Widget("task_details"))
    self.creature_mark_entries = nil
    self.offer_choices = nil
    self.submit_button = nil
    self.status_text = nil
    local selected
    for _, entry in ipairs(self.entries or {}) do
        if entry.id == self.selected_id then selected = entry break end
    end
    if selected == nil then
        self.detail_signature = ""
        return
    end
    self.detail_signature = GetDetailSignature(selected)
    self.details_selected_id = selected.id

    self.creature_mark_entries = {}
    local mark_icon_size = 18
    local mark_status_size = 15
    local mark_inner_gap = 2
    local sum_mark_width = 0
    for index, def in ipairs(CREATURE_MARK_DEFS) do
        local slot = self.details_content:AddChild(Widget("creature_mark_" .. def.key))

        local icon = slot:AddChild(Image(def.atlas, def.image))
        icon:ScaleToSize(mark_icon_size, mark_icon_size)

        local label = slot:AddChild(Text(HEADERFONT, 15, def.label, UICOLOURS.BROWN_DARK))
        local measured_w = label.GetRegionSize ~= nil and label:GetRegionSize() or nil
        local label_w = (type(measured_w) == "number" and measured_w > 0) and measured_w or def.text_width
        local item_w = mark_icon_size + mark_inner_gap + label_w + mark_inner_gap + mark_status_size

        icon:SetPosition(-item_w / 2 + mark_icon_size / 2, 0)
        label:SetPosition(-item_w / 2 + mark_icon_size + mark_inner_gap + label_w / 2, 0)

        local status_icon = slot:AddChild(Image("images/global_redux.xml", "close.tex"))
        status_icon:ScaleToSize(12, 12)
        status_icon:SetPosition(item_w / 2 - mark_status_size / 2, 0)

        local hit = slot:AddChild(Image("images/global.xml", "square.tex"))
        hit:ScaleToSize(item_w + 8, 28)
        hit:SetTint(1, 1, 1, 0)

        sum_mark_width = sum_mark_width + item_w
        self.creature_mark_entries[index] = {
            def = def,
            slot = slot,
            width = item_w,
            hit = hit,
            icon = icon,
            label = label,
            status_icon = status_icon,
        }
    end

    local mark_gap = math.min(26, math.max(12, (324 - sum_mark_width) / math.max(1, #self.creature_mark_entries - 1)))
    local total_mark_width = sum_mark_width + mark_gap * math.max(0, #self.creature_mark_entries - 1)
    local mark_cursor_x = -total_mark_width / 2
    for _, entry in ipairs(self.creature_mark_entries) do
        entry.slot:SetPosition(mark_cursor_x + entry.width / 2, 221)
        mark_cursor_x = mark_cursor_x + entry.width + mark_gap
    end

    local top_horizontal = self.details_content:AddChild(Image(ATLAS, "quagmire_recipe_line.tex"))
    top_horizontal:ScaleToSize(330, 3)
    top_horizontal:SetPosition(0, 198)
    local horizontal = self.details_content:AddChild(Image(ATLAS, "quagmire_recipe_line.tex"))
    horizontal:ScaleToSize(330, 3)
    horizontal:SetPosition(0, 42)
    local vertical = self.details_content:AddChild(Image(ATLAS, "quagmire_recipe_line.tex"))
    vertical:ScaleToSize(3, 156)
    vertical:SetPosition(0, 120)

    local animal = self.details_content:AddChild(UIAnim())
    if ShowTaskAnimal(animal, selected.visual, 136, 124, -88, 120) then
    else
        animal:Hide()
        local target_atlas, target_texture = TaskBook.GetScrapbookPrefabIcon(selected.target_prefab)
        local target_icon = self.details_content:AddChild(Image(target_atlas or "images/global.xml", target_texture or "square.tex"))
        target_icon:ScaleToSize(104, 104)
        target_icon:SetPosition(-88, 120)
        target_icon:SetHoverText(selected.target_name)
    end
    local wanted_title = self.details_content:AddChild(Text(HEADERFONT, 30, "它想要", UICOLOURS.BROWN_DARK))
    wanted_title:SetPosition(88, 173)
    if selected.offer ~= nil then
        local atlas, texture = TaskBook.GetPrefabIcon(selected.offer.submit_prefab)
        local wanted_icon = self.details_content:AddChild(Image(atlas or "images/global.xml", texture or "square.tex"))
        wanted_icon:ScaleToSize(62, 62)
        wanted_icon:SetPosition(88, 106)
        wanted_icon:SetHoverText(selected.offer.submit_name)
    end
    local possible_title = self.details_content:AddChild(Text(HEADERFONT, 18, "可能获得", UICOLOURS.BROWN_DARK))
    possible_title:SetHAlign(ANCHOR_MIDDLE)
    possible_title:SetPosition(0, 16)
    self.reward_preview_entries = {}
    local preview = selected.reward_preview or {}
    local preview_count = math.max(1, #preview)
    local preview_rows = preview_count > 5 and 2 or 1
    local preview_columns = math.ceil(preview_count / preview_rows)
    local preview_width = 280 / preview_columns
    local preview_icon_size = math.max(18, math.min(preview_rows == 2 and 36 or 50, preview_width - 12))
    for index = 1, preview_count do
        local column = (index - 1) % preview_columns
        local row = math.floor((index - 1) / preview_columns)
        local x = -140 + (column + .5) * preview_width
        local icon_y = preview_rows == 2 and (row == 0 and -30 or -82) or -43
        local text_y = preview_rows == 2 and (row == 0 and -51 or -105) or -78
        local entry = {}
        entry.icon = self.details_content:AddChild(Image("images/global.xml", "square.tex"))
        entry.icon:ScaleToSize(preview_icon_size, preview_icon_size)
        entry.icon:SetPosition(x, icon_y)
        entry.text = self.details_content:AddChild(Text(BODYTEXTFONT, 15, "", UICOLOURS.WHITE))
        entry.text:SetPosition(x, text_y)
        self.reward_preview_entries[index] = entry
    end

    if selected.offer ~= nil then
        local refuse = self.details_content:AddChild(TextButton())
        refuse.image:SetSize(52, 32)
        refuse:SetText("不给")
        refuse:SetTextSize(20)
        refuse:SetPosition(-121, -155)
        refuse:SetHoverText("放弃该任务，有机会激怒它")
        refuse:SetOnClick(function()
            if MOD_RPC ~= nil and MOD_RPC.TendouKei ~= nil and MOD_RPC.TendouKei.RefuseTask ~= nil then
                SendModRPCToServer(MOD_RPC.TendouKei.RefuseTask, selected.id)
            end
        end)
    end
    self.offer_choices = {}
    for shares = 1, 3 do
        local offer = selected.offers ~= nil and selected.offers[shares] or nil
        if offer ~= nil then
            local choice = self.details_content:AddChild(ImageButton(ATLAS, "cookbook_known.tex", "cookbook_known_selected.tex"))
            choice:SetNormalScale(.36, .36)
            choice:SetFocusScale(.4, .4)
            choice:SetText(tostring(offer.submit_count))
            choice:SetTextSize(19)
            choice:SetPosition((shares - 2) * 54, -155)
            choice:SetOnClick(function()
                if MOD_RPC ~= nil and MOD_RPC.TendouKei ~= nil and MOD_RPC.TendouKei.SetTaskShares ~= nil then
                    SendModRPCToServer(MOD_RPC.TendouKei.SetTaskShares, selected.id, shares)
                end
            end)
            choice:SetHoverText("提交 " .. tostring(offer.submit_count) .. " 个 " .. selected.offer.submit_name)
            self.offer_choices[shares] = choice
        end
    end
    local submit = self.details_content:AddChild(TextButton())
    submit.image:SetSize(112, 32)
    submit:SetText("提交")
    submit:SetTextSize(20)
    submit:SetPosition(121, -155)
    submit:SetOnClick(function()
        if MOD_RPC ~= nil and MOD_RPC.TendouKei ~= nil and MOD_RPC.TendouKei.SubmitTask ~= nil then
            SendModRPCToServer(MOD_RPC.TendouKei.SubmitTask, selected.id)
        end
    end)
    self.submit_button = submit

    local status = self.details_content:AddChild(Text(
        HEADERFONT,
        30,
        selected.completed and "已完成" or "未完成",
        selected.completed and { .45, .85, .45, 1 } or UICOLOURS.BROWN_DARK))
    status:SetPosition(0, -202)
    self.status_text = status
    self:UpdateOfferControls(selected)
end

local function BuildMarksFromOwner(owner, taskbook, decoded_marks, prefab)
    local mask = 0
    if type(prefab) == "string" then
        if taskbook ~= nil then
            mask = taskbook:GetCreatureMarkMask(prefab)
        elseif decoded_marks ~= nil then
            mask = decoded_marks[prefab] or 0
        else
            return TaskBook.GetCreatureMarks(owner, prefab)
        end
    end
    mask = TaskBook.NormalizeCreatureMarkMask(mask)
    return {
        mask = mask,
        encountered = TaskBook.HasCreatureMark(mask, "encountered"),
        scanned = TaskBook.HasCreatureMark(mask, "scanned"),
        witnessed_death = TaskBook.HasCreatureMark(mask, "witnessed_death"),
    }
end

function TaskListPage:RefreshEntries(force)
    local day = TheWorld ~= nil and TheWorld.state ~= nil and (TheWorld.state.cycles or 0) or 0
    local tasks = TaskBook.GetTasks(self.owner)
    local completed_count = self.owner ~= nil and self.owner._kei_taskbook_completed_count ~= nil
        and self.owner._kei_taskbook_completed_count:value() or 0
    local taskbook = self.owner ~= nil and self.owner.components ~= nil and self.owner.components.kei_taskbook or nil
    local encoded_marks = taskbook ~= nil
        and TaskBook.EncodeCreatureMarks(taskbook.creature_marks, tasks)
        or (self.owner ~= nil and self.owner._kei_taskbook_creature_marks ~= nil
            and self.owner._kei_taskbook_creature_marks:value() or "")

    local owned_cache, can_submit_list, status_list, signature = {}, {}, {}, {}
    for index, task in ipairs(tasks) do
        local offer = task.offer
        local can_submit = false
        if not task.completed and offer ~= nil and task.expires_day > day then
            local prefab = offer.submit_prefab
            local owned = owned_cache[prefab]
            if owned == nil then
                owned = CountOwnedPrefab(self.owner, prefab)
                owned_cache[prefab] = owned
            end
            can_submit = owned >= offer.submit_count
        end
        local status = task.completed and "已完成" or (can_submit and "可提交" or "未完成")
        can_submit_list[index] = can_submit
        status_list[index] = status
        table.insert(signature, task.id .. ":" .. tostring(task.rarity) .. ":" .. status .. ":" .. tostring(day)
            .. ":" .. (offer ~= nil and table.concat({ offer.shares, offer.submit_prefab, offer.submit_count, offer.reward_prefab, offer.reward_count }, ":") or ""))
    end
    local current_signature = table.concat(signature, ",") .. "/" .. encoded_marks .. "/"
        .. tostring(completed_count) .. "/" .. self.sort_mode .. "/" .. self.filter_mode
    if not force and current_signature == self.last_signature then return end
    self.last_signature = current_signature

    local decoded_marks = taskbook == nil and TaskBook.DecodeCreatureMarks(encoded_marks) or nil
    local entries = {}
    for index, task in ipairs(tasks) do
        local can_submit = can_submit_list[index]
        local include = self.filter_mode == "all"
            or (self.filter_mode == "active" and not task.completed)
            or (self.filter_mode == "submittable" and can_submit)
            or (self.filter_mode == "completed" and task.completed)
        if include then
            local offer = task.offer
            local atlas, texture = TaskBook.GetScrapbookPrefabIcon(task.target_prefab)
            local visual = TaskBook.GetTaskVisual(task.target_prefab, task.visual)
            local entry = {
                id = task.id, target_prefab = task.target_prefab,
                rarity = task.rarity, created_day = task.created_day, expires_day = task.expires_day,
                loot = task.loot,
                offer = offer ~= nil and {
                    shares = offer.shares, submit_prefab = offer.submit_prefab, submit_count = offer.submit_count,
                    reward_prefab = offer.reward_prefab, reward_count = offer.reward_count,
                    submit_name = TaskBook.GetPrefabName(offer.submit_prefab),
                    reward_name = TaskBook.GetPrefabName(offer.reward_prefab),
                } or nil,
                offers = {},
                reward_preview = TaskBook.GetTaskOfferRewardPreview(task),
                completed = task.completed, can_submit = can_submit, status = status_list[index],
                target_name = TaskBook.GetPrefabName(task.target_prefab),
                atlas = atlas, texture = texture,
                visual = visual,
                marks = BuildMarksFromOwner(self.owner, taskbook, decoded_marks, task.target_prefab),
                _visual_key = table.concat({
                    task.id, atlas or "", texture or "",
                    tostring(visual ~= nil and visual.bank or ""), visual ~= nil and visual.build or "",
                    tostring(visual ~= nil and visual.facing or ""), visual ~= nil and visual.anim or "",
                }, "\t"),
            }
            for shares = 1, 3 do
                local task_offer = task.offers ~= nil and task.offers[shares] or nil
                if task_offer ~= nil then
                    entry.offers[shares] = {
                        shares = task_offer.shares,
                        submit_count = task_offer.submit_count,
                    }
                end
            end
            table.insert(entries, entry)
        end
    end

    table.sort(entries, function(a, b)
        if self.sort_mode == "active" then
            if a.completed ~= b.completed then return not a.completed end
        end
        if a.rarity ~= b.rarity then return a.rarity < b.rarity end
        return a.id < b.id
    end)
    self.entries = entries
    local selected_found = false
    for _, entry in ipairs(entries) do
        if entry.id == self.selected_id then selected_found = true break end
    end
    if not selected_found then self.selected_id = entries[1] ~= nil and entries[1].id or nil end
    self.count_text:SetString(tostring(#entries))
    self.completed_count_text:SetString(tostring(completed_count))
    local grid_values = {}
    for _, entry in ipairs(entries) do
        table.insert(grid_values, tostring(entry.rarity) .. "\t" .. entry._visual_key)
    end
    local grid_signature = table.concat(grid_values, ",")
    if self.grid_signature ~= grid_signature then
        self.grid_signature = grid_signature
        self:BuildGrid(entries)
    elseif self.grid ~= nil then
        self.grid:SetItemsData(entries)
    end
    local selected
    for _, entry in ipairs(entries) do
        if entry.id == self.selected_id then selected = entry break end
    end
    local detail_signature = GetDetailSignature(selected)
    if self.detail_signature ~= detail_signature then
        self.detail_signature = detail_signature
        self:RefreshDetails()
    else
        self:UpdateOfferControls(selected)
    end
end

function TaskListPage:OnUpdate(dt)
    self.refresh_elapsed = (self.refresh_elapsed or 0) + dt
    if self.refresh_elapsed >= .5 then
        self.refresh_elapsed = 0
        self:RefreshEntries(false)
    end
end

local TaskPage = Class(Widget, function(self, owner)
    Widget._ctor(self, "KeiTaskBookTaskPage")
    self.owner = owner
    self.protocol_signature = nil

    self.details_root = self:AddChild(Widget("details_root"))
    self.details_root:SetPosition(GRID_WIDTH / 2 + 30, 0)
    AddDetailPanel(self.details_root)

    self.settings_root = self:AddChild(Widget("client_settings_root"))
    self.settings_root:SetPosition(-GRID_WIDTH / 2 - 30, 0)
    AddDetailPanel(self.settings_root)
    local feedback_text = self.settings_root:AddChild(Text(HEADERFONT, 17, "天童凯伊bug反馈Q群: 711300573", UICOLOURS.BROWN_DARK))
    feedback_text:SetRegionSize(340, 24)
    feedback_text:SetHAlign(ANCHOR_MIDDLE)
    feedback_text:SetPosition(0, 238)
    local settings_title = self.settings_root:AddChild(Text(HEADERFONT, 22, "快捷键设定", UICOLOURS.BROWN_DARK))
    settings_title:SetPosition(0, 210)

    local function CreateSmallSettingsButton(x, y)
        local button = self.settings_root:AddChild(ImageButton(
            ATLAS,
            "cookbook_known.tex",
            "cookbook_known.tex"
        ))
        button:ForceImageSize(72, 32)
        button:SetFont(HEADERFONT)
        button:SetTextSize(20)
        button:SetTextColour(UICOLOURS.BROWN_DARK)
        button.scale_on_focus = false
        button:SetPosition(x, y)
        return button
    end

    self.key_buttons = {}
    local function AddKeyBinding(label, action, y)
        local text = self.settings_root:AddChild(Text(HEADERFONT, 19, label, UICOLOURS.BROWN_DARK))
        text:SetRegionSize(70, 30)
        text:SetHAlign(ANCHOR_LEFT)
        text:SetPosition(-120, y)
        local button = CreateSmallSettingsButton(-49, y)
        button:SetHoverText("点击绑定")
        button:SetOnClick(function()
            button:SetText("按下按键")
            ClientSettings:BeginCapture(action, function()
                if self.inst:IsValid() then
                    self:RefreshClientSettings()
                end
            end)
        end)
        self.key_buttons[action] = button
    end

    AddKeyBinding("冰火", "flame", 145)
    AddKeyBinding("无人机控制器", "rotor", 88)
    AddKeyBinding("冒险手记", "task_book", 31)

    local alice_display_mode_button = CreateSmallSettingsButton(49, 145)
    alice_display_mode_button:SetOnClick(function()
        ClientSettings:CycleMiniAliceDisplayMode()
    end)
    self.mini_alice_display_mode_button = alice_display_mode_button
    local alice_display_mode_label = self.settings_root:AddChild(Text(
        HEADERFONT,
        19,
        "爱丽丝格子",
        UICOLOURS.BROWN_DARK
    ))
    alice_display_mode_label:SetRegionSize(70, 30)
    alice_display_mode_label:SetHAlign(ANCHOR_RIGHT)
    alice_display_mode_label:SetPosition(120, 145)

    local alice_fusion_pages_button = CreateSmallSettingsButton(49, 88)
    alice_fusion_pages_button:SetOnClick(function()
        ClientSettings:CycleMiniAliceFusionPages()
    end)
    self.mini_alice_fusion_pages_button = alice_fusion_pages_button
    local alice_fusion_pages_label = self.settings_root:AddChild(Text(
        HEADERFONT,
        19,
        "融合页数",
        UICOLOURS.BROWN_DARK
    ))
    alice_fusion_pages_label:SetRegionSize(70, 30)
    alice_fusion_pages_label:SetHAlign(ANCHOR_RIGHT)
    alice_fusion_pages_label:SetPosition(120, 88)

    local alice_mode_button = CreateSmallSettingsButton(49, 31)
    alice_mode_button:SetOnClick(function()
        ClientSettings:CycleMiniAliceArrowMode()
    end)
    self.mini_alice_arrow_mode_button = alice_mode_button
    local alice_mode_label = self.settings_root:AddChild(Text(
        HEADERFONT,
        19,
        "爱丽丝翻页",
        UICOLOURS.BROWN_DARK
    ))
    alice_mode_label:SetRegionSize(70, 30)
    alice_mode_label:SetHAlign(ANCHOR_RIGHT)
    alice_mode_label:SetPosition(120, 31)

    local priority_title = self.settings_root:AddChild(Text(HEADERFONT, 18, "右键优先级（重新装备 CD 后生效）", UICOLOURS.BROWN_DARK))
    priority_title:SetPosition(0, -58)
    self.priority_spinners = {}
    local priority_options = {
        { text = "格挡", data = "guard" },
        { text = "跳劈", data = "leap" },
        { text = "冲刺", data = "dash" },
    }
    for index = 1, 3 do
        local label = self.settings_root:AddChild(Text(HEADERFONT, 18, "优先级 " .. tostring(index), UICOLOURS.BROWN_DARK))
        label:SetRegionSize(130, 28)
        label:SetHAlign(ANCHOR_LEFT)
        label:SetPosition(-30, -100 - (index - 1) * 48)
        local spinner = self.settings_root:AddChild(Spinner(
            priority_options,
            112,
            28,
            { font = HEADERFONT, size = 18 },
            nil,
            ATLAS,
            nil,
            true
        ))
        spinner:SetTextColour(UICOLOURS.BROWN_DARK)
        spinner:SetPosition(70, -100 - (index - 1) * 48)
        spinner:SetOnChangedFn(function(value)
            if not self.updating_client_settings then
                ClientSettings:SetPrioritySlot(index, value)
            end
        end)
        self.priority_spinners[index] = spinner
    end

    self.status_values_root = self.details_root:AddChild(Widget("status_values_root"))
    local function AddStatusValue(label, y)
        local label_text = self.status_values_root:AddChild(Text(HEADERFONT, 24, label, UICOLOURS.BROWN_DARK))
        label_text:SetRegionSize(70, 32)
        label_text:SetHAlign(ANCHOR_LEFT)
        label_text:SetPosition(-125, y)
        local value_text = self.status_values_root:AddChild(Text(BODYTEXTFONT, 22, "-", UICOLOURS.GOLD))
        value_text:SetRegionSize(300, 32)
        value_text:SetHAlign(ANCHOR_LEFT)
        value_text:SetPosition(70, y)
        return value_text
    end
    self.attack_status_value = AddStatusValue("攻击", 218)
    self.defense_status_value = AddStatusValue("防御", 190)

    self.protocol_ring = self.details_root:AddChild(Widget("protocol_ring"))
    self.protocol_ring:SetPosition(0, -8)
    self:CreatePlayerPortrait()
    self:CreateMusicControls()
    self:RefreshProtocolRing(true)
    self:RefreshCombatStatusValues()
    self:RefreshClientSettings()
    self._client_settings_listener = ClientSettings:Subscribe(function()
        if self.inst:IsValid() then
            self:RefreshClientSettings()
        end
    end)
    self:UpdateWhilePaused(true)

    if owner ~= nil then
        self._protocol_slots_dirty_fn = function()
            self:RefreshProtocolRing()
        end
        self.inst:ListenForEvent("kei_protocol_slots_dirty", self._protocol_slots_dirty_fn, owner)
        self.inst:ListenForEvent("kei_protocol_slot_visuals_dirty", self._protocol_slots_dirty_fn, owner)
        self._combat_status_dirty_fn = function()
            self:RefreshCombatStatusValues()
        end
        self.inst:ListenForEvent("kei_status_combat_dirty", self._combat_status_dirty_fn, owner)
    end
    self.refresh_elapsed = .25
    self:StartUpdating()
end)

function TaskPage:CreatePlayerPortrait()
    self.portrait = self.protocol_ring:AddChild(PlayerAvatarPortrait())
    self.portrait:HideVanityItems()
    self.portrait:AlwaysHideRankBadge()
    self.portrait.playername:Hide()
    self.portrait:HideHoverText()
    -- PlayerAvatarPortrait offsets its puppet downward internally. This small
    -- lift aligns the visible character with the protocol ring's center.
    self.portrait:SetPosition(0, 20)
    self.portrait:SetScale(.9)

    local owner = self.owner
    local client_data = owner ~= nil and owner.userid ~= nil and TheNet:GetClientTableForUser(owner.userid) or nil
    local prefab = owner ~= nil and owner.prefab or "kei"
    local base_skin, clothing
    if client_data ~= nil then
        base_skin, clothing = GetSkinsDataFromClientTableData(client_data)
    else
        base_skin, clothing = prefab .. "_none", {}
    end
    self.equipped_skin = base_skin ~= nil and base_skin ~= "" and base_skin or "kei_none"
    self.preview_skin_index = KEI_SKIN_INDEX[self.equipped_skin] or 1
    self.view_index = 1
    self.dressup_cooldown = 0
    self.portrait:SetSkins(prefab, KEI_SKIN_OPTIONS[self.preview_skin_index].skin, clothing or {})
    self.portrait.puppet.anim:SetFacing(KEI_PORTRAIT_FACINGS[self.view_index])

    self.portrait_view_left = CreatePortraitArrow(self.protocol_ring, -84, 0, true, .55)
    self.portrait_view_right = CreatePortraitArrow(self.protocol_ring, 84, 0, false, .55)
    self.portrait_view_left:SetOnClick(function()
        self.view_index = (self.view_index - 2) % #KEI_PORTRAIT_FACINGS + 1
        self.portrait.puppet.anim:SetFacing(KEI_PORTRAIT_FACINGS[self.view_index])
    end)
    self.portrait_view_right:SetOnClick(function()
        self.view_index = self.view_index % #KEI_PORTRAIT_FACINGS + 1
        self.portrait.puppet.anim:SetFacing(KEI_PORTRAIT_FACINGS[self.view_index])
    end)

    self.skin_selector = self.details_root:AddChild(Widget("skin_selector"))
    self.skin_selector:SetPosition(0, -194)
    self.skin_name_background = CreateAtlasBackground(
        self.skin_selector, ATLAS, "quagmire_recipe_menu_block.tex", 148, 32
    )
    self.skin_left = CreatePortraitArrow(self.skin_selector, -100, 0, true, .5)
    self.skin_right = CreatePortraitArrow(self.skin_selector, 100, 0, false, .5)
    self.skin_name = self.skin_selector:AddChild(Text(HEADERFONT, 21, "", UICOLOURS.BROWN_DARK))
    self.skin_name:SetRegionSize(150, 30)
    self.skin_name:SetHAlign(ANCHOR_MIDDLE)
    self.skin_name:SetPosition(0, 0)

    self.dressup_button = self.details_root:AddChild(TextButton())
    self.dressup_button:SetText("换装")
    self.dressup_button:SetTextSize(20)
    self.dressup_button:SetTextColour(UICOLOURS.GOLD)
    self.dressup_button:SetTextFocusColour(UICOLOURS.GOLD)
    self.dressup_button.image:SetTexture(ATLAS, "quagmire_recipe_tab_inactive.tex")
    self.dressup_button.image:ScaleToSize(100, 32)
    self.dressup_button.image:MoveToBack()
    self.dressup_button:SetPosition(0, -231)

    local function SelectSkin(index)
        self.preview_skin_index = (index - 1) % #KEI_SKIN_OPTIONS + 1
        local selected = KEI_SKIN_OPTIONS[self.preview_skin_index]
        self.portrait:SetSkins(prefab, selected.skin, clothing or {})
        self.portrait.puppet.anim:SetFacing(KEI_PORTRAIT_FACINGS[self.view_index])
        self.skin_name:SetString(selected.name)
    end

    self.skin_left:SetOnClick(function()
        SelectSkin(self.preview_skin_index - 1)
    end)
    self.skin_right:SetOnClick(function()
        SelectSkin(self.preview_skin_index + 1)
    end)
    self.dressup_button:SetOnClick(function()
        if self.dressup_cooldown > 0 then
            return
        end

        local selected = KEI_SKIN_OPTIONS[self.preview_skin_index]
        if selected.skin ~= self.equipped_skin
            and MOD_RPC ~= nil
            and MOD_RPC.TendouKei ~= nil
            and MOD_RPC.TendouKei.SetKeiTaskBookSkin ~= nil
        then
            SendModRPCToServer(MOD_RPC.TendouKei.SetKeiTaskBookSkin, selected.skin)
        end
        self.dressup_cooldown = .5
        self.dressup_button:Disable()
    end)

    self.skin_name:SetString(KEI_SKIN_OPTIONS[self.preview_skin_index].name)
end

function TaskPage:RefreshMusicControls()
    if self.music_track_button == nil or MusicAPI == nil then
        return
    end

    local index = MusicAPI:GetCurrentIndex()
    local title = MusicAPI:GetTrackTitle(index)
    if MusicAPI:IsPlaying() then
        self.music_track_button:SetString(title)
    else
        self.music_track_button:SetString(title .. "（已暂停）")
    end
    self.music_pause_button:SetText(MusicAPI:IsPlaying() and "||" or ">")
    self.music_mode_button:SetText(MusicAPI:GetMode() == "public" and "众乐乐" or "独乐乐")
    self.music_rule_button:SetText(MUSIC_RULE_LABELS[MusicAPI:GetRule()] or MUSIC_RULE_LABELS.sequence)
    self.music_volume_value:SetString(string.format("%d%%", math.floor(MusicAPI:GetVolume() * 100 + .5)))
end

function TaskPage:SelectMusicTrack(index)
    if MusicAPI ~= nil then
        MusicAPI:Play(index)
        self:RefreshMusicControls()
    end
    self:CloseMusicList()
end

function TaskPage:OpenMusicList()
    if self.music_list_open or MusicAPI == nil then
        return
    end

    self.music_list_open = true

    -- A transparent button catches clicks that are outside the list. It is
    -- inserted before the list so the list remains clickable above it.
    self.music_dismiss = self:AddChild(ImageButton("images/global.xml", "square.tex"))
    self.music_dismiss:ForceImageSize(900, 550)
    self.music_dismiss.image:SetTint(1, 1, 1, 0)
    self.music_dismiss.scale_on_focus = false
    self.music_dismiss.move_on_click = false
    self.music_dismiss:SetOnClick(function()
        self:CloseMusicList()
    end)

    self.music_list_root = self:AddChild(TEMPLATES.RectangleWindow(560, 280))
    self.music_list_root:SetPosition(0, -125)

    local titles = MusicAPI:GetTrackTitles()
    local function ItemConstructor(_, index)
        local widget = Widget("kei_music_item_" .. tostring(index))
        widget:SetOnGainFocus(function()
            if self.music_list ~= nil then
                self.music_list:OnWidgetFocus(widget)
            end
        end)
        widget.backing = widget:AddChild(TEMPLATES.ListItemBackground(250, 28, function() end))
        widget.backing.move_on_click = false
        widget.name = widget:AddChild(Text(BODYTEXTFONT, 15, ""))
        widget.name:SetRegionSize(242, 26)
        widget.name:SetHAlign(ANCHOR_MIDDLE)
        widget.name:SetVAlign(ANCHOR_MIDDLE)
        widget.name:SetPosition(0, 0)
        widget.focus_forward = widget.backing
        return widget
    end
    local function ApplyItem(_, widget, title, index)
        widget.item_index = index
        if title == nil then
            widget:Hide()
            widget.focus_forward = nil
            return
        end
        widget:Show()
        widget.name:SetString(title)
        widget.name:SetColour(UICOLOURS.BROWN_DARK)
        widget.backing:SetOnClick(function()
            self:SelectMusicTrack(widget.item_index)
        end)
        widget.focus_forward = widget.backing
    end

    self.music_list = self.music_list_root:AddChild(TEMPLATES.ScrollingGrid(titles, {
        widget_width = 250,
        widget_height = 28,
        num_visible_rows = 7,
        num_columns = 2,
        item_ctor_fn = ItemConstructor,
        apply_fn = ApplyItem,
        scrollbar_offset = 28,
        scrollbar_height_offset = -70,
        allow_bottom_empty_row = true,
    }))
    self.music_list_root.focus_forward = self.music_list
    self.music_list_root:MoveToFront()
    self.music_list_root:SetFocus()
end

function TaskPage:CloseMusicList()
    if self.music_dismiss ~= nil then
        self.music_dismiss:Kill()
        self.music_dismiss = nil
    end
    if self.music_list_root ~= nil then
        self.music_list_root:Kill()
        self.music_list_root = nil
        self.music_list = nil
    end
    self.music_list_open = false
end

function TaskPage:CreateMusicControls()
    self.music_root = self:AddChild(Widget("kei_music_controls"))
    self.music_root:SetPosition(0, -178)

    -- Keep the five rows compact enough to stay inside the highlighted area:
    -- icon, volume, audience, playback rule, then track controls.
    self.music_volume_icon = self.music_root:AddChild(Text(HEADERFONT, 22, "♪", UICOLOURS.BROWN_DARK))
    self.music_volume_icon:SetPosition(0, 42)
    self.music_volume_icon:SetHAlign(ANCHOR_MIDDLE)
    self.music_volume_icon:SetRegionSize(26, 22)

    self.music_volume_minus = CreateCompactMusicButton(self.music_root, "-", 22, 18)
    self.music_volume_minus:SetPosition(-25, 21)
    self.music_volume_minus:SetHelpTextMessage("减小音量")
    self.music_volume_minus:SetOnClick(function()
        if MusicAPI ~= nil then MusicAPI:SetVolume(MusicAPI:GetVolume() - .1) end
        self:RefreshMusicControls()
    end)
    self.music_volume_value = self.music_root:AddChild(Text(BODYTEXTFONT, 12, "50%", UICOLOURS.GOLD))
    self.music_volume_value:SetPosition(0, 21)
    self.music_volume_value:SetHAlign(ANCHOR_MIDDLE)
    self.music_volume_value:SetRegionSize(28, 18)
    self.music_volume_plus = CreateCompactMusicButton(self.music_root, "+", 22, 18)
    self.music_volume_plus:SetPosition(25, 21)
    self.music_volume_plus:SetHelpTextMessage("增大音量")
    self.music_volume_plus:SetOnClick(function()
        if MusicAPI ~= nil then MusicAPI:SetVolume(MusicAPI:GetVolume() + .1) end
        self:RefreshMusicControls()
    end)

    self.music_mode_button = CreateCompactMusicButton(self.music_root, "独乐乐", 76, 18)
    self.music_mode_button:SetPosition(0, 0)
    self.music_mode_button:SetHelpTextMessage("切换独乐乐或众乐乐")
    self.music_mode_button:SetOnClick(function()
        if MusicAPI ~= nil then
            MusicAPI:SetMode(MusicAPI:GetMode() == "public" and "local" or "public")
        end
        self:RefreshMusicControls()
    end)

    self.music_rule_button = CreateCompactMusicButton(self.music_root, "顺序播放", 76, 18)
    self.music_rule_button:SetPosition(0, -21)
    self.music_rule_button:SetHelpTextMessage("切换播放规则")
    self.music_rule_button:SetOnClick(function()
        if MusicAPI ~= nil then MusicAPI:CycleRule() end
        self:RefreshMusicControls()
    end)

    self.music_previous_button = CreateCompactMusicButton(self.music_root, "|<", 24, 18)
    self.music_previous_button:SetPosition(-31, -42)
    self.music_previous_button:SetHelpTextMessage("上一首")
    self.music_previous_button:SetOnClick(function()
        if MusicAPI ~= nil then MusicAPI:Previous() end
        self:RefreshMusicControls()
    end)

    self.music_pause_button = CreateCompactMusicButton(self.music_root, "||", 24, 18)
    self.music_pause_button:SetPosition(0, -42)
    self.music_pause_button:SetHelpTextMessage("暂停或继续")
    self.music_pause_button:SetOnClick(function()
        if MusicAPI ~= nil then
            if MusicAPI:IsPlaying() then MusicAPI:Pause() else MusicAPI:Play() end
        end
        self:RefreshMusicControls()
    end)

    self.music_next_button = CreateCompactMusicButton(self.music_root, ">|", 24, 18)
    self.music_next_button:SetPosition(31, -42)
    self.music_next_button:SetHelpTextMessage("下一首")
    self.music_next_button:SetOnClick(function()
        if MusicAPI ~= nil then MusicAPI:Next() end
        self:RefreshMusicControls()
    end)

    self.music_track_button = self:AddChild(Text(HEADERFONT, 17, "", UICOLOURS.BROWN_DARK))
    self.music_track_button:SetPosition(0, -260)
    self.music_track_button:SetRegionSize(460, 30)
    self.music_track_button:SetHAlign(ANCHOR_MIDDLE)
    self.music_track_button:SetVAlign(ANCHOR_MIDDLE)
    self:RefreshMusicControls()
end

function TaskPage:RefreshEquippedSkin()
    local equipped_skin = GetOwnerSkinName(self.owner)
    if equipped_skin ~= self.equipped_skin then
        self.equipped_skin = equipped_skin
    end
end

function TaskPage:RefreshClientSettings()
    for action, button in pairs(self.key_buttons or {}) do
        button:SetText(ClientSettings:GetKeyName(ClientSettings:GetBinding(action)))
    end
    self.updating_client_settings = true
    for index, spinner in ipairs(self.priority_spinners or {}) do
        spinner:SetSelected(ClientSettings:GetRightClickPriority()[index])
    end
    if self.mini_alice_display_mode_button ~= nil then
        local mode = ClientSettings:GetMiniAliceDisplayMode()
        self.mini_alice_display_mode_button:SetText(MiniAlice.GetDisplayModeName(mode))
        self.mini_alice_display_mode_button:SetHoverText(MiniAlice.GetDisplayModeRule(mode))
    end
    if self.mini_alice_fusion_pages_button ~= nil then
        local pages = ClientSettings:GetMiniAliceFusionPages()
        self.mini_alice_fusion_pages_button:SetText(tostring(pages) .. "页")
        self.mini_alice_fusion_pages_button:SetHoverText("融合模式同时展开的页数")
    end
    if self.mini_alice_arrow_mode_button ~= nil then
        local mode = ClientSettings:GetMiniAliceArrowMode()
        self.mini_alice_arrow_mode_button:SetText(MiniAlice.GetArrowModeName(mode))
        self.mini_alice_arrow_mode_button:SetHoverText(MiniAlice.GetArrowModeRule(mode))
    end
    self.updating_client_settings = nil
end

function TaskPage:RefreshCombatStatusValues()
    local owner = self.owner
    local attack_detail = owner ~= nil and owner._kei_status_attack_detail ~= nil
        and owner._kei_status_attack_detail:value() or ""
    local defense_detail = owner ~= nil and owner._kei_status_defense_detail ~= nil
        and owner._kei_status_defense_detail:value() or ""
    if self.attack_status_value ~= nil then
        self.attack_status_value:SetString(attack_detail ~= "" and attack_detail or "-")
    end
    if self.defense_status_value ~= nil then
        self.defense_status_value:SetString(defense_detail ~= "" and defense_detail or "-")
    end
end

function TaskPage:RefreshProtocolRing(force)
    local protocols = GetInsertedProtocols(self.owner)
    local signature = GetProtocolSignature(protocols)
    if not force and signature == self.protocol_signature then
        return
    end
    self.protocol_signature = signature

    if self.protocol_icons ~= nil then
        for _, icon in ipairs(self.protocol_icons) do
            icon:Kill()
        end
    end
    self.protocol_icons = {}

    local count = #protocols
    local radius = 132
    for index, protocol in ipairs(protocols) do
        local icon = self.protocol_ring:AddChild(Image(protocol.atlas, protocol.image))
        icon:ScaleToSize(54, 54)
        local angle = math.pi / 2 - (index - 1) * (2 * math.pi) / count
        icon:SetPosition(math.cos(angle) * radius, math.sin(angle) * radius)
        table.insert(self.protocol_icons, icon)
    end

    if self.portrait ~= nil then
        self.portrait:MoveToFront()
    end
end

function TaskPage:OnMouseButton(button, down, x, y)
    if TaskPage._base.OnMouseButton(self, button, down, x, y) then
        return true
    end
    if self.music_list_open and not down then
        self:CloseMusicList()
        return true
    end
    return false
end

function TaskPage:OnUpdate(dt)
    if self.portrait ~= nil then
        self.portrait:EmoteUpdate(dt)
    end
    self:RefreshEquippedSkin()
    if self.dressup_cooldown > 0 then
        self.dressup_cooldown = math.max(0, self.dressup_cooldown - dt)
        if self.dressup_cooldown <= 0 and self.dressup_button ~= nil then
            self.dressup_button:Enable()
        end
    end
    self.refresh_elapsed = self.refresh_elapsed + dt
    if self.refresh_elapsed >= .25 then
        self.refresh_elapsed = 0
        self:RefreshProtocolRing()
        self:RefreshMusicControls()
    end
end

function TaskPage:OnRemoveEntity()
    self:CloseMusicList()
    if self._client_settings_listener ~= nil then
        ClientSettings:Unsubscribe(self._client_settings_listener)
        self._client_settings_listener = nil
    end
    if self.owner ~= nil and self._protocol_slots_dirty_fn ~= nil then
        self.inst:RemoveEventCallback("kei_protocol_slots_dirty", self._protocol_slots_dirty_fn, self.owner)
        self.inst:RemoveEventCallback("kei_protocol_slot_visuals_dirty", self._protocol_slots_dirty_fn, self.owner)
        self.inst:RemoveEventCallback("kei_status_combat_dirty", self._combat_status_dirty_fn, self.owner)
    end
end

local DataPage = Class(Widget, function(self, owner)
    Widget._ctor(self, "KeiTaskBookDataPage")
    self.owner = owner
    self.sort_mode = "default"
    self.filter_mode = "all"
    self.selected_id = nil
    self.entries = {}
    self.filtered_entries = {}
    self:CreateLayout()
    self:RefreshEntries()
end)

function DataPage:CreateLayout()
    self.gridroot = self:AddChild(Widget("grid_root"))
    self.gridroot:SetPosition(-180, -35)
    self.details_root = self:AddChild(Widget("details_root"))
    self.details_root:SetPosition(GRID_WIDTH / 2 + 30, 0)
    AddDetailPanel(self.details_root)

    local title = self:AddChild(Text(HEADERFONT, 18, "协议数据", UICOLOURS.BROWN_DARK))
    title:SetHAlign(ANCHOR_RIGHT)
    title:SetPosition(-310, 229)
    local line = self:AddChild(Image(ATLAS, "quagmire_recipe_line_short.tex"))
    line:SetScale(.5, .5)
    line:SetPosition(-310, 216)
    self.count_text = self:AddChild(Text(HEADERFONT, 18, "0", UICOLOURS.BROWN_DARK))
    self.count_text:SetHAlign(ANCHOR_RIGHT)
    self.count_text:SetPosition(-310, 196)

    self.spinner_root = self.gridroot:AddChild(self:BuildSpinners())
end

function DataPage:UpdateGridDecor()
    if self.grid_border_top ~= nil then self.grid_border_top:Kill() end
    if self.grid_border_bottom ~= nil then self.grid_border_bottom:Kill() end

    local _, grid_height = self.grid:GetScrollRegionSize()
    self.grid_border_top = self.gridroot:AddChild(Image(ATLAS, "quagmire_recipe_line.tex"))
    self.grid_border_top:SetScale(.75, .75)
    self.grid_border_top:SetPosition(-3, grid_height / 2 + 1)
    self.grid_border_bottom = self.gridroot:AddChild(Image(ATLAS, "quagmire_recipe_line.tex"))
    self.grid_border_bottom:SetScale(.75, -.75)
    self.grid_border_bottom:SetPosition(-3, -grid_height / 2)
    self.spinner_root:SetPosition(0, grid_height / 2 + 5)
end

function DataPage:BuildSpinners()
    local root = Widget("spinner_root")
    local width_label = 150
    local width_spinner = 150
    local height = 25

    local function MakeSpinner(label, options, on_changed)
        local spacing = 5
        local total_width = width_label + width_spinner + spacing
        local group = Widget("labelspinner")
        group.label = group:AddChild(Text(HEADERFONT, 18, label))
        group.label:SetPosition((-total_width / 2) + (width_label / 2), 0)
        group.label:SetRegionSize(width_label, height)
        group.label:SetHAlign(ANCHOR_RIGHT)
        group.label:SetColour(UICOLOURS.BROWN_DARK)

        group.spinner = group:AddChild(Spinner(
            options,
            width_spinner,
            height,
            { font = HEADERFONT, size = 18 },
            nil,
            ATLAS,
            nil,
            true
        ))
        group.spinner:SetTextColour(UICOLOURS.BROWN_DARK)
        group.spinner:SetOnChangedFn(on_changed)
        group.spinner:SetPosition((total_width / 2) - (width_spinner / 2), 0)
        return group
    end

    local items = {
        MakeSpinner("排序", {
        { text = "默认", data = "default" },
        { text = "按字母排序", data = "alphabetical" },
        { text = "珍惜度", data = "rarity" },
        }, function(data) self.sort_mode = data; self:RefreshEntries() end),
        MakeSpinner("筛选条件", {
        { text = "全部", data = "all" },
        { text = "白色", data = "white" },
        { text = "蓝色", data = "blue" },
        { text = "金色", data = "gold" },
        { text = "紫色", data = "purple" },
        { text = "已记录", data = "recorded" },
        { text = "已深度植入", data = "implanted" },
        }, function(data) self.filter_mode = data; self:RefreshEntries() end),
    }

    for index, item in ipairs(items) do
        local group = root:AddChild(item)
        group:SetPosition(50, (#items - index + 1) * (height + 3))
    end
    return root
end

function DataPage:BuildGrid(entries)
    if self.grid ~= nil then self.grid:Kill() end
    local function CellCtor(_, index)
        local cell = Widget("taskbook-cell-" .. index)
        cell.root = cell:AddChild(ImageButton(ATLAS, "cookbook_known.tex", "cookbook_known_selected.tex"))
        cell.root:SetNormalScale(73 / 128, 73 / 128)
        cell.root:SetFocusScale(73 / 128 + .05, 73 / 128 + .05)
        -- Match cookbook cells: the icon is 93px in the 128px source cell,
        -- then scales together with the cookbook_known background.
        cell.icon_root = cell.root.image:AddChild(Widget("icon_root"))
        cell.icon = cell.icon_root:AddChild(Image("images/global.xml", "square.tex"))
        cell.root:SetOnClick(function()
            self.selected_id = cell.data ~= nil and cell.data.id or nil
            self:RefreshDetails()
        end)
        return cell
    end
    local function ApplyCell(_, cell, data)
        cell.data = data
        if data == nil then cell:Hide(); return end
        cell:Show()
        local data_key = table.concat({
            tostring(data.id), data.atlas or "", data.image or "", data.name or "", data.prefab or "",
        }, "\t")
        if cell._data_key == data_key then
            return
        end
        cell._data_key = data_key
        cell.icon:SetTexture(data.atlas, data.image .. ".tex")
        -- This is the original cookbook food size. Only the displayed image
        -- differs from a cookbook entry; its cell remains completely vanilla.
        cell.icon:ScaleToSize(93, 93)
        cell.icon_root:SetPosition(0, 0)
        cell.icon:SetTint(1, 1, 1, 1)
        cell.root.image:SetTint(1, 1, 1, 1)
        cell.root:SetHoverText(data.name .. "\n" .. data.prefab)
    end
    self.grid = self.gridroot:AddChild(TEMPLATES.ScrollingGrid(entries, {
        context = {}, widget_width = 78, widget_height = 78, force_peek = true,
        num_visible_rows = 5, num_columns = 5, item_ctor_fn = CellCtor, apply_fn = ApplyCell,
        scrollbar_offset = 20, scrollbar_height_offset = -60,
    }))
    self.grid:SetPosition(-15, 0)
    StyleTaskBookScrollbar(self.grid)
    self:UpdateGridDecor()
end

local function WrapProtocolDetailText(value, max_chars)
    local lines, current = {}, {}
    for character in tostring(value or ""):gmatch("[%z\1-\127\194-\244][\128-\191]*") do
        if character == "\n" then
            table.insert(lines, table.concat(current))
            current = {}
        else
            table.insert(current, character)
            if #current >= max_chars then
                table.insert(lines, table.concat(current))
                current = {}
            end
        end
    end
    if #current > 0 or #lines == 0 then table.insert(lines, table.concat(current)) end
    return table.concat(lines, "\n")
end

local function AddProtocolDetailText(parent, font, size, value, x, y, width, height, align)
    local text = parent:AddChild(Text(font, size, value or "", PROTOCOL_DETAIL_TEXT_COLOUR))
    text:SetRegionSize(width, height)
    text:SetHAlign(align or ANCHOR_LEFT)
    if text.SetVAlign ~= nil then text:SetVAlign(ANCHOR_TOP) end
    text:SetPosition(x, y)
    return text
end

function DataPage:RefreshDetails()
    if self.details_content ~= nil then self.details_content:Kill() end
    self.details_content = self.details_root:AddChild(Widget("protocol_details"))

    local selected
    for _, entry in ipairs(self.filtered_entries or {}) do
        if entry.id == self.selected_id then
            selected = entry
            break
        end
    end
    if selected == nil then return end

    local title = self.details_content:AddChild(Text(HEADERFONT, 28, selected.name, UICOLOURS.BROWN_DARK))
    title:SetHAlign(ANCHOR_MIDDLE)
    title:SetPosition(0, 215)

    local title_line = self.details_content:AddChild(Image(ATLAS, "quagmire_recipe_line_short.tex"))
    title_line:SetScale(.75, .75)
    title_line:SetPosition(0, 197)

    local icon = self.details_content:AddChild(Image(selected.atlas, selected.image .. ".tex"))
    icon:ScaleToSize(88, 88)
    icon:SetPosition(0, 141)

    local category_title = self.details_content:AddChild(Text(HEADERFONT, 22, "协议分类", UICOLOURS.BROWN_DARK))
    category_title:SetPosition(0, 80)
    AddProtocolDetailText(
        self.details_content, BODYTEXTFONT, 21, selected.category,
        0, 52, 300, 28, ANCHOR_MIDDLE
    )

    local acquisition_title = self.details_content:AddChild(Text(HEADERFONT, 22, "获取方式", UICOLOURS.BROWN_DARK))
    acquisition_title:SetPosition(0, 12)
    AddProtocolDetailText(
        self.details_content, BODYTEXTFONT, 21,
        WrapProtocolDetailText(selected.acquisition, 24),
        0, -47, 300, 90, ANCHOR_MIDDLE
    )

    local effect_title = self.details_content:AddChild(Text(HEADERFONT, 22, "能力效果", UICOLOURS.BROWN_DARK))
    effect_title:SetPosition(0, -88)
    AddProtocolDetailText(
        self.details_content, BODYTEXTFONT, 21,
        WrapProtocolDetailText(selected.effect, 24),
        0, -177, 300, 150, ANCHOR_MIDDLE
    )
end

function DataPage:RefreshEntries()
    local entries, filtered = TaskBook.GetAllEntries(self.owner), {}
    for _, entry in ipairs(entries) do
        if self.filter_mode == "all" or self.filter_mode == entry.rarity
            or (self.filter_mode == "recorded" and entry.recorded)
            or (self.filter_mode == "implanted" and entry.implanted)
        then
            table.insert(filtered, entry)
        end
    end
    table.sort(filtered, function(a, b)
        if self.sort_mode == "alphabetical" then return a.prefab < b.prefab end
        if self.sort_mode == "rarity" then
            local ar, br = TaskBook.RARITY_ORDER[a.rarity] or 0, TaskBook.RARITY_ORDER[b.rarity] or 0
            return ar == br and a.prefab < b.prefab or ar < br
        end
        return a.id < b.id
    end)
    self.entries = entries
    self.filtered_entries = filtered
    local selected_is_visible = false
    for _, entry in ipairs(filtered) do
        if entry.id == self.selected_id then
            selected_is_visible = true
            break
        end
    end
    if not selected_is_visible then
        self.selected_id = filtered[1] ~= nil and filtered[1].id or nil
    end
    self.count_text:SetString(tostring(#filtered) .. " / " .. tostring(#entries))
    self:BuildGrid(filtered)
    self:RefreshDetails()
end

local TECH_ICON_ATLAS = "images/inventoryimages/kei_items_ir.xml"
local TECH_CHARACTER_UPGRADES = {
    {
        prefab = "kei_protocol_slot_unlock", name = "插槽解锁",
        atlas = "images/inventoryimages/kei_protocol_slot_states.xml", image = "kei_protocol_slot_openable.tex",
    },
    {
        prefab = "kei_mini_alice_page_unlock", name = "娇小爱丽丝升级",
        atlas = "images/inventoryimages/kei_alice_slot.xml", image = "kei_alice_slot.tex",
    },
    {
        prefab = "kei_analysis_armor_upgrade", name = "虚拟护甲升级",
        atlas = "images/inventoryimages/kei_items.xml", image = "kei_analysis_cd.tex",
    },
}

local function MakeTechCharacterUpgradeRow(building)
    local row = {}
    for index, upgrade in ipairs(TECH_CHARACTER_UPGRADES) do
        row[index] = {
            id = upgrade.prefab .. ":" .. building,
            prefab = upgrade.prefab, name = upgrade.name, atlas = upgrade.atlas, image = upgrade.image,
            requirements = { building },
        }
    end
    return row
end

local TECH_LEVELS = {
    {
        building = "kei_research_center",
        left_rows = {
            {
                {
                    prefab = "kei_rotor_upgrade_mobility", anim = "icon_upgrade_mobility",
                    requirements = { "kei_research_center" },
                },
                {
                    prefab = "kei_rotor_upgrade_battery", anim = "icon_upgrade_battery",
                    requirements = { "kei_research_center" },
                },
            },
            MakeTechCharacterUpgradeRow("kei_research_center"),
            {
                { prefab = "kei_rotor_skill_resurrection", name = "苏生光束", anim = "icon_resurrection" },
                { prefab = "kei_rotor_skill_heal", name = "治愈光束", anim = "icon_heal" },
                {
                    id = "kei_rotor_skill_collect_1", prefab = "kei_rotor_skill_collect",
                    name = "收集光束 I", rank = "I", anim = "icon_collect",
                    description = "收集地面物品与巨大作物，并收入娇小爱丽丝。",
                    requirements = { "kei_research_center" },
                },
            },
        },
        right_rows = {
            {
                {
                    prefab = "kei_genetic_analysis_station",
                    atlas = TECH_ICON_ATLAS, image = "kei_genetic_analysis_station.tex",
                    requirements = { "kei_research_center" },
                },
            },
            {
                {
                    prefab = "kei_generator_wood", name = "木料发电机",
                    atlas = TECH_ICON_ATLAS, image = "kei_generator_wood.tex",
                    description = "以木料为燃料的发电设备。",
                    requirements = { "kei_research_center" },
                },
                {
                    prefab = "kei_floorlamp_bristle_blossom_item",
                    atlas = TECH_ICON_ATLAS, image = "kei_floorlamp_bristle_blossom.tex",
                    requirements = { "kei_research_center" },
                },
                {
                    prefab = "kei_data_miner", name = "数据挖掘机",
                    anim = "ui", bank = "kei_data_miner",
                    description = "用于挖掘数据的设备。",
                    requirements = { "kei_research_center" },
                },
            },
            {
                { prefab = "researchlab" },
                {
                    prefab = "kei_utilities_electric_item",
                    atlas = TECH_ICON_ATLAS, image = "kei_utilities_electric.tex",
                    requirements = { "kei_research_center" },
                },
                {
                    prefab = "kei_utilities_electric_conduct_item",
                    atlas = TECH_ICON_ATLAS, image = "kei_utilities_electric_conduct.tex",
                    requirements = { "kei_research_center", "kei_utilities_electric_item" },
                },
            },
        },
    },
    {
        building = "kei_research_center2",
        left_rows = {
            {
                {
                    id = "kei_rotor_skill_collect_2", prefab = "kei_rotor_skill_collect",
                    name = "收集光束 II", rank = "II", anim = "icon_collect",
                    description = "额外解锁范围采集作物，并收入娇小爱丽丝。",
                    requirements = { "kei_research_center2", "kei_rotor_skill_collect_1" },
                    split_top_inputs = true,
                },
            },
            MakeTechCharacterUpgradeRow("kei_research_center2"),
            {
                {
                    prefab = "kei_rotor_skill_confinement", name = "禁锢光束",
                    anim = "icon_confinement", requirements = { "kei_research_center2" },
                },
                {
                    id = "kei_rotor_skill_friendly_1", prefab = "kei_rotor_skill_friendly",
                    name = "隐匿光束 I", rank = "I",
                    anim = "icon_friendly", requirements = { "kei_research_center2" },
                },
                {
                    id = "kei_rotor_skill_nature_1", prefab = "kei_rotor_skill_nature",
                    name = "自然光束 I", rank = "I",
                    anim = "icon_nature", requirements = { "kei_research_center2" },
                },
            },
        },
        right_rows = {
            {
                { prefab = "researchlab2" },
                {
                    prefab = "kei_generator_petrol", name = "石油发电机",
                    atlas = TECH_ICON_ATLAS, image = "kei_generator_petrol.tex",
                    description = "以石油为燃料的发电设备。",
                    requirements = { "kei_research_center2" },
                },
                {
                    prefab = "kei_utilities_electric_conduct_hiwatt_item",
                    atlas = TECH_ICON_ATLAS, image = "kei_utilities_electric_conduct_hiwatt.tex",
                    requirements = { "kei_research_center2", "kei_utilities_electric_conduct_item" },
                    split_top_inputs = true,
                },
            },
            {
                {
                    prefab = "kei_electrobank",
                    atlas = TECH_ICON_ATLAS, image = "kei_electrobank.tex",
                    requirements = { "kei_research_center2" },
                },
                {
                    prefab = "kei_electrobank_charger_small_item", name = "移动电池充电机",
                    atlas = TECH_ICON_ATLAS, image = "kei_electrobank_charger_small.tex",
                    requirements = { "kei_research_center2" },
                },
                {
                    prefab = "kei_electrobank_discharger_large", name = "大型放电器",
                    atlas = TECH_ICON_ATLAS, image = "kei_electrobank_discharger_large.tex",
                    description = "移动电池用大型放电设备。",
                    requirements = { "kei_research_center2" },
                },
            },
            {
                {
                    prefab = "kei_space_heater_item",
                    atlas = TECH_ICON_ATLAS, image = "kei_space_heater.tex",
                    requirements = { "kei_research_center2" },
                },
                {
                    prefab = "kei_fanice_item",
                    atlas = TECH_ICON_ATLAS, image = "kei_fanice.tex",
                    requirements = { "kei_research_center2" },
                },
                {
                    prefab = "kei_sun_lamp_item",
                    atlas = TECH_ICON_ATLAS, image = "kei_sun_lamp.tex",
                    requirements = { "kei_research_center2" },
                },
            },
        },
    },
    {
        building = "kei_research_space",
        left_rows = {
            {
                {
                    id = "kei_rotor_skill_friendly_2", prefab = "kei_rotor_skill_friendly",
                    name = "隐匿光束 II", rank = "II", anim = "icon_friendly",
                    description = "隐匿光束的进阶研究。",
                    requirements = { "kei_research_space", "kei_rotor_skill_friendly_1" },
                    split_top_inputs = true,
                },
                {
                    id = "kei_rotor_skill_nature_2", prefab = "kei_rotor_skill_nature",
                    name = "自然光束 II", rank = "II", anim = "icon_nature",
                    description = "自然光束的进阶研究。",
                    requirements = { "kei_research_space", "kei_rotor_skill_nature_1" },
                    split_top_inputs = true,
                },
            },
            MakeTechCharacterUpgradeRow("kei_research_space"),
        },
        right_rows = {
            {
                { prefab = "researchlab4" },
                {
                    prefab = "kei_solar_panel", name = "太阳能发电机",
                    atlas = TECH_ICON_ATLAS, image = "kei_solar_panel.tex",
                    description = "利用阳光发电。",
                    requirements = { "kei_research_space" },
                },
                {
                    prefab = "kei_turbine_reef", name = "潮汐发电机",
                    atlas = TECH_ICON_ATLAS, image = "kei_turbine_reef.tex",
                    description = "利用潮汐发电。",
                    requirements = { "kei_research_space" },
                },
            },
        },
    },
    {
        building = "kei_material_research_centre",
        left_rows = { MakeTechCharacterUpgradeRow("kei_material_research_centre") },
        right_rows = {
            {
                { prefab = "researchlab3", name = "暗影操控仪" },
                {
                    prefab = "kei_generator_nuclear", name = "核能发电机",
                    atlas = TECH_ICON_ATLAS, image = "kei_generator_nuclear.tex",
                    description = "利用核能发电的设备。",
                    requirements = { "kei_material_research_centre" },
                },
            },
        },
    },
}
local TECH_TREE_ATLAS = "images/skilltree.xml"
local TECH_DETAILS_Y = -210
local TECH_DETAILS_HEIGHT = 104
local TECH_VIEW_WIDTH = 780
local TECH_VIEW_TOP = 235
local TECH_VIEW_BOTTOM = TECH_DETAILS_Y + TECH_DETAILS_HEIGHT / 2 + 8
local TECH_VIEW_HEIGHT = TECH_VIEW_TOP - TECH_VIEW_BOTTOM
local TECH_LEVEL_SPACING = 100
local TECH_RESEARCH_X = 112
local TECH_RESEARCH_COLUMN_SPACING = 72
local TECH_BRANCH_DROP = 40
local TECH_BRANCH_ROW_SPACING = 76
local TECH_NODE_SIZE = 46
local TECH_FRAME_SIZE = 56
local TECH_NODE_PADDING = TECH_FRAME_SIZE / 2 + 8

local function AddTechLink(tree, x, y, width, height)
    local link = tree:AddChild(Image("images/ui.xml", "white.tex"))
    link:ScaleToSize(width, height)
    link:SetPosition(x, y)
    link:SetTint(.45, .32, .20, .65)
    link:SetClickable(false)
    return link
end

local function LinkTechFocusVertically(above, below)
    if above ~= nil then
        above:SetFocusChangeDir(MOVE_DOWN, below)
        below:SetFocusChangeDir(MOVE_UP, above)
    end
end

local function GetTechBranchRowOffset(rows, row_count, index)
    return ((row_count - #rows) / 2 + index - 1) * TECH_BRANCH_ROW_SPACING
end

local function GetTechBranchSpan(rows, row_count)
    local span = 0
    for index, row in ipairs(rows) do
        local depth = GetTechBranchRowOffset(rows, row_count, index) + TECH_BRANCH_DROP
        if row.lower_nodes ~= nil and #row.lower_nodes > 0 then
            depth = depth + TECH_BRANCH_ROW_SPACING
        end
        span = math.max(span, depth)
    end
    return span
end

local TechPage = Class(Widget, function(self)
    Widget._ctor(self, "KeiTaskBookTechPage")

    local tree = Widget("tech_tree")
    self.tech_nodes = {}
    self.tech_branch_rails = {}
    local building_depth = TECH_LEVEL_SPACING / 2
    local last_branch_depth
    local first_building, previous_building, previous_left, previous_right
    for level, def in ipairs(TECH_LEVELS) do
        local left_rows, right_rows = def.left_rows or {}, def.right_rows or {}
        local row_count = math.max(#left_rows, #right_rows)
        local first_branch_depth = building_depth + TECH_LEVEL_SPACING / 2
        -- Keep the branch junctions alternating even when both sides have the same number of rows.
        local right_stagger = row_count > 0 and #left_rows == #right_rows and TECH_BRANCH_ROW_SPACING / 2 or 0
        last_branch_depth = first_branch_depth + math.max(
            GetTechBranchSpan(left_rows, row_count), GetTechBranchSpan(right_rows, row_count) + right_stagger)
        local next_building_depth = last_branch_depth + TECH_LEVEL_SPACING / 2

        local trunk_start = building_depth + TECH_NODE_SIZE / 2
        local trunk_end = level < #TECH_LEVELS and next_building_depth - TECH_NODE_SIZE / 2 or last_branch_depth
        AddTechLink(tree, 0, -(trunk_start + trunk_end) / 2, 3, trunk_end - trunk_start)

        local building = self:AddTechNode(tree, 0, -building_depth, def.building)
        previous_left = self:AddTechBranchRows(tree, building, first_branch_depth, -1, left_rows, row_count, previous_left)
        previous_right = self:AddTechBranchRows(tree, building, first_branch_depth + right_stagger, 1, right_rows, row_count, previous_right)
        LinkTechFocusVertically(previous_building, building)
        first_building = first_building or building
        previous_building = building
        building_depth = next_building_depth
    end
    self:AddTechPrerequisiteLinks(tree)
    tree.focus_forward = function() return self.selected_node end

    self.scroll_area = self:AddChild(TrueScrollArea({
        widget = tree,
        offset = { x = TECH_VIEW_WIDTH / 2, y = TECH_VIEW_HEIGHT / 2 },
        size = { height = last_branch_depth + TECH_NODE_PADDING },
    }, {
        x = 0, y = -TECH_VIEW_HEIGHT / 2, width = TECH_VIEW_WIDTH, height = TECH_VIEW_HEIGHT,
    }, {
        scroll_per_click = 48,
        h_offset = -32,
        v_offset = -8, -- Leave room between the lower arrow and the details frame.
    }))
    self.scroll_area:SetPosition(-TECH_VIEW_WIDTH / 2, (TECH_VIEW_TOP + TECH_VIEW_BOTTOM) / 2)
    StyleTaskBookScrollbar(self.scroll_area, self.scroll_area:GetSlideRange() + 20)
    self.focus_forward = self.scroll_area

    local details = self:AddChild(Widget("tech_details"))
    details:SetPosition(0, TECH_DETAILS_Y)
    CreateAtlasBackground(details, TECH_TREE_ATLAS, "wilson_background_text.tex", 760, TECH_DETAILS_HEIGHT)

    self.detail_name = details:AddChild(Text(HEADERFONT, 23, nil, UICOLOURS.BROWN_DARK))
    self.detail_name:SetPosition(0, 24)
    self.detail_description = details:AddChild(Text(CHATFONT, 20, nil, UICOLOURS.BROWN_DARK))
    self.detail_description:SetPosition(0, -14)
    self.detail_description:SetHAlign(ANCHOR_LEFT)
    self.detail_requirements = details:AddChild(Text(CHATFONT, 18, nil, UICOLOURS.BROWN_DARK))
    self.detail_requirements:SetPosition(0, -28)
    self.detail_requirements:Hide()

    self:SelectTechNode(first_building)
end)

local function GetTierStemInset(point)
    return point.split_top_inputs and TECH_NODE_SIZE / 3 or 0
end

local function GetTechNodeX(points, side, index)
    local column = points[index].column or (side < 0 and #points - index or index - 1)
    return side * (TECH_RESEARCH_X + column * TECH_RESEARCH_COLUMN_SPACING)
end

local function GetTechRailWidth(points, side)
    local width = 0
    for index, point in ipairs(points) do
        width = math.max(width, math.abs(GetTechNodeX(points, side, index)) - GetTierStemInset(point))
    end
    return width
end

function TechPage:AddTechBranchRows(tree, building, depth, side, rows, row_count, previous)
    for index, row in ipairs(rows) do
        local row_depth = depth + GetTechBranchRowOffset(rows, row_count, index)
        local lower_nodes = row.lower_nodes or {}
        local width = math.max(GetTechRailWidth(row, side), GetTechRailWidth(lower_nodes, side))
        if width > 0 then
            -- The lower nodes also attach directly to this rail.
            AddTechLink(tree, side * width / 2, -row_depth, width, 3)
            table.insert(self.tech_branch_rails, { x = side * width, y = -row_depth })
            previous = self:AddTechBranchNodes(tree, building, row_depth, side, row, previous, index == 1, TECH_BRANCH_DROP)
            previous = self:AddTechBranchNodes(tree, building, row_depth, side, lower_nodes, previous, false,
                TECH_BRANCH_DROP + TECH_BRANCH_ROW_SPACING)
        end
    end
    return previous
end

local function GetNearestBranchNode(nodes, x)
    local nearest, distance
    for _, node in ipairs(nodes or {}) do
        local dx = math.abs(node:GetPosition().x - x)
        if distance == nil or dx < distance then
            nearest, distance = node, dx
        end
    end
    return nearest
end

function TechPage:AddTechBranchNodes(tree, building, depth, side, points, previous, is_entry_row, drop)
    if #points == 0 then return previous end

    local nodes = {}
    local y = -depth - drop
    local stem_height = drop - TECH_NODE_SIZE / 2
    for index, point in ipairs(points) do
        local x = GetTechNodeX(points, side, index)
        local stem_x = x - side * GetTierStemInset(point)
        AddTechLink(tree, stem_x, -depth - stem_height / 2, 3, stem_height)
        nodes[index] = self:AddTechNode(tree, x, y, point.prefab, point)
    end

    local outward = side < 0 and MOVE_LEFT or MOVE_RIGHT
    local inward = side < 0 and MOVE_RIGHT or MOVE_LEFT
    local nearest = nodes[side < 0 and #nodes or 1]
    if is_entry_row then
        building:SetFocusChangeDir(outward, nearest)
    end
    nearest:SetFocusChangeDir(inward, building)
    for index, node in ipairs(nodes) do
        if index > 1 then
            nodes[index - 1]:SetFocusChangeDir(MOVE_RIGHT, node)
            node:SetFocusChangeDir(MOVE_LEFT, nodes[index - 1])
        end
        node:SetFocusChangeDir(MOVE_UP, GetNearestBranchNode(previous, node:GetPosition().x) or building)
    end
    for _, node in ipairs(previous or {}) do
        node:SetFocusChangeDir(MOVE_DOWN, GetNearestBranchNode(nodes, node:GetPosition().x))
    end
    return nodes
end

function TechPage:AddTechNode(tree, x, y, prefab, research)
    local node = tree:AddChild(ImageButton(TECH_TREE_ATLAS, "unselected.tex", "unselected_over.tex"))
    node.tech_prefab = prefab
    node.is_research = research ~= nil
    node.tech_name = research ~= nil and research.name or nil
    node.tech_description = research ~= nil and research.description or nil
    node.tech_requirements = research ~= nil and research.requirements or nil
    self.tech_nodes[research ~= nil and research.id or prefab] = node
    node:SetPosition(x, y)
    node:ForceImageSize(TECH_NODE_SIZE, TECH_NODE_SIZE)
    node.scale_on_focus = false
    node.move_on_click = false

    local icon
    if research ~= nil and research.anim ~= nil then
        icon = node:AddChild(UIAnim())
        local animstate = icon:GetAnimState()
        local bank = research.bank or "drone_icons_kei"
        animstate:SetBank(bank)
        animstate:SetBuild(research.build or bank)
        animstate:PlayAnimation(research.anim, false)
        if bank == "drone_icons_kei" then
            animstate:Hide("mouseover")
        end
        if not FitUIAnim(icon, animstate, 36, 36, 0, 0) then
            icon:SetScale(.4)
        end
    else
        local texture = research ~= nil and research.image or prefab .. ".tex"
        local atlas = research ~= nil and (research.atlas or GetInventoryItemAtlas(texture)) or TECH_ICON_ATLAS
        icon = node:AddChild(Image(atlas, texture))
        icon:ScaleToSize(36, 36)
    end
    icon:SetClickable(false)

    node.selection_frame = node:AddChild(Image(TECH_TREE_ATLAS, "frame.tex"))
    node.selection_frame:ScaleToSize(TECH_FRAME_SIZE, TECH_FRAME_SIZE)
    node.selection_frame:SetClickable(false)
    node.selection_frame:Hide()

    if research ~= nil and research.rank ~= nil then
        local badge = node:AddChild(Image("images/ui.xml", "white.tex"))
        badge:ScaleToSize(20, 16)
        badge:SetPosition(13, -15)
        badge:SetTint(.18, .13, .09, .95)
        badge:SetClickable(false)
        local rank = node:AddChild(Text(HEADERFONT, 14, research.rank, UICOLOURS.GOLD))
        rank:SetPosition(13, -15)
        rank:SetClickable(false)
    end

    node:SetOnClick(function() self:SelectTechNode(node) end)
    node:SetOnGainFocus(function()
        if TheInput:ControllerAttached() then
            self:SelectTechNode(node)
            self:ScrollToDepth(-y)
        end
    end)
    return node
end

local function AddTechPrerequisiteLink(tree, x, y, width, height)
    local link = AddTechLink(tree, x, y, width, height)
    link:SetTint(.24, .145, .065, .95)
    link:MoveToBack()
    return link
end

local function AddVerticalTechPrerequisiteLink(tree, x, start_y, end_y, rails)
    local bottom, top = math.min(start_y, end_y), math.max(start_y, end_y)
    local crossings = {}
    for _, rail in ipairs(rails) do
        if x * rail.x > 0 and math.abs(x) <= math.abs(rail.x) and bottom < rail.y and rail.y < top then
            table.insert(crossings, rail.y)
        end
    end
    table.sort(crossings)

    local function AddSegment(from_y, to_y)
        if from_y < to_y then
            AddTechPrerequisiteLink(tree, x, (from_y + to_y) / 2, 3, to_y - from_y)
        end
    end

    -- Leave a gap at crossings so the tier rail and prerequisite line don't look joined.
    for _, y in ipairs(crossings) do
        AddSegment(bottom, y - 5)
        bottom = y + 5
    end
    AddSegment(bottom, top)
end

function TechPage:AddTechPrerequisiteLinks(tree)
    for _, node in pairs(self.tech_nodes) do
        for _, id in ipairs(node.tech_requirements or {}) do
            local prerequisite = self.tech_nodes[id]
            if prerequisite ~= nil and prerequisite.is_research then
                local from, to = prerequisite:GetPosition(), node:GetPosition()
                local dx = to.x - from.x
                local mid_x = (from.x + to.x) / 2
                if from.y == to.y then
                    AddTechPrerequisiteLink(tree, mid_x, from.y, math.abs(dx) - TECH_NODE_SIZE, 3)
                else
                    local start_y = from.y - TECH_NODE_SIZE / 2
                    local end_y = to.y + TECH_NODE_SIZE / 2
                    if dx == 0 then
                        AddVerticalTechPrerequisiteLink(tree, mid_x, start_y, end_y, self.tech_branch_rails)
                    else
                        local dy = end_y - start_y
                        local mid_y = (start_y + end_y) / 2
                        local link = AddTechPrerequisiteLink(tree, mid_x, mid_y, math.sqrt(dx * dx + dy * dy), 3)
                        link:SetRotation(-math.atan2(dy, dx) / DEGREES)
                    end
                    prerequisite:SetFocusChangeDir(MOVE_DOWN, node)
                    node:SetFocusChangeDir(MOVE_UP, prerequisite)
                end
            end
        end
    end
end

function TechPage:SelectTechNode(node)
    if self.selected_node == node then return end
    if self.selected_node ~= nil then
        self.selected_node.selection_frame:Hide()
    end

    self.selected_node = node
    node.selection_frame:Show()
    local prefab = node.tech_prefab
    local key = prefab:upper()
    local description = node.tech_description
        or (node.is_research and STRINGS.RECIPE_DESC[key] or STRINGS.CHARACTERS.GENERIC.DESCRIBE[key])
    self.detail_name:SetString(node.tech_name or TaskBook.GetPrefabName(prefab))
    local requirements = {}
    for _, id in ipairs(node.tech_requirements or {}) do
        local prerequisite = self.tech_nodes[id]
        if prerequisite ~= nil then
            table.insert(requirements, prerequisite.tech_name or TaskBook.GetPrefabName(prerequisite.tech_prefab))
        end
    end
    local has_requirements = #requirements > 0
    self.detail_description:SetPosition(0, has_requirements and -2 or -14)
    self.detail_description:SetMultilineTruncatedString(description or "", has_requirements and 1 or 2, 650, nil, nil, true, 14)
    if has_requirements then
        self.detail_requirements:SetMultilineTruncatedString(
            "需全部解锁：" .. table.concat(requirements, "、"), 1, 650, nil, nil, true, 14)
        self.detail_requirements:Show()
    else
        self.detail_requirements:Hide()
    end
end

function TechPage:ScrollToDepth(depth)
    local area = self.scroll_area
    local min_scroll = math.max(0, depth + TECH_NODE_PADDING - TECH_VIEW_HEIGHT)
    local max_scroll = math.min(area.scroll_pos_end, depth - TECH_NODE_PADDING)
    local target = math.clamp(area.target_scroll_pos, min_scroll, max_scroll)
    area:Scroll(target - area.target_scroll_pos)
end

local TASK_BOOK_WIDTH = 900
local TASK_BOOK_HEIGHT = 550
local TASK_BOOK_TAB_SCALE = .7
local TASK_BOOK_TAB_BASE_WIDTH = 228
local TASK_BOOK_TAB_STEP_SHRINK = 16
local TASK_BOOK_TAB_MIN_WIDTH = 90
local TASK_BOOK_TAB_OVERLAP = 22
local TASK_BOOK_TAB_MAX_TOTAL_WIDTH = TASK_BOOK_WIDTH * 0.8
local TASK_BOOK_TAB_Y = 285
local TASK_BOOK_TABS = {
    { label = "状态", build_page = function(owner) return TaskPage(owner) end },
    { label = "任务", build_page = function(owner) return TaskListPage(owner) end },
    { label = "数据", build_page = function(owner) return DataPage(owner) end },
    { label = "科技", build_page = function() return TechPage() end },
}

local function GetTabLayout(tabs)
    local count = #tabs
    if count <= 0 then
        return TASK_BOOK_TAB_SCALE, 0
    end

    local tab = tabs[1]
    local raw_w = tab ~= nil and tab.image ~= nil and tab.image.GetSize ~= nil
        and select(1, tab.image:GetSize()) or nil
    local max_budget_width = count > 1
        and (TASK_BOOK_TAB_MAX_TOTAL_WIDTH + (count - 1) * TASK_BOOK_TAB_OVERLAP) / count
        or TASK_BOOK_TAB_MAX_TOTAL_WIDTH
    local desired_width = TASK_BOOK_TAB_BASE_WIDTH - math.max(count - 1, 0) * TASK_BOOK_TAB_STEP_SHRINK
    local target_width = math.max(TASK_BOOK_TAB_MIN_WIDTH, math.min(desired_width, max_budget_width))

    local scale_x = TASK_BOOK_TAB_SCALE
    local tab_width = target_width
    if raw_w ~= nil and raw_w > 0 then
        local natural_width = raw_w * TASK_BOOK_TAB_SCALE
        if natural_width < target_width then
            tab_width = natural_width
        else
            scale_x = target_width / raw_w
        end
    end

    local spacing = tab_width - TASK_BOOK_TAB_OVERLAP
    if count > 1 then
        local max_spacing = (TASK_BOOK_TAB_MAX_TOTAL_WIDTH - tab_width) / (count - 1)
        spacing = math.min(spacing, max_spacing)
    end
    return scale_x, spacing
end

local KeiTaskBookWidget = Class(Widget, function(self, owner, initial_tab)
    Widget._ctor(self, "KeiTaskBookWidget")
    self.owner = owner
    self.root = self:AddChild(Widget("root"))
    local tab_root = self.root:AddChild(Widget("tab_root"))
    local backdrop = self.root:AddChild(Image(ATLAS, "quagmire_recipe_menu_bg.tex"))
    backdrop:ScaleToSize(TASK_BOOK_WIDTH, TASK_BOOK_HEIGHT)
    self.tabs = {}
    for index, def in ipairs(TASK_BOOK_TABS) do
        local tab = tab_root:AddChild(ImageButton(ATLAS, "quagmire_recipe_tab_inactive.tex", nil, nil, nil, "quagmire_recipe_tab_active.tex"))
        tab:SetText(def.label)
        tab:SetTextSize(22)
        tab:SetFont(HEADERFONT)
        tab:SetTextColour(UICOLOURS.GOLD)
        tab:SetTextFocusColour(UICOLOURS.GOLD)
        tab:SetTextSelectedColour(UICOLOURS.GOLD)
        tab.text:SetPosition(0, -2)
        tab.clickoffset = Vector3(0, 5, 0)
        tab:SetOnClick(function() self:SelectTab(index) end)
        tab:MoveToBack()
        self.tabs[index] = tab
    end

    local tab_offset = #self.tabs / 2
    local tab_scale_x, tab_spacing = GetTabLayout(self.tabs)
    for index, tab in ipairs(self.tabs) do
        tab:SetFocusScale(tab_scale_x, TASK_BOOK_TAB_SCALE)
        tab:SetNormalScale(tab_scale_x, TASK_BOOK_TAB_SCALE)
        tab:SetPosition((index - tab_offset - 0.5) * tab_spacing, TASK_BOOK_TAB_Y)
    end
    self:SelectTab(initial_tab or (owner ~= nil and owner._kei_taskbook_selected_tab) or 1)
end)

function KeiTaskBookWidget:SelectTab(index)
    index = math.clamp(tonumber(index) or 1, 1, #self.tabs)
    self._tab_selection_revision = (self._tab_selection_revision or 0) + 1
    if self.last_selected ~= nil then self.last_selected:Unselect() end
    self.last_selected = self.tabs[index]
    self.selected_tab = index
    if self.owner ~= nil then
        self.owner._kei_taskbook_selected_tab = index
    end
    self.last_selected:Select()
    self.last_selected:MoveToFront()
    if self.panel ~= nil then self.panel:Kill() end
    local def = TASK_BOOK_TABS[index]
    self.panel = def ~= nil and self.root:AddChild(def.build_page(self.owner)) or nil
    self.focus_forward = self.panel
end

return KeiTaskBookWidget
