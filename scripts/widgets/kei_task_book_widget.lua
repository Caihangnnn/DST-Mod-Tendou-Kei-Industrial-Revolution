local ImageButton = require "widgets/imagebutton"
local Image = require "widgets/image"
local Widget = require "widgets/widget"
local Text = require "widgets/text"
local UIAnim = require "widgets/uianim"
local Skin = require "widgets/kei_task_book_skin"
local TrueScrollArea = require "widgets/truescrollarea"
local TEMPLATES = require "widgets/redux/templates"
local PlayerAvatarPortrait = require "widgets/redux/playeravatarportrait"
local TaskBook = require "kei/taskbook/defs"
local ClientSettings = require "kei/client_settings"
local MiniAlice = require "kei/mini_alice"
local ProtocolContainers = require "kei/protocols/containers"
local MusicAPI = _G.TENDOU_KEI_MUSIC

local ATLAS = Skin.atlas

local KEI_SKIN_OPTIONS = {
    { skin = "kei_none", name = "新生" },
    { skin = "kei_skin_decagrammaton", name = "十字神名" },
    { skin = "kei_skin_rulutieh", name = "露露缇耶" },
    { skin = "kei_skin_ema", name = "艾玛" },
    { skin = "kei_skin_whalemaid", name = "DS娘" },
    { skin = "kei_skin_izumi_konata", name = "泉此方" },
    { skin = "kei_skin_suzumiya_haruhi", name = "凉宫春日" },
}
local KEI_SKIN_INDEX = {
    kei_none = 1,
    kei_skin_decagrammaton = 2,
    kei_skin_rulutieh = 3,
    kei_skin_ema = 4,
    kei_skin_whalemaid = 5,
    kei_skin_izumi_konata = 6,
    kei_skin_suzumiya_haruhi = 7,
}
local KEI_PORTRAIT_FACINGS = {
    FACING_DOWN,
    FACING_RIGHT,
    FACING_UP,
}

local MUSIC_RULE_LABELS = {
    sequence = "顺序播放",
    random = "随机播放",
    loop = "循环播放",
}

local function SetKeycapText(button, label)
    button:SetText(label)
    local width = button.text:GetRegionSize()
    button.text:SetScale(math.min(1, 46 / math.max(1, width)))
end

local function GetOwnerSkinName(owner)
    if owner == nil or owner.userid == nil or TheNet == nil then
        return "kei_none"
    end

    local client_data = TheNet:GetClientTableForUser(owner.userid)
    local skin_name = client_data ~= nil and client_data.base_skin or nil
    return type(skin_name) == "string" and skin_name ~= "" and skin_name or "kei_none"
end

local function CreatePortraitArrow(parent, x, y, is_left, size)
    local button = Skin.Button(parent, is_left and "arrow_left" or "arrow_right", size, size)
    button:SetPosition(x, y)
    return button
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

local function AddGridPanels(page)
    Skin.Panel(page, 454, 496, -194, -7)
    page.gridroot = page:AddChild(Widget("grid_root"))
    page.gridroot:SetPosition(-189, -40)
    page.details_root = page:AddChild(Widget("details_root"))
    page.details_root:SetPosition(231, 0)
    Skin.Panel(page.details_root, 384, 496, 0, -7)
end

local function AddCounter(page, label, x)
    local title = page:AddChild(Skin.Label(NEWFONT, 17, label, Skin.muted))
    title:SetPosition(x, 215)
    Skin.Divider(page, 64, x, 201)
    local value = page:AddChild(Text(CODEFONT, 23, "0", Skin.accent))
    value:SetPosition(x, 184)
    return value
end

local function AddFilter(root, label, options, y, changed)
    local caption = root:AddChild(Skin.Label(NEWFONT, 17, label, Skin.ink))
    caption:SetRegionSize(80, 25)
    caption:SetHAlign(ANCHOR_RIGHT)
    caption:SetPosition(-7, y)
    local spinner = Skin.Spinner(root, options, "field_filter", 142, 25)
    spinner:SetPosition(116, y)
    spinner:SetOnChangedFn(changed)
end

local function BuildBookGrid(page, entries, ctor, apply)
    page.grid = page.gridroot:AddChild(TEMPLATES.ScrollingGrid(entries, {
        context = {}, widget_width = 78, widget_height = 78, force_peek = true,
        num_visible_rows = 5, num_columns = 5, item_ctor_fn = ctor, apply_fn = apply,
        scrollbar_offset = 17, scrollbar_height_offset = -60,
    }))
    page.grid:SetPosition(-16, 0)
    Skin.Scrollbar(page.grid)
    local _, height = page.grid:GetScrollRegionSize()
    if page.grid_border_top == nil then
        page.grid_border_top = Skin.Divider(page.gridroot, 390)
        page.grid_border_bottom = Skin.Divider(page.gridroot, 390)
    end
    page.grid_border_top:SetPosition(-16, height / 2 + 1)
    page.grid_border_bottom:SetPosition(-16, -height / 2)
    page.spinner_root:SetPosition(0, height / 2 - 2)
end

local function CreateEntryCell(page, index)
    local cell = Widget("kei_book_cell_" .. index)
    cell.root = Skin.Button(cell, "tile", 72, 72)
    cell.icon = cell.root:AddChild(Image(ATLAS, "icon_unknown.tex"))
    cell.icon:SetClickable(false)
    cell.stripe = Skin.Art(cell.root, "stripe", 30, 4, -10, -28)
    cell.focus_forward = cell.root
    cell:SetOnGainFocus(function()
        if page.grid then page.grid:OnWidgetFocus(cell) end
    end)
    cell.root:SetOnClick(function()
        if cell.data == nil then return end
        page.selected_id = cell.data.id
        for _, visible in ipairs(page.grid:GetListWidgets()) do
            Skin.SetSelected(visible.root, visible.data ~= nil and visible.data.id == page.selected_id)
        end
        page:RefreshDetails()
    end)
    return cell
end

local function ShowEmptyDetails(parent, icon, message)
    Skin.Icon(parent, icon, 50, 0, 23, Skin.muted)
    local label = parent:AddChild(Skin.Label(NEWFONT, 19, message, Skin.muted))
    label:SetPosition(0, -29)
end

local TASK_RARITY_COLOURS = { Skin.rarity.white, Skin.rarity.blue, Skin.rarity.gold }

local CREATURE_MARK_DEFS = {
    {
        key = "encountered",
        label = "已遭遇",
        text_width = 45,
        icon = "encounter",
        done_hover = "已遭遇：拒绝任务时有33%的概率出现并攻击你",
        todo_hover = "未遭遇：拒绝任务时不会出现该生物",
    },
    {
        key = "scanned",
        label = "已扫描",
        text_width = 45,
        icon = "scan",
        done_hover = "已扫描：曾用无人机调查光束扫描过该生物",
        todo_hover = string.format("用调查光束连续照射该生物 %g 秒即可记录", TUNING.KEI_ROTOR_SURVEY_DURATION or 10),
    },
    {
        key = "witnessed_death",
        label = "目击死亡",
        text_width = 60,
        icon = "death",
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
    AddGridPanels(self)
    self.completed_count_text = AddCounter(self, "累计完成", -357)
    self.count_text = AddCounter(self, "当前任务", -272)
    self.spinner_root = self.gridroot:AddChild(Widget("filters"))
    AddFilter(self.spinner_root, "排序", {
        { text = "稀有度", data = "rarity" },
        { text = "未完成", data = "active" },
    }, 56, function(data) self.sort_mode = data self:RefreshEntries(true) end)
    AddFilter(self.spinner_root, "筛选条件", {
        { text = "全部", data = "all" },
        { text = "未完成", data = "active" },
        { text = "可提交", data = "submittable" },
        { text = "已完成", data = "completed" },
    }, 28, function(data) self.filter_mode = data self:RefreshEntries(true) end)
end

function TaskListPage:BuildGrid(entries)
    if self.grid ~= nil then self.grid:Kill() end
    local function CellCtor(_, index)
        local cell = CreateEntryCell(self, index)
        cell.animal = cell.root:AddChild(UIAnim())
        cell.animal:SetClickable(false)
        return cell
    end
    local function ApplyCell(_, cell, data)
        cell.data = data
        if data == nil then cell:Hide() return end
        cell:Show()
        Skin.SetSelected(cell.root, data.id == self.selected_id)
        local visual = data.visual
        local visual_key = data._visual_key or table.concat({
            data.id, data.atlas or "", data.texture or "",
            tostring(visual ~= nil and visual.bank or ""), visual ~= nil and visual.build or "",
            tostring(visual ~= nil and visual.facing or ""), visual ~= nil and visual.anim or "",
        }, "\t")
        if cell._visual_key ~= visual_key then
            cell._visual_key = visual_key
            if ShowTaskAnimal(cell.animal, visual, 51, 49, 0, 2) then
                cell.icon:Hide()
            else
                cell.icon:Show()
                cell.icon:SetTexture(data.atlas or ATLAS, data.texture or "icon_unknown.tex")
                cell.icon:ScaleToSize(52, 52)
            end
        end
        local meta_key = tostring(data.rarity) .. "\t" .. data.target_name .. "\t" .. data.status
        if cell._meta_key ~= meta_key then
            cell._meta_key = meta_key
            cell.stripe:SetTint(unpack(TASK_RARITY_COLOURS[data.rarity] or Skin.rarity.white))
            Skin.Hint(cell.root, data.target_name .. "\n" .. data.status)
        end
    end
    BuildBookGrid(self, entries, CellCtor, ApplyCell)
end

function TaskListPage:UpdateCreatureMarkControls(selected)
    if selected == nil or self.details_selected_id ~= selected.id then return end
    local marks = selected.marks or {}
    for _, entry in ipairs(self.creature_mark_entries or {}) do
        local done = marks[entry.def.key] == true
        entry.status_icon:SetTexture(ATLAS, done and "icon_done.tex" or "icon_pending.tex")
        entry.status_icon:ScaleToSize(15, 15)
        entry.icon:SetTint(unpack(done and Skin.accent or Skin.muted))
        entry.label:SetColour(done and Skin.ink or Skin.muted)
        Skin.Hint(entry.hit, done and entry.def.done_hover or entry.def.todo_hover)
    end
end

local function SetDetailText(label, value, width, height)
    label:SetRegionSize(0, 0)
    label:SetTruncatedString(value, width, nil, true)
    label:SetRegionSize(width, height)
end

function TaskListPage:UpdateOfferControls(selected)
    if selected == nil or self.details_selected_id ~= selected.id then return end

    self:UpdateCreatureMarkControls(selected)

    for shares, choice in pairs(self.offer_choices or {}) do
        local selected_choice = selected.offer ~= nil and selected.offer.shares == shares
        Skin.SetSelected(choice, selected_choice)
        if selected.completed then choice:Disable() else choice:Enable() end
        local offer = selected.offers[shares]
        if offer and selected.offer then
            Skin.Hint(choice, "提交 " .. tostring(offer.submit_count) .. " 个 " .. selected.offer.submit_name)
        end
    end

    if self.submit_button ~= nil then
        if selected.completed or not selected.can_submit then self.submit_button:Disable() else self.submit_button:Enable() end
    end

    if self.status_text ~= nil then
        self.status_text:SetString(selected.status)
        self.status_text:SetColour(selected.completed and Skin.success or (selected.can_submit and Skin.accent or Skin.muted))
    end

    local offer = selected.offer
    if offer and self.wanted_icon then
        local atlas, texture = TaskBook.GetPrefabIcon(offer.submit_prefab)
        self.wanted_icon:SetTexture(atlas or ATLAS, texture or "icon_unknown.tex")
        self.wanted_icon:ScaleToSize(42, 42)
        SetDetailText(self.wanted_name, offer.submit_name .. " ×" .. tostring(offer.submit_count), 138, 27)
        Skin.Hint(self.wanted_icon, offer.submit_name)
    end
    if self.reward_grid then
        self.reward_grid:SetItemsData(selected.reward_preview)
    end
end

local function DetailLabel(parent, value, size, x, y, width, colour)
    local label = parent:AddChild(Skin.Label(NEWFONT, size, nil, colour or Skin.ink))
    SetDetailText(label, value, width, size + 6)
    label:SetHAlign(ANCHOR_LEFT)
    label:SetPosition(x, y)
    label:SetClickable(false)
    return label
end

function TaskListPage:CreateRewardGrid(rewards)
    local parent = self.details_content
    if #rewards == 0 then
        DetailLabel(parent, "暂无可预览的奖励", 17, 0, -32, 328, Skin.muted)
        return
    end

    local wide = #rewards == 1
    local columns = wide and 1 or 2
    local width = wide and 328 or 146
    local row_height = wide and 60 or 44
    local icon_size = wide and 34 or 26
    local label_width = wide and 183 or width - 52
    local rows = math.min(2, math.ceil(#rewards / columns))
    local function CreateCard()
        local card = Widget("task_reward")
        card.face = Skin.Art(card, wide and "reward_wide" or "reward_half", width, wide and 54 or 40)
        card.face:SetClickable(true)
        card.icon = Skin.Art(card, "icon_unknown", icon_size, icon_size, (wide and 27 or 21) - width / 2, 0)
        card.label = DetailLabel(card, "", wide and 20 or 17, wide and -21 or 18, wide and 0 or 8, label_width)
        if wide then
            card.caption = card:AddChild(Skin.Label(NEWFONT, 14, "", Skin.muted))
            card.caption:SetPosition(120, 10)
            card.caption:SetClickable(false)
            card.value = card:AddChild(Text(CODEFONT, 20, "", Skin.accent))
            card.value:SetPosition(120, -9)
            card.value:SetClickable(false)
        else
            card.value = DetailLabel(card, "", 15, 18, -9, label_width, Skin.accent)
        end
        card.focus_forward = card.face
        card:SetOnGainFocus(function()
            if self.reward_grid then self.reward_grid:OnWidgetFocus(card) end
        end)
        return card
    end
    local function ApplyReward(_, card, reward)
        if not reward then
            card.face:ClearFocus()
            card:Hide()
            return
        end
        card:Show()
        local name = TaskBook.GetPrefabName(reward.prefab)
        local atlas, texture = TaskBook.GetPrefabIcon(reward.prefab)
        card.icon:SetTexture(atlas or ATLAS, texture or "icon_unknown.tex")
        card.icon:ScaleToSize(icon_size, icon_size)
        SetDetailText(card.label, name, label_width, wide and 26 or 23)
        if card.caption then card.caption:SetString(reward.is_food and "数量" or "概率") end
        local chance = reward.reward_chance or 0
        card.value:SetString(reward.is_food and "×" .. tostring(reward.count) or
            (chance > 0 and chance < .005 and "<1%" or tostring(math.floor(chance * 100 + .5)) .. "%"))
        Skin.Hint(card.face, name)
    end
    self.reward_grid = parent:AddChild(TEMPLATES.ScrollingGrid(rewards, {
        widget_width = width + 6, widget_height = row_height, num_visible_rows = rows, num_columns = columns,
        peek_percent = 0, item_ctor_fn = CreateCard, apply_fn = ApplyReward,
        scrollbar_offset = 13, scrollbar_height_offset = rows == 1 and 26 or -8, allow_bottom_empty_row = true,
    }))
    self.reward_grid:SetPosition(wide and 0 or -11, -2 - rows * row_height / 2)
    if #rewards > rows * columns then Skin.Scrollbar(self.reward_grid, nil, true) end
end

local function GetDetailSignature(entry)
    if entry == nil then return "" end
    local visual = entry.visual or {}
    return table.concat({
        entry.id, entry.target_prefab or "", tostring(visual.bank or ""), visual.build or "",
        tostring(visual.facing or ""), visual.anim or "", tostring(#(entry.reward_preview or {})),
        tostring(entry.offer ~= nil), tostring(entry.offers[1] and entry.offers[1].submit_count),
        tostring(entry.offers[2] and entry.offers[2].submit_count), tostring(entry.offers[3] and entry.offers[3].submit_count),
    }, "\t")
end

function TaskListPage:RefreshDetails()
    if self.details_content ~= nil then self.details_content:Kill() end
    self.details_content = self.details_root:AddChild(Widget("task_details"))
    self.creature_mark_entries = nil
    self.offer_choices = nil
    self.submit_button = nil
    self.status_text = nil
    self.wanted_icon, self.wanted_name, self.reward_grid = nil, nil, nil
    local selected
    for _, entry in ipairs(self.entries or {}) do
        if entry.id == self.selected_id then selected = entry break end
    end
    if selected == nil then
        self.detail_signature = ""
        self.details_selected_id = nil
        ShowEmptyDetails(self.details_content, "tasks", "暂无符合条件的任务")
        return
    end
    self.detail_signature = GetDetailSignature(selected)
    self.details_selected_id = selected.id

    local card = self.details_content
    DetailLabel(card, selected.target_name, 27, -44, 212, 246)
    Skin.Art(card, "task_status", 67, 22, 132, 212)
    self.status_text = card:AddChild(Skin.Label(NEWFONT, 16, selected.status, Skin.ink))
    self.status_text:SetPosition(132, 212)
    self.creature_mark_entries = {}
    local mark_icon_size = 18
    local mark_status_size = 15
    local mark_inner_gap = 2
    local sum_mark_width = 0
    for index, def in ipairs(CREATURE_MARK_DEFS) do
        local slot = self.details_content:AddChild(Widget("creature_mark_" .. def.key))

        local icon = Skin.Icon(slot, def.icon, mark_icon_size)

        local label = slot:AddChild(Skin.Label(NEWFONT, 15, def.label, Skin.ink))
        local measured_w = label.GetRegionSize ~= nil and label:GetRegionSize() or nil
        local label_w = (type(measured_w) == "number" and measured_w > 0) and measured_w or def.text_width
        local item_w = mark_icon_size + mark_inner_gap + label_w + mark_inner_gap + mark_status_size

        icon:SetPosition(-item_w / 2 + mark_icon_size / 2, 0)
        label:SetPosition(-item_w / 2 + mark_icon_size + mark_inner_gap + label_w / 2, 0)

        local status_icon = slot:AddChild(Image(ATLAS, "icon_pending.tex"))
        status_icon:ScaleToSize(12, 12)
        status_icon:SetPosition(item_w / 2 - mark_status_size / 2, 0)

        local hit = slot:AddChild(Image(ATLAS, "pixel.tex"))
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
        entry.slot:SetPosition(mark_cursor_x + entry.width / 2, 176)
        mark_cursor_x = mark_cursor_x + entry.width + mark_gap
    end

    Skin.Divider(card, 336, 0, 151)
    Skin.Art(card, "task_exchange", 336, 100, 0, 85)
    local animal = card:AddChild(UIAnim())
    animal:SetClickable(false)
    if not ShowTaskAnimal(animal, selected.visual, 73, 73, -105, 85) then
        local target_atlas, target_texture = TaskBook.GetScrapbookPrefabIcon(selected.target_prefab)
        local target_icon = card:AddChild(Image(target_atlas or ATLAS, target_texture or "icon_unknown.tex"))
        target_icon:ScaleToSize(68, 68)
        target_icon:SetPosition(-105, 85)
        Skin.Hint(target_icon, selected.target_name)
    end
    if selected.offer ~= nil then
        self.wanted_icon = card:AddChild(Image(ATLAS, "icon_unknown.tex"))
        self.wanted_icon:SetPosition(-8, 85)
        DetailLabel(card, "需求物品", 16, 91, 101, 138, Skin.muted)
        self.wanted_name = DetailLabel(card, "", 21, 91, 77, 138)
    end

    DetailLabel(card, "可能获得", 20, 0, 15, 328)
    self:CreateRewardGrid(selected.reward_preview or {})
    Skin.Divider(card, 336, 0, -111)
    if selected.offer ~= nil then
        DetailLabel(card, "交付数量", 18, -107, -143, 114)
        local refuse = Skin.Button(card, "decline", 74, 32, "拒绝", 18)
        refuse:SetPosition(-128, -205)
        Skin.Hint(refuse, "放弃该任务，有机会激怒它")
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
            local choice = Skin.Button(card, "amount", 46, 28, tostring(offer.submit_count), 18)
            choice:SetFont(CODEFONT)
            choice:SetDisabledFont(CODEFONT)
            choice:SetPosition(81 + (shares - 2) * 56, -143)
            choice:SetOnClick(function()
                if MOD_RPC ~= nil and MOD_RPC.TendouKei ~= nil and MOD_RPC.TendouKei.SetTaskShares ~= nil then
                    SendModRPCToServer(MOD_RPC.TendouKei.SetTaskShares, selected.id, shares)
                end
            end)
            self.offer_choices[shares] = choice
        end
    end
    local submit = Skin.Button(card, "action_submit", 110, 32, "提交", 19)
    submit:SetPosition(109, -205)
    submit:SetOnClick(function()
        if MOD_RPC ~= nil and MOD_RPC.TendouKei ~= nil and MOD_RPC.TendouKei.SubmitTask ~= nil then
            SendModRPCToServer(MOD_RPC.TendouKei.SubmitTask, selected.id)
        end
    end)
    self.submit_button = submit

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
    self.details_root:SetPosition(216, 0)
    Skin.Panel(self.details_root, 423, 434, 0, 24)
    self.settings_root = self:AddChild(Widget("client_settings_root"))
    self.settings_root:SetPosition(-215, 0)
    Skin.Panel(self.settings_root, 423, 434, 0, 24)

    local settings_title = self.settings_root:AddChild(Skin.Label(NEWFONT, 24, "快捷键设定", Skin.ink))
    settings_title:SetPosition(-135, 214)
    local feedback_text = self.settings_root:AddChild(Skin.Label(NEWFONT, 15, "天童凯伊bug反馈Q群: 711300573", Skin.muted))
    feedback_text:SetRegionSize(251, 24)
    feedback_text:SetHAlign(ANCHOR_RIGHT)
    feedback_text:SetPosition(64, 214)
    Skin.Divider(self.settings_root, 380, 0, 195)

    local function CreateCycleButton(y)
        local button = Skin.Button(self.settings_root, "setting_cycle", 81, 32, nil, 18)
        button:SetPosition(151, y)
        button.text:SetPosition(-9, 0)
        return button
    end

    self.key_buttons = {}
    local function AddKeyBinding(label, action, y)
        local text = self.settings_root:AddChild(Skin.Label(NEWFONT, 18, label, Skin.ink))
        text:SetRegionSize(94, 30)
        text:SetHAlign(ANCHOR_LEFT)
        text:SetPosition(-143, y)
        local button = Skin.Button(self.settings_root, "keycap", 81, 32, nil, 18)
        button:SetPosition(-51, y)
        Skin.Icon(button, "status_" .. action, 17, -25, 1, Skin.white)
        button.text:SetPosition(11, 1)
        local key_font = Skin.Font(CODEFONT)
        button:SetFont(key_font)
        button:SetDisabledFont(key_font)
        Skin.Hint(button, "点击绑定")
        button:SetOnClick(function()
            SetKeycapText(button, "按下按键")
            ClientSettings:BeginCapture(action, function()
                if self.inst:IsValid() then
                    self:RefreshClientSettings()
                end
            end)
        end)
        self.key_buttons[action] = button
    end

    AddKeyBinding("冰火", "flame", 168)
    AddKeyBinding("无人机轮盘", "rotor", 125)
    AddKeyBinding("无人机驾驶", "rotor_pilot", 82)
    AddKeyBinding("冒险手记", "task_book", 39)

    local alice_display_mode_button = CreateCycleButton(168)
    alice_display_mode_button:SetOnClick(function()
        ClientSettings:CycleMiniAliceDisplayMode()
    end)
    self.mini_alice_display_mode_button = alice_display_mode_button
    local alice_display_mode_label = self.settings_root:AddChild(Skin.Label(
        NEWFONT,
        19,
        "爱丽丝格子",
        Skin.ink
    ))
    alice_display_mode_label:SetRegionSize(94, 30)
    alice_display_mode_label:SetHAlign(ANCHOR_LEFT)
    alice_display_mode_label:SetPosition(55, 168)

    local alice_fusion_pages_button = CreateCycleButton(125)
    alice_fusion_pages_button:SetOnClick(function()
        ClientSettings:CycleMiniAliceFusionPages()
    end)
    self.mini_alice_fusion_pages_button = alice_fusion_pages_button
    local alice_fusion_pages_label = self.settings_root:AddChild(Skin.Label(
        NEWFONT,
        19,
        "融合页数",
        Skin.ink
    ))
    alice_fusion_pages_label:SetRegionSize(94, 30)
    alice_fusion_pages_label:SetHAlign(ANCHOR_LEFT)
    alice_fusion_pages_label:SetPosition(55, 125)

    local alice_mode_button = CreateCycleButton(82)
    alice_mode_button:SetOnClick(function()
        ClientSettings:CycleMiniAliceArrowMode()
    end)
    self.mini_alice_arrow_mode_button = alice_mode_button
    local alice_mode_label = self.settings_root:AddChild(Skin.Label(
        NEWFONT,
        19,
        "爱丽丝翻页",
        Skin.ink
    ))
    alice_mode_label:SetRegionSize(94, 30)
    alice_mode_label:SetHAlign(ANCHOR_LEFT)
    alice_mode_label:SetPosition(55, 82)

    local priority_title = self.settings_root:AddChild(Skin.Label(NEWFONT, 18, "右键优先级（重新装备 CD 后生效）", Skin.ink))
    priority_title:SetPosition(0, -5)
    Skin.Divider(self.settings_root, 380, 0, -22)
    self.priority_spinners = {}
    local priority_options = {
        { text = "格挡", data = "guard" },
        { text = "跳劈", data = "leap" },
        { text = "冲刺", data = "dash" },
    }
    for index = 1, 3 do
        local label = self.settings_root:AddChild(Skin.Label(NEWFONT, 18, "优先级 " .. tostring(index), Skin.ink))
        label:SetRegionSize(130, 28)
        label:SetHAlign(ANCHOR_LEFT)
        label:SetPosition(-116, -54 - (index - 1) * 48)
        local spinner = Skin.Spinner(self.settings_root, priority_options, "field_priority", 154, 29)
        spinner:SetPosition(93, -54 - (index - 1) * 48)
        spinner:SetOnChangedFn(function(value)
            if not self.updating_client_settings then
                ClientSettings:SetPrioritySlot(index, value)
            end
        end)
        self.priority_spinners[index] = spinner
    end

    self.status_values_root = self.details_root:AddChild(Widget("status_values_root"))
    local function AddStatusValue(label, y)
        local label_text = self.status_values_root:AddChild(Skin.Label(NEWFONT, 24, label, Skin.ink))
        label_text:SetRegionSize(70, 32)
        label_text:SetHAlign(ANCHOR_LEFT)
        label_text:SetPosition(-146, y)
        local value_text = self.status_values_root:AddChild(Text(CODEFONT, 19, "", Skin.accent))
        value_text:SetPosition(0, y)
        return value_text
    end
    self.attack_status_value = AddStatusValue("攻击", 209)
    self.defense_status_value = AddStatusValue("防御", 181)

    self.protocol_ring = self.details_root:AddChild(Widget("protocol_ring"))
    self.protocol_ring:SetPosition(0, 10)
    Skin.Art(self.protocol_ring, "portrait_scene", 384, 265)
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

    self.portrait_view_left = CreatePortraitArrow(self.protocol_ring, -81, 0, true, 27)
    self.portrait_view_right = CreatePortraitArrow(self.protocol_ring, 81, 0, false, 27)
    self.portrait_view_left:SetOnClick(function()
        self.view_index = (self.view_index - 2) % #KEI_PORTRAIT_FACINGS + 1
        self.portrait.puppet.anim:SetFacing(KEI_PORTRAIT_FACINGS[self.view_index])
    end)
    self.portrait_view_right:SetOnClick(function()
        self.view_index = self.view_index % #KEI_PORTRAIT_FACINGS + 1
        self.portrait.puppet.anim:SetFacing(KEI_PORTRAIT_FACINGS[self.view_index])
    end)

    self.skin_selector = self.details_root:AddChild(Widget("skin_selector"))
    self.skin_selector:SetPosition(-52, -156)
    Skin.Art(self.skin_selector, "field_skin_normal", 208, 30)
    self.skin_left = Skin.Button(self.skin_selector, "arrow_status_left", 30, 30)
    self.skin_right = Skin.Button(self.skin_selector, "arrow_status_right", 30, 30)
    self.skin_left:SetPosition(-89, 0)
    self.skin_right:SetPosition(89, 0)
    self.skin_name = self.skin_selector:AddChild(Skin.Label(NEWFONT, 20, "", Skin.white))
    self.skin_name:SetRegionSize(132, 30)
    self.dressup_button = Skin.Button(self.details_root, "action_equip", 91, 33, "换装", 20)
    self.dressup_button:SetPosition(132, -156)
    self.dressup_button.text:SetPosition(11, 1)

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

local function UpdateMusicBadge(button, value, label)
    local texture = "icon_status_audio_" .. value .. ".tex"
    if button.glyph.texture ~= texture then
        button.glyph:SetTexture(ATLAS, texture)
        button.glyph:ScaleToSize(16, 16)
    end
    if button.text:GetString() ~= label then button:SetText(label) end
end

function TaskPage:RefreshMusicControls()
    if self.music_track_button == nil or MusicAPI == nil then
        return
    end

    local index = MusicAPI:GetCurrentIndex()
    local title = MusicAPI:GetTrackTitle(index)
    local playing = MusicAPI:IsPlaying()
    local caption = playing and title or title .. "（已暂停）"
    if self.music_caption ~= caption then
        self.music_caption = caption
        self.music_track_button.text:SetTruncatedString(caption, 211, nil, true)
        Skin.Hint(self.music_track_button, caption .. " · 播放列表")
    end
    if self.music_playing ~= playing then
        self.music_playing = playing
        self.play_icon:SetTexture(ATLAS, playing and "icon_pause.tex" or "icon_play.tex")
        self.play_icon:ScaleToSize(20, 20)
    end
    local mode = MusicAPI:GetMode() == "public" and "public" or "local"
    local rule = MusicAPI:GetRule()
    if not MUSIC_RULE_LABELS[rule] then rule = "sequence" end
    UpdateMusicBadge(self.music_mode_button, mode, mode == "public" and "众乐乐" or "独乐乐")
    UpdateMusicBadge(self.music_rule_button, rule, MUSIC_RULE_LABELS[rule])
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

    -- Keep the modal and its scroll hit targets above the dimmed book.
    self.music_dismiss = self:AddChild(ImageButton(ATLAS, "pixel.tex"))
    self.music_dismiss.scale_on_focus = false
    self.music_dismiss.move_on_click = false
    self.music_dismiss:ForceImageSize(920, 612)
    self.music_dismiss:SetPosition(0, 16)
    self.music_dismiss.image:SetTint(.07, .15, .23, .55)
    self.music_dismiss:SetOnClick(function() self:CloseMusicList() end)

    self.music_list_root = self:AddChild(Widget("kei_playlist"))
    local titles = MusicAPI:GetTrackTitles()
    local visible_rows = math.clamp(math.ceil(#titles / 2), 1, 7)
    local panel_height = visible_rows * 28 + 96
    local top = panel_height / 2
    Skin.Panel(self.music_list_root, 608, panel_height, 0, 0, true)
    local title = self.music_list_root:AddChild(Skin.Label(NEWFONT, 24, "播放列表", Skin.ink))
    title:SetPosition(-221, top - 28)
    Skin.Divider(self.music_list_root, 547, 0, top - 51)
    local close = Skin.Button(self.music_list_root, "queue_close", 30, 30)
    close:SetPosition(266, top - 28)
    Skin.Icon(close, "close", 18)
    close:SetHelpTextMessage("关闭播放列表")
    close:SetOnClick(function() self:CloseMusicList() end)

    local function ItemConstructor(_, index)
        local widget = Widget("kei_music_item_" .. tostring(index))
        widget:SetOnGainFocus(function()
            if self.music_list ~= nil then
                self.music_list:OnWidgetFocus(widget)
            end
        end)
        widget.backing = Skin.Button(widget, "row", 246, 27, " ", 16)
        widget.backing:SetOnClick(function() self:SelectMusicTrack(widget.item_index) end)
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
        widget.backing.text:SetPosition(4, 0)
        widget.backing.text:SetTruncatedString(title, 211, nil, true)
        Skin.Hint(widget.backing, title)
        -- The current song remains clickable to restart it.
        widget.backing.AllowOnControlWhenSelected = true
        Skin.SetSelected(widget.backing, index == MusicAPI:GetCurrentIndex())
        widget.focus_forward = widget.backing
    end

    self.music_list = self.music_list_root:AddChild(TEMPLATES.ScrollingGrid(titles, {
        widget_width = 250,
        widget_height = 28,
        num_visible_rows = visible_rows,
        num_columns = 2,
        item_ctor_fn = ItemConstructor,
        apply_fn = ApplyItem,
        scrollbar_offset = 28,
        scrollbar_height_offset = -37,
        peek_percent = 0,
        allow_bottom_empty_row = true,
    }))
    self.music_list:SetPosition(0, -18)
    Skin.Scrollbar(self.music_list)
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
    self.music_root:SetPosition(0, -241)
    Skin.Art(self.music_root, "music_dock", 854, 64)
    Skin.Icon(self.music_root, "sound", 31, -396, 0, Skin.cyan)
    self.music_track_button = Skin.Button(self.music_root, "media_title", 269, 34, "播放列表", 18)
    self.music_track_button:SetPosition(-231, 0)
    self.music_track_button.text:SetPosition(-14, 0)
    Skin.Icon(self.music_track_button, "list", 18, 114, 0, Skin.white)
    self.music_track_button:SetOnClick(function() self:OpenMusicList() end)

    local function MusicButton(family, x, width, label, icon, help, action)
        local button = Skin.Button(self.music_root, family, width, 32, label, 17)
        button:SetPosition(x, 0)
        if label and icon then
            button.glyph = Skin.Icon(button, icon, 16, -width / 2 + 15, 1, Skin.white)
            button.text:SetPosition(12, 0)
        elseif icon then
            button.glyph = Skin.Icon(button, icon, 20, 0, 0, family == "media_play" and Skin.ink or Skin.white)
        end
        button:SetHelpTextMessage(help)
        Skin.Hint(button, help)
        button:SetOnClick(function()
            if MusicAPI ~= nil then action() end
            self:RefreshMusicControls()
        end)
        return button
    end

    MusicButton("media_key", -68, 32, nil, "prev", "上一首", function() MusicAPI:Previous() end)
    local play = MusicButton("media_play", -28, 32, nil, "pause", "暂停或继续", function()
        if MusicAPI:IsPlaying() then MusicAPI:Pause() else MusicAPI:Play() end
    end)
    self.play_icon = play.glyph
    MusicButton("media_next", 12, 32, nil, "next", "下一首", function() MusicAPI:Next() end)
    self.music_mode_button = MusicButton("media_mode", 84, 88, "独乐乐", "status_audio_local", "切换独乐乐或众乐乐", function()
        MusicAPI:SetMode(MusicAPI:GetMode() == "public" and "local" or "public")
    end)
    self.music_rule_button = MusicButton("media_rule", 191, 106, "顺序播放", "status_audio_sequence", "切换播放规则", function() MusicAPI:CycleRule() end)
    MusicButton("media_volume", 274, 32, nil, "minus", "减小音量", function() MusicAPI:SetVolume(MusicAPI:GetVolume() - .1) end)
    self.music_volume_value = self.music_root:AddChild(Text(CODEFONT, 18, "50%", Skin.white))
    self.music_volume_value:SetPosition(321, 0)
    MusicButton("media_plus", 366, 32, nil, "plus", "增大音量", function() MusicAPI:SetVolume(MusicAPI:GetVolume() + .1) end)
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
        SetKeycapText(button, ClientSettings:GetKeyName(ClientSettings:GetBinding(action)))
    end
    self.updating_client_settings = true
    for index, spinner in ipairs(self.priority_spinners or {}) do
        spinner:SetSelected(ClientSettings:GetRightClickPriority()[index])
    end
    if self.mini_alice_display_mode_button ~= nil then
        local mode = ClientSettings:GetMiniAliceDisplayMode()
        self.mini_alice_display_mode_button:SetText(MiniAlice.GetDisplayModeName(mode))
        Skin.Hint(self.mini_alice_display_mode_button, MiniAlice.GetDisplayModeRule(mode))
    end
    if self.mini_alice_fusion_pages_button ~= nil then
        local pages = ClientSettings:GetMiniAliceFusionPages()
        self.mini_alice_fusion_pages_button:SetText(tostring(pages) .. "页")
        Skin.Hint(self.mini_alice_fusion_pages_button, "融合模式同时展开的页数")
    end
    if self.mini_alice_arrow_mode_button ~= nil then
        local mode = ClientSettings:GetMiniAliceArrowMode()
        self.mini_alice_arrow_mode_button:SetText(MiniAlice.GetArrowModeName(mode))
        Skin.Hint(self.mini_alice_arrow_mode_button, MiniAlice.GetArrowModeRule(mode))
    end
    self.updating_client_settings = nil
end

function TaskPage:RefreshCombatStatusValues()
    local owner = self.owner
    local attack_detail = owner ~= nil and owner._kei_status_attack_detail ~= nil
        and owner._kei_status_attack_detail:value() or ""
    local defense_detail = owner ~= nil and owner._kei_status_defense_detail ~= nil
        and owner._kei_status_defense_detail:value() or ""
    local function FitValue(widget, detail)
        local value = detail ~= "" and detail or "-"
        if widget:GetString() ~= value then
            widget:SetSize(19)
            widget:SetAutoSizingString(value, 314)
            local width = widget:GetRegionSize()
            widget:SetPosition(-120 + width / 2, widget:GetPosition().y)
        end
    end
    FitValue(self.attack_status_value, attack_detail)
    FitValue(self.defense_status_value, defense_detail)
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
    local radius = 104
    for index, protocol in ipairs(protocols) do
        local icon = self.protocol_ring:AddChild(Image(protocol.atlas, protocol.image))
        icon:ScaleToSize(43, 43)
        local angle = math.pi / 2 - (index - 1) * (2 * math.pi) / count
        icon:SetPosition(math.cos(angle) * radius, math.sin(angle) * radius)
        table.insert(self.protocol_icons, icon)
    end

    if self.portrait ~= nil then
        self.portrait:MoveToFront()
        self.portrait_view_left:MoveToFront()
        self.portrait_view_right:MoveToFront()
    end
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

function TaskPage:Kill()
    if self._client_settings_listener ~= nil then
        ClientSettings:Unsubscribe(self._client_settings_listener)
        self._client_settings_listener = nil
    end
    if self.owner ~= nil and self._protocol_slots_dirty_fn ~= nil then
        self.inst:RemoveEventCallback("kei_protocol_slots_dirty", self._protocol_slots_dirty_fn, self.owner)
        self.inst:RemoveEventCallback("kei_protocol_slot_visuals_dirty", self._protocol_slots_dirty_fn, self.owner)
        self.inst:RemoveEventCallback("kei_status_combat_dirty", self._combat_status_dirty_fn, self.owner)
    end
    TaskPage._base.Kill(self)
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
    AddGridPanels(self)
    self.count_text = AddCounter(self, "协议数据", -330)
    self.spinner_root = self.gridroot:AddChild(Widget("filters"))
    AddFilter(self.spinner_root, "排序", {
        { text = "默认", data = "default" },
        { text = "按字母排序", data = "alphabetical" },
        { text = "稀有度", data = "rarity" },
    }, 56, function(data) self.sort_mode = data self:RefreshEntries() end)
    AddFilter(self.spinner_root, "筛选条件", {
        { text = "全部", data = "all" },
        { text = "白色", data = "white" },
        { text = "蓝色", data = "blue" },
        { text = "金色", data = "gold" },
        { text = "紫色", data = "purple" },
        { text = "已记录", data = "recorded" },
        { text = "已深度植入", data = "implanted" },
    }, 28, function(data) self.filter_mode = data self:RefreshEntries() end)
end

function DataPage:BuildGrid(entries)
    if self.grid ~= nil then self.grid:Kill() end
    local function CellCtor(_, index)
        return CreateEntryCell(self, index)
    end
    local function ApplyCell(_, cell, data)
        cell.data = data
        if data == nil then cell:Hide(); return end
        cell:Show()
        Skin.SetSelected(cell.root, data.id == self.selected_id)
        local data_key = table.concat({
            tostring(data.id), data.atlas or "", data.image or "", data.name or "", data.rarity or "",
        }, "\t")
        if cell._data_key == data_key then
            return
        end
        cell._data_key = data_key
        cell.icon:SetTexture(data.atlas, data.image .. ".tex")
        cell.icon:ScaleToSize(52, 52)
        cell.stripe:SetTint(unpack(Skin.rarity[data.rarity] or Skin.rarity.white))
        Skin.Hint(cell.root, data.name)
    end
    BuildBookGrid(self, entries, CellCtor, ApplyCell)
end

local function AddProtocolText(parent, value, size, x, top, width, height, colour)
    local text = parent:AddChild(Skin.Label(NEWFONT, size, nil, colour))
    text:SetMultilineTruncatedString(value, math.max(1, math.floor(height / size)), width, nil, true, true, 15)
    text:SetRegionSize(width, height)
    text:SetHAlign(ANCHOR_LEFT)
    text:SetVAlign(ANCHOR_TOP)
    text:SetPosition(x, top - height / 2)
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
    local card = self.details_content
    if selected == nil then
        ShowEmptyDetails(card, "data", "暂无符合条件的协议")
        return
    end

    Skin.Art(card, "tile_normal", 82, 82, -118, 186)
    local icon = card:AddChild(Image(selected.atlas, selected.image .. ".tex"))
    icon:ScaleToSize(64, 64)
    icon:SetPosition(-118, 186)
    AddProtocolText(card, selected.name, 25, 50, 222, 219, 52, Skin.ink)
    AddProtocolText(card, "协议分类", 16, 50, 177, 219, 21, Skin.muted)
    AddProtocolText(card, selected.category, 18, 50, 154, 219, 25, Skin.accent)

    Skin.Divider(card, 325, 0, 124)
    AddProtocolText(card, "获取方式", 22, 0, 105, 321, 28, Skin.ink)
    AddProtocolText(card, selected.acquisition, 20, 0, 68, 321, 78, Skin.muted)
    Skin.Divider(card, 325, 0, -19)
    AddProtocolText(card, "能力效果", 22, 0, -39, 321, 28, Skin.ink)
    AddProtocolText(card, selected.effect, 20, 0, -77, 321, 159, Skin.muted)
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

local Research = require("kei/research/manager")
local TECH_LEVELS = require("kei/research/defs").LEVELS
local TECH_ICON_ATLAS = "images/inventoryimages/kei_items_ir.xml"
local TECH_DETAILS_Y = -210
local TECH_DETAILS_HEIGHT = 132
local TECH_VIEW_WIDTH = 780
local TECH_VIEW_TOP = 235
local TECH_VIEW_BOTTOM = TECH_DETAILS_Y + TECH_DETAILS_HEIGHT / 2 + 8
local TECH_VIEW_HEIGHT = TECH_VIEW_TOP - TECH_VIEW_BOTTOM
local TECH_LEVEL_SPACING = 100
local TECH_RESEARCH_X = 112
local TECH_RESEARCH_COLUMN_SPACING = 72
local TECH_BRANCH_DROP = 40
local TECH_BRANCH_ROW_SPACING = 76
local TECH_NODE_SIZE = 50
local TECH_NODE_PADDING = TECH_NODE_SIZE / 2 + 11

local function AddTechLink(tree, x, y, width, height)
    Skin.Art(tree, "pixel", width, height, x, y):SetTint(.31, .58, .68, 1)
end

local function LinkTechFocusVertically(above, below)
    if above ~= nil then
        above:SetFocusChangeDir(MOVE_DOWN, below)
        below:SetFocusChangeDir(MOVE_UP, above)
    end
end

local function LinkTechPrerequisiteFocus(nodes)
    for _, node in pairs(nodes) do
        for _, id in ipairs(node.tech_requirements or {}) do
            local prerequisite = nodes[id]
            if prerequisite ~= nil and prerequisite.is_research
                and prerequisite:GetPosition().y ~= node:GetPosition().y then
                LinkTechFocusVertically(prerequisite, node)
            end
        end
    end
end

local function GetTechBranchRowOffset(rows, row_count, index)
    local spare_rows = row_count - #rows
    local inset = spare_rows / 2
    -- Keep the shorter side between rows even when the row counts differ by two.
    if spare_rows > 0 and spare_rows % 2 == 0 then
        inset = inset - .5
    end
    return (inset + index - 1) * TECH_BRANCH_ROW_SPACING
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

local TechPage = Class(Widget, function(self, owner)
    Widget._ctor(self, "KeiTaskBookTechPage")
    self.owner = owner

    Skin.Art(self, "blueprint", 850, TECH_VIEW_HEIGHT + 12, 0, (TECH_VIEW_TOP + TECH_VIEW_BOTTOM) / 2)
    local tree = Widget("tech_tree")
    self.tech_nodes = {}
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
    LinkTechPrerequisiteFocus(self.tech_nodes)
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
    Skin.Scrollbar(self.scroll_area, self.scroll_area:GetSlideRange() + 20)
    self.focus_forward = self.scroll_area

    local details = self:AddChild(Widget("tech_details"))
    details:SetPosition(0, TECH_DETAILS_Y)
    Skin.Art(details, "research_panel", 850, TECH_DETAILS_HEIGHT)

    self.detail_name = details:AddChild(Skin.Label(NEWFONT, 23, nil, Skin.ink))
    self.detail_description = details:AddChild(Skin.Label(CHATFONT, 20, nil, Skin.ink))
    self.detail_description:SetHAlign(ANCHOR_LEFT)
    self.detail_requirements = details:AddChild(Skin.Label(CHATFONT, 18, nil, Skin.ink))
    self.detail_requirements:Hide()

    self.research_button = Skin.Button(details, "action_research", 132, 31, nil, 19)
    self.research_button:SetPosition(328, -40)
    self.research_button:SetOnClick(function() self:SubmitResearch() end)
    self.pause_button = Skin.Button(details, "pause_research", 76, 31, "暂停", 18)
    self.pause_button:SetPosition(212, -40)
    self.pause_button:SetOnClick(function()
        local id = Research.GetState(self.owner).active
        if id ~= nil then SendModRPCToServer(MOD_RPC.TendouKei.Research, id, true) end
    end)
    self.pause_button:Hide()
    self.research_status = details:AddChild(Skin.Label(CHATFONT, 17, "", Skin.ink))
    self.research_status:SetPosition(-140, -40)
    self.research_status:SetRegionSize(490, 28)
    self.research_status:SetHAlign(ANCHOR_LEFT)
    self.inst:ListenForEvent("kei_research_dirty", function() self:RefreshResearch() end, owner)
    self.inst:DoPeriodicTask(1, function() self:RefreshResearch() end)
    self:SelectTechNode(first_building)
end)

local function GetTechColumnOffset(column)
    return TECH_RESEARCH_X + (column - 1) * TECH_RESEARCH_COLUMN_SPACING
end

function TechPage:AddTechBranchRows(tree, building, depth, side, rows, row_count, previous)
    for index, row in ipairs(rows) do
        local row_depth = depth + GetTechBranchRowOffset(rows, row_count, index)
        local lower_nodes = row.lower_nodes or {}
        local column_count = math.max(#row, #lower_nodes)
        if column_count > 0 then
            local width = GetTechColumnOffset(column_count)
            -- The lower nodes also attach directly to this rail.
            AddTechLink(tree, side * width / 2, -row_depth, width, 3)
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
        -- Rows are listed left to right and fill consecutive columns from the trunk.
        local column = side < 0 and (#points - index + 1) or index
        local x = side * GetTechColumnOffset(column)
        AddTechLink(tree, x, -depth - stem_height / 2, 3, stem_height)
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
    local node = Skin.Button(tree, "node", TECH_NODE_SIZE, TECH_NODE_SIZE)
    node.book_style = "node"
    node.AllowOnControlWhenSelected = true
    node.tech_prefab = prefab
    node.tech_id = research ~= nil and (research.id or prefab) or prefab
    node.is_research = research ~= nil
    node.tech_name = research ~= nil and research.name or nil
    node.tech_description = research ~= nil and research.description or nil
    node.tech_requirements = research ~= nil and research.requirements or nil
    self.tech_nodes[research ~= nil and research.id or prefab] = node
    node:SetPosition(x, y)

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
        if not FitUIAnim(icon, animstate, 34, 32, 0, 4) then
            icon:SetScale(.4)
            icon:SetPosition(0, 4)
        end
    else
        local texture = research ~= nil and research.image or prefab .. ".tex"
        local atlas = research ~= nil and (research.atlas or GetInventoryItemAtlas(texture)) or TECH_ICON_ATLAS
        icon = node:AddChild(Image(atlas, texture))
        icon:ScaleToSize(33, 33)
        icon:SetPosition(0, 4)
    end
    icon:SetClickable(false)

    if research ~= nil and research.rank ~= nil then
        node.rank = node:AddChild(Text(CODEFONT, 13, research.rank, Skin.ink))
        node.rank:SetPosition(7, -16)
        node.rank:SetClickable(false)
    end

    node:SetOnClick(function()
        if self.selected_node == node then
            -- ImageButton switches to its focus texture on release, including repeat clicks.
            node:Select()
            if TheInput:ControllerAttached() then self:SubmitResearch() end
        else
            self:SelectTechNode(node)
        end
    end)
    node:SetOnGainFocus(function()
        if TheInput:ControllerAttached() then
            self:SelectTechNode(node)
            self:ScrollToDepth(-y)
        end
    end)
    return node
end

function TechPage:SelectTechNode(node)
    if self.selected_node == node then return end
    if self.selected_node ~= nil then
        Skin.SetSelected(self.selected_node, false)
    end

    self.selected_node = node
    Skin.SetSelected(node, true)
    local prefab = node.tech_prefab
    local key = prefab:upper()
    local description = node.tech_description
        or (node.is_research and STRINGS.RECIPE_DESC[key] or STRINGS.CHARACTERS.GENERIC.DESCRIBE[key])
    self.detail_name:SetString(node.tech_name or TaskBook.GetPrefabName(prefab))
    local requirements = {}
    local def = Research.Defs.NODES[node.tech_id]
    for _, id in ipairs(def ~= nil and def.prerequisites or node.tech_requirements or {}) do
        local prerequisite = self.tech_nodes[id]
        if prerequisite ~= nil then
            table.insert(requirements, prerequisite.tech_name or TaskBook.GetPrefabName(prerequisite.tech_prefab))
        end
    end
    if def ~= nil and not def.bootstrap and not def.planned then
        table.insert(requirements, string.format("%d 级实验室 · %d 秒", def.tier, def.duration))
        if def.scans > 0 then table.insert(requirements, string.format("扫描 %d 种", def.scans)) end
    end
    local has_requirements = #requirements > 0
    self.detail_name:SetPosition(0, has_requirements and 45 or 35)
    self.detail_description:SetPosition(0, has_requirements and 22 or 6)
    self.detail_description:SetMultilineTruncatedString(description or "", has_requirements and 1 or 2, 650, nil, nil, true, 14)
    if has_requirements then
        self.detail_requirements:SetMultilineTruncatedString(
            "条件：" .. table.concat(requirements, "、"), 1, 650, nil, nil, true, 14)
        self.detail_requirements:Show()
    else
        self.detail_requirements:Hide()
    end
    self:RefreshResearch()
end

function TechPage:SubmitResearch()
    local node = self.selected_node
    if node == nil or self.research_button == nil or not self.research_button:IsEnabled() then return end
    local state = Research.GetState(self.owner)
    SendModRPCToServer(MOD_RPC.TendouKei.Research, node.tech_id,
        state.active == node.tech_id and state.attached == true)
end

function TechPage:RefreshResearch()
    local state = Research.GetState(self.owner)
    for id, node in pairs(self.tech_nodes) do
        local complete = Research.IsComplete(self.owner, id, state)
        local style = complete and "node_complete" or (state.active == id and "node_active" or "node")
        if node.book_style ~= style then
            node.book_style = style
            Skin.ReskinButton(node, style, TECH_NODE_SIZE, TECH_NODE_SIZE)
            if node.rank then node.rank:SetColour(complete and Skin.white or Skin.ink) end
        end
    end
    local node = self.selected_node
    if node == nil then return end
    local def = Research.Defs.NODES[node.tech_id]
    local complete = node.book_style == "node_complete"
    local active = not complete and state.active == node.tech_id
    local allowed, reason = Research.CanResearch(self.owner, node.tech_id, state)
    local progress = state.progress ~= nil and state.progress[node.tech_id] or 0
    if active and not state.attached then self.pause_button:Show() else self.pause_button:Hide() end
    local action = "开始研究"
    if complete then
        action = "已完成"
    elseif active and state.attached then
        action = "暂停研究"
    elseif active or progress > 0 then
        action = "继续研究"
    end
    self.research_button:SetText(action)
    if active or (allowed and state.active == nil) then self.research_button:Enable() else self.research_button:Disable() end
    local text
    if state.notice_id == node.tech_id and state.notice ~= nil then
        text = state.notice
    elseif active then
        text = string.format("%s · %d / %d 秒", state.status or "研究中", progress, def.duration)
    elseif not allowed then
        text = reason
        if reason == Research.SCAN_REQUIRED then
            text = string.format("已扫描 %d / %d 种不同生物", state.scans or 0, def.scans)
        end
    elseif state.active ~= nil then
        text = "请先暂停正在进行的研究"
    elseif def.upgrade ~= nil then
        text = string.format("当前 %d / %d 级 · 靠近实验室启动", Research.GetUpgradeLevel(self.owner, def.upgrade), Research.GetCap(def))
    else
        text = string.format("已扫描 %d 种 · 靠近实验室启动", state.scans or 0)
    end
    self.research_status:SetTruncatedString(text or "", 490, nil, true)
end

function TechPage:ScrollToDepth(depth)
    local area = self.scroll_area
    local min_scroll = math.max(0, depth + TECH_NODE_PADDING - TECH_VIEW_HEIGHT)
    local max_scroll = math.min(area.scroll_pos_end, depth - TECH_NODE_PADDING)
    local target = math.clamp(area.target_scroll_pos, min_scroll, max_scroll)
    area:Scroll(target - area.target_scroll_pos)
end

local TASK_BOOK_TABS = {
    { label = "状态", icon = "status", build_page = TaskPage },
    { label = "任务", icon = "tasks", build_page = TaskListPage },
    { label = "数据", icon = "data", build_page = DataPage },
    { label = "研究", icon = "tech", build_page = TechPage },
}

local KeiTaskBookWidget = Class(Widget, function(self, owner, initial_tab)
    Widget._ctor(self, "KeiTaskBookWidget")
    self.owner = owner
    self.root = self:AddChild(Widget("root"))
    Skin.Art(self.root, "shell", 920, 612, 0, 16):SetClickable(true)
    Skin.Art(self.root, "journal", 45, 45, -410, 284)
    local title = self.root:AddChild(Skin.Label(NEWFONT, 32, "冒险手记", Skin.white))
    title:SetPosition(-317, 284)
    self.tabs = {}
    for index, def in ipairs(TASK_BOOK_TABS) do
        local tab = Skin.Button(self.root, "tab", 122, 46, def.label, 22)
        tab:SetPosition(-157 + (index - 1) * 122, 284)
        tab.text:SetPosition(12, 1)
        tab.glyph = Skin.Icon(tab, def.icon, 23, -29, 1, Skin.accent)
        tab:SetOnClick(function() self:SelectTab(index) end)
        self.tabs[index] = tab
    end
    local close = Skin.Button(self.root, "close_key", 34, 34)
    close:SetPosition(419, 284)
    Skin.Icon(close, "close", 20)
    close:SetHelpTextMessage("关闭手记")
    close:SetOnClick(function() TheFrontEnd:PopScreen() end)
    self:SelectTab(initial_tab or (owner ~= nil and owner._kei_taskbook_selected_tab) or 1)
end)

function KeiTaskBookWidget:SelectTab(index)
    index = math.clamp(tonumber(index) or 1, 1, #self.tabs)
    self._tab_selection_revision = (self._tab_selection_revision or 0) + 1
    if self.last_selected ~= nil then
        self.last_selected:Unselect()
        self.last_selected.glyph:SetTint(unpack(Skin.accent))
    end
    self.last_selected = self.tabs[index]
    self.selected_tab = index
    if self.owner ~= nil then
        self.owner._kei_taskbook_selected_tab = index
    end
    self.last_selected:Select()
    self.last_selected.glyph:SetTint(unpack(Skin.cyan))
    if self.panel ~= nil then self.panel:Kill() end
    local def = TASK_BOOK_TABS[index]
    self.panel = def ~= nil and self.root:AddChild(def.build_page(self.owner)) or nil
    self.focus_forward = self.panel
    if self.on_tab_selected ~= nil then self.on_tab_selected(index) end
end

return KeiTaskBookWidget
