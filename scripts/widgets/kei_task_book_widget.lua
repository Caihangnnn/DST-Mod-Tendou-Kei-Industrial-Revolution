local TextButton = require "widgets/textbutton"
local ImageButton = require "widgets/imagebutton"
local Image = require "widgets/image"
local Widget = require "widgets/widget"
local Text = require "widgets/text"
local UIAnim = require "widgets/uianim"
local Skin = require "widgets/kei_task_book_skin"
local TEMPLATES = require "widgets/redux/templates"
local PlayerAvatarPortrait = require "widgets/redux/playeravatarportrait"
local TaskBook = require "kei/taskbook/defs"
local ClientSettings = require "kei/client_settings"
local MiniAlice = require "kei/mini_alice"
local ProtocolContainers = require "kei/protocols/containers"
local MusicAPI = _G.TENDOU_KEI_MUSIC

local ATLAS = Skin.atlas
local STATUS_ATLAS = "images/hud/kei_task_book_status.xml"

local function StatusArt(parent, name, width, height, x, y)
    return Skin.Art(parent, name, width, height, x, y, STATUS_ATLAS)
end

local function StatusButton(parent, family, width, height, label, size)
    return Skin.Button(parent, family, width, height, label, size, STATUS_ATLAS)
end

local KEI_SKIN_OPTIONS = {
    { skin = "kei_none", name = "新生" },
    { skin = "kei_skin_decagrammaton", name = "十字神名" },
    { skin = "kei_skin_rulutieh", name = "露露缇耶（AI）" },
    { skin = "kei_skin_whalemaid", name = "DS娘（AI）" },
    { skin = "kei_skin_izumi_konata", name = "泉此方（AI）" },
    { skin = "kei_skin_suzumiya_haruhi", name = "凉宫春日（AI）" },
}
local KEI_SKIN_INDEX = {}
for index, option in ipairs(KEI_SKIN_OPTIONS) do
    KEI_SKIN_INDEX[option.skin] = index
end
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
    button.text:SetScale(math.min(1, 60 / math.max(1, width)))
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
    local button = StatusButton(parent, is_left and "arrow_left" or "arrow_right", size, size)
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
    label:ResetRegionSize()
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

    local settings = self.settings_root
    local function SettingsText(value, size, x, y, width, colour, align)
        local text = settings:AddChild(Skin.Label(NEWFONT, size, value, colour or Skin.ink))
        text:SetRegionSize(width, 28)
        text:SetHAlign(align or ANCHOR_LEFT)
        text:SetPosition(x + width / 2, y)
        return text
    end

    local function Section(icon, title, x, y, width)
        StatusArt(settings, "mark_" .. icon, 19, 19, x + 10, y)
        SettingsText(title, 21, x + 27, y, width - 27)
        StatusArt(settings, "rule", width, 2, x + width / 2, y - 18)
    end

    Section("keys", "快捷键设定", -190, 214, 178)
    Section("display", "显示设置", 10, 214, 180)

    self.key_buttons = {}
    local function AddKeyBinding(label, action, y)
        SettingsText(label, 18, -190, y, 102)
        local button = StatusButton(settings, "keycap", 72, 32, nil, 19)
        button:SetPosition(-48, y)
        button.text:SetPosition(0, 1)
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

    local function AddSetting(label, y, change)
        SettingsText(label, 18, 10, y, 98)
        local button = StatusButton(settings, "setting_cycle", 82, 32, nil, 18)
        button:SetPosition(149, y)
        button.text:SetPosition(-7, 0)
        button:SetOnClick(change)
        return button
    end

    self.mini_alice_display_mode_button = AddSetting("爱丽丝格子", 168, function()
        ClientSettings:CycleMiniAliceDisplayMode()
    end)
    self.mini_alice_fusion_pages_button = AddSetting("融合页数", 125, function()
        ClientSettings:CycleMiniAliceFusionPages()
    end)
    self.mini_alice_arrow_mode_button = AddSetting("爱丽丝翻页", 82, function()
        ClientSettings:CycleMiniAliceArrowMode()
    end)

    Section("priority", "右键优先级", -190, -4, 380)
    SettingsText("重新装备 CD 后生效", 16, 7, -4, 183, Skin.muted, ANCHOR_RIGHT)
    self.priority_spinners = {}
    local priority_options = {
        { text = "格挡", data = "guard" },
        { text = "跳劈", data = "leap" },
        { text = "冲刺", data = "dash" },
    }
    for index = 1, 3 do
        local y = -49 - (index - 1) * 43
        SettingsText("优先级 " .. index, 18, -190, y, 170)
        local spinner = Skin.Spinner(settings, priority_options, "field_priority", 182, 32, STATUS_ATLAS)
        spinner:SetPosition(99, y)
        spinner:SetOnChangedFn(function(value)
            if not self.updating_client_settings then
                ClientSettings:SetPrioritySlot(index, value)
            end
        end)
        self.priority_spinners[index] = spinner
    end

    SettingsText("天童凯伊反馈 QQ 群  711300573", 15, -190, -170, 260, Skin.muted, ANCHOR_MIDDLE)
    local wiki = settings:AddChild(TextButton("KeiWikiLink"))
    wiki:SetFont(Skin.Font(NEWFONT))
    wiki:SetTextSize(17)
    wiki:SetTextColour(Skin.accent)
    wiki:SetTextFocusColour(Skin.ink)
    wiki:SetText("模组 Wiki")
    wiki:SetPosition(123, -170)
    wiki.image:SetSize(104, 28)
    StatusArt(wiki, "rule", 78, 2, 0, -10)
    Skin.Hint(wiki, "打开天童柯伊 Wiki 首页")
    wiki:SetOnClick(function()
        VisitURL("https://caihangnnn.github.io/Tendou-Kei-Wiki/index.html")
    end)

    -- 明细保留完整算式，合计独立对齐，长算式不会挤压结果。
    local function AddStatusValue(icon, label, y)
        local root = self.details_root
        StatusArt(root, "mark_" .. icon, 19, 19, -181, y)
        local label_text = root:AddChild(Skin.Label(NEWFONT, 20, label, Skin.ink))
        label_text:SetPosition(-145, y)
        local formula = root:AddChild(Text(CODEFONT, 17, "", Skin.muted))
        local result = root:AddChild(Text(CODEFONT, 23, "", Skin.accent))
        return { formula = formula, result = result, y = y }
    end
    self.attack_status_value = AddStatusValue("attack", "攻击", 211)
    self.defense_status_value = AddStatusValue("defense", "防御", 180)

    self.protocol_ring = self.details_root:AddChild(Widget("protocol_ring"))
    self.protocol_ring:SetPosition(0, 10)
    StatusArt(self.protocol_ring, "portrait_scene", 384, 264)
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

    self.portrait_view_left = CreatePortraitArrow(self.protocol_ring, -164, 0, true, 32)
    self.portrait_view_right = CreatePortraitArrow(self.protocol_ring, 164, 0, false, 32)
    self.portrait_view_left:SetOnClick(function()
        self.view_index = (self.view_index - 2) % #KEI_PORTRAIT_FACINGS + 1
        self.portrait.puppet.anim:SetFacing(KEI_PORTRAIT_FACINGS[self.view_index])
    end)
    self.portrait_view_right:SetOnClick(function()
        self.view_index = self.view_index % #KEI_PORTRAIT_FACINGS + 1
        self.portrait.puppet.anim:SetFacing(KEI_PORTRAIT_FACINGS[self.view_index])
    end)

    self.skin_selector = self.details_root:AddChild(Widget("skin_selector"))
    self.skin_selector:SetPosition(-62, -156)
    StatusArt(self.skin_selector, "field_skin_normal", 258, 34)
    self.skin_left = StatusButton(self.skin_selector, "arrow_status_left", 32, 32)
    self.skin_right = StatusButton(self.skin_selector, "arrow_status_right", 32, 32)
    self.skin_left:SetPosition(-112, 0)
    self.skin_right:SetPosition(112, 0)
    self.skin_name = self.skin_selector:AddChild(Skin.Label(NEWFONT, 20, "", Skin.ink))
    self.skin_name:SetRegionSize(180, 30)
    self.dressup_button = StatusButton(self.details_root, "action_equip", 110, 34, "换装", 20)
    self.dressup_button:SetPosition(136, -156)
    self.dressup_button.text:SetPosition(11, 0)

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
    StatusArt(self.music_root, "music_dock", 854, 64)
    Skin.Icon(self.music_root, "sound", 31, -396, 0, Skin.cyan)
    self.music_track_button = StatusButton(self.music_root, "media_title", 269, 34, "播放列表", 18)
    self.music_track_button:SetPosition(-231, 0)
    self.music_track_button.text:SetPosition(-14, 0)
    Skin.Icon(self.music_track_button, "list", 18, 114, 0, Skin.white)
    self.music_track_button:SetOnClick(function() self:OpenMusicList() end)

    local function MusicButton(family, x, width, label, icon, help, action)
        local button = StatusButton(self.music_root, family, width, 32, label, 17)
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
    MusicButton("media_key", 12, 32, nil, "next", "下一首", function() MusicAPI:Next() end)
    self.music_mode_button = MusicButton("media_mode", 84, 88, "独乐乐", "status_audio_local", "切换独乐乐或众乐乐", function()
        MusicAPI:SetMode(MusicAPI:GetMode() == "public" and "local" or "public")
    end)
    self.music_rule_button = MusicButton("media_rule", 191, 106, "顺序播放", "status_audio_sequence", "切换播放规则", function() MusicAPI:CycleRule() end)
    MusicButton("media_key", 274, 32, nil, "minus", "减小音量", function() MusicAPI:SetVolume(MusicAPI:GetVolume() - .1) end)
    self.music_volume_value = self.music_root:AddChild(Text(CODEFONT, 18, "50%", Skin.white))
    self.music_volume_value:SetPosition(321, 0)
    MusicButton("media_key", 366, 32, nil, "plus", "增大音量", function() MusicAPI:SetVolume(MusicAPI:GetVolume() + .1) end)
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
    local function FitValue(row, detail)
        if row.detail == detail then return end
        row.detail = detail
        local expression, total = detail:match("^(.-)%s*=%s*(.+)$")
        local function SetValue(text, size, value, width, edge, align)
            text:SetSize(size)
            text:SetAutoSizingString(value, width)
            local w = text:GetRegionSize()
            text:SetPosition(edge + align * w / 2, row.y)
        end
        SetValue(row.formula, 17, expression or "", 237, -112, 1)
        SetValue(row.result, 23, total or (detail ~= "" and detail or "-"), 61, 189, -1)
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
local ResearchMaterials = require("kei/research/materials")
local LayoutResearchChart = require("kei/research/chart_layout")
local TECH_ICON_ATLAS = "images/inventoryimages/kei_items_ir.xml"
local TREE_ATLAS = "images/hud/kei_research_tree.xml"
local VIEW_W, VIEW_H, VIEW_Y = 810, 348, 61
local BAR_Y = -VIEW_H / 2 - 11
local LINK = { .50, .62, .67, 1 }
local ARROW = { .22, .47, .55, 1 }
local HIGHLIGHT = { .00, .43, .53, 1 }
local STATE_TEXT = { idle = "未研究", active = "研究中", complete = "研究完成" }
local STATE_COLOUR = { idle = Skin.muted, active = { .50, .30, .03, 1 }, complete = Skin.success }
local STAGE_UNITS = { slots = "槽", alice = "页", armor = "级" }
local SUMMARY_LEFT, SUMMARY_WIDTH = -326, 390
local FACT_LABEL_WIDTH, FACT_VALUE_LEFT, FACT_VALUE_WIDTH = 68, 76, 234
local STATUS_WIDTH = 450

local function AddResearchIcon(parent, def, size)
    local icon
    if def.anim then
        icon = parent:AddChild(UIAnim())
        local anim = icon:GetAnimState()
        local bank = def.bank or "drone_icons_kei"
        anim:SetBank(bank)
        anim:SetBuild(def.build or bank)
        anim:PlayAnimation(def.anim, false)
        if bank == "drone_icons_kei" then anim:Hide("mouseover") end
        if not FitUIAnim(icon, anim, size, size, 0, 0) then icon:SetScale(.4) end
    else
        local texture = def.image or def.prefab .. ".tex"
        local atlas = def.atlas or (Research.Defs.STATIONS[def.id] and TECH_ICON_ATLAS) or GetInventoryItemAtlas(texture)
        icon = parent:AddChild(Image(atlas, texture))
        icon:ScaleToSize(size, size)
    end
    icon:SetClickable(false)
    return icon
end

local function Stroke(parent, x1, y1, x2, y2, width, colour)
    -- Layout Y grows down the page; widget Y grows up.
    local dx, dy = x2 - x1, y2 - y1
    local line = Skin.Art(parent, "pixel", math.sqrt(dx * dx + dy * dy), width, (x1+x2)/2, -(y1+y2)/2)
    if dy ~= 0 then line:SetRotation(math.atan2(dy, dx) * RADIANS) end
    line:SetTint(unpack(colour))
    return line
end

local function SetNodeStyle(node, style)
    if node.style == style then return end
    node.style = style
    local normal, focus = style .. ".tex", style .. "_focus.tex"
    node:SetTextures(TREE_ATLAS, normal, focus, normal, focus, focus)
    node:ForceImageSize(node.size, node.size)
    Skin.Hint(node, node.tech_name .. " · " .. STATE_TEXT[style], node.size / 2 + 6)
end

local function LinkChartFocus(nodes)
    local columns, at_x = {}, {}
    for _, node in ipairs(nodes) do
        local x = node.point.x
        if not at_x[x] then
            at_x[x] = {}
            table.insert(columns, x)
        end
        table.insert(at_x[x], node)
    end
    table.sort(columns)
    for index, x in ipairs(columns) do
        local column = at_x[x]
        table.sort(column, function(a, b) return a.point.y < b.point.y end)
        for row, node in ipairs(column) do
            if row > 1 then node:SetFocusChangeDir(MOVE_UP, column[row - 1]) end
            if row < #column then node:SetFocusChangeDir(MOVE_DOWN, column[row + 1]) end
            for step = -1, 1, 2 do
                local adjacent = at_x[columns[index + step]]
                if adjacent then
                    local nearest = adjacent[1]
                    for _, other in ipairs(adjacent) do
                        if math.abs(other.point.y - node.point.y) < math.abs(nearest.point.y - node.point.y) then
                            nearest = other
                        end
                    end
                    node:SetFocusChangeDir(step < 0 and MOVE_LEFT or MOVE_RIGHT, nearest)
                end
            end
        end
    end
end

local TechPage = Class(Widget, function(self, owner)
    Widget._ctor(self, "KeiTaskBookTechPage")
    self.owner = owner
    self.layout = LayoutResearchChart()
    self.nodes, self.by_id, self.edges, self.taps = {}, {}, {}, {}
    Skin.Art(self, "blueprint", 850, 383, 0, 49.5)
    self.viewport = self:AddChild(Widget("tech_viewport"))
    self.viewport:SetPosition(0, VIEW_Y)
    self.viewport:SetScissor(-VIEW_W/2, -VIEW_H/2, VIEW_W, VIEW_H)
    self.scale_marker = self.viewport:AddChild(Widget("tech_scale_marker"))
    self.scale_marker:SetPosition(100, 100)
    local hit = Skin.Art(self.viewport, "pixel", VIEW_W, VIEW_H)
    hit:SetTint(1, 1, 1, .01)
    hit:SetClickable(true)
    self.tree = self.viewport:AddChild(Widget("research_tree"))
    self:BuildChart()

    self.max_scroll = math.max(0, self.layout.width - VIEW_W)
    self.thumb_width = math.min(VIEW_W, VIEW_W * VIEW_W / self.layout.width)
    self.bar = self:AddChild(Widget("research_scrollbar"))
    self.bar:SetPosition(0, VIEW_Y + BAR_Y)
    local trackhit = Skin.Art(self.bar, "pixel", VIEW_W, 21)
    trackhit:SetTint(1, 1, 1, .01)
    trackhit:SetClickable(true)
    Skin.Art(self.bar, "pixel", VIEW_W, 5):SetTint(.77,.86,.90,1)
    self.thumb = Skin.Art(self.bar, "pixel", self.thumb_width, 8)
    self.thumb:SetTint(.37,.50,.57,1)
    for i=-1,1 do Skin.Art(self.thumb, "pixel", 1, 4, i*3, 0):SetTint(.84,.90,.93,1) end
    self:SetScroll(0)
    self.focus_forward = function() return self.selected_node end

    local details = self:AddChild(Widget("tech_details"))
    details:SetPosition(0, -210)
    Skin.Art(details, "research_panel", 850, 132)
    self.detail_icon = details:AddChild(Widget("research_icon"))
    self.detail_icon:SetPosition(-371, 17)
    local summary_x = SUMMARY_LEFT + SUMMARY_WIDTH / 2
    self.detail_name = DetailLabel(details, "", 25, summary_x, 39, SUMMARY_WIDTH, Skin.ink)
    self.detail_description = DetailLabel(details, "", 18, summary_x, 3, SUMMARY_WIDTH, Skin.muted)
    self.detail_description:SetVAlign(ANCHOR_TOP)
    self.material_cost = DetailLabel(details, "", 16, summary_x, -12, SUMMARY_WIDTH, Skin.ink)
    Skin.Art(details, "pixel", 1, 56, 72, 17):SetTint(.82, .87, .89, 1)
    self.detail_facts = details:AddChild(Widget("research_facts"))
    self.detail_facts:SetPosition(88, 38)

    self.state_marker = Skin.Art(details, "pixel", 3, 17, -395, -40)
    self.detail_state = DetailLabel(details, "", 18, -348, -40, 74, Skin.muted)
    self.research_status = DetailLabel(details, "", 17, -296 + STATUS_WIDTH / 2, -40, STATUS_WIDTH, Skin.ink)

    self.research_button = Skin.Button(details, "action_research", 132, 31, nil, 19)
    self.research_button:SetPosition(328, -40)
    self.research_button:SetOnClick(function() self:SubmitResearch() end)
    self.disk_button = Skin.Button(details, "pause_research", 101, 31, "交磁盘", 18)
    self.disk_button:SetPosition(206, -40)
    self.disk_button:SetOnClick(function() self:SubmitResearch(true) end)
    self.disk_button:Hide()
    self.pause_button = Skin.Button(details, "pause_research", 76, 31, "暂停", 18)
    self.pause_button:SetPosition(212, -40)
    self.pause_button:SetOnClick(function()
        local id = Research.GetState(self.owner).active
        if id ~= nil then SendModRPCToServer(MOD_RPC.TendouKei.Research, id, true) end
    end)
    self.pause_button:Hide()
    self.inst:ListenForEvent("kei_research_dirty", function() self:RefreshResearch() end, owner)
    self.inst:DoPeriodicTask(1, function() self:RefreshResearch() end)
    local saved = owner and owner._kei_research_view
    self:SelectTechNode(saved and self.by_id[saved.selected] or self.nodes[1])
    if saved then self:SetScroll(saved.scroll or 0) end
    if owner then
        self.saved_view = { selected = self.selected_node.point.id, scroll = self.scroll }
        owner._kei_research_view = self.saved_view
    end
end)

function TechPage:BuildChart()
    local links = self.tree:AddChild(Widget("research_links"))
    local layout = self.layout
    Stroke(links, layout.start, layout.top, layout.taps[#layout.taps], layout.top, 2.5, { .26,.43,.51,1 })
    for _, edge in ipairs(layout.edges) do
        local group = links:AddChild(Widget("research_edge"))
        local from, to = edge.from, edge.to
        local function line(x1,y1,x2,y2)
            Stroke(group,x1,y1,x2,y2,edge.tap and 1.6 or 2,edge.tap and LINK or ARROW)
        end
        if edge.tap then
            local x, d, y = edge.tap, edge.direction, to.y
            line(x,layout.top,x,y-8)
            local bend = group:AddChild(Image(TREE_ATLAS,"bend.tex"))
            bend:SetSize(9,9)
            bend:SetPosition(x+4*d,-y+4)
            bend:SetScale(d,1)
            bend:SetTint(unpack(LINK))
            bend:SetClickable(false)
            line(x+8*d,y,to.x-22*d,y)
        else
            local tip = to.x-24
            local mid = (from.x+to.x)/2
            line(from.x+22,from.y,mid,from.y)
            if from.y ~= to.y then line(mid,from.y,mid,to.y) end
            line(mid,to.y,tip,to.y)
            line(tip-5,to.y-3,tip,to.y)
            line(tip-5,to.y+3,tip,to.y)
        end
        table.insert(self.edges, { def = edge, group = group })
    end
    self.tap_layer = links:AddChild(Widget("research_junctions"))
    for _, x in ipairs(layout.taps) do
        local dot = self.tap_layer:AddChild(Image(TREE_ATLAS,"tap.tex"))
        dot:SetSize(8,8)
        dot:SetPosition(x,-layout.top)
        dot:SetClickable(false)
        self.taps[x] = dot
    end
    for _, point in ipairs(layout.nodes) do
        local node = self.tree:AddChild(ImageButton(TREE_ATLAS,"idle.tex","idle_focus.tex"))
        node.scale_on_focus, node.move_on_click, node.AllowOnControlWhenSelected = false, false, true
        node.point, node.tech_id, node.size = point, point.def.id, point.lab and 54 or 46
        node.tech_name = point.def.name or TaskBook.GetPrefabName(point.def.prefab)
        node:SetPosition(point.x,-point.y)
        AddResearchIcon(node, point.def, point.lab and 43 or 35)
        if point.def.rank then
            local rank = node:AddChild(Skin.Label(CODEFONT, 14, point.def.rank, Skin.ink))
            local width = rank:GetRegionSize()
            local backing = Skin.Art(node, "pixel", width + 5, 13, 16 - width/2, -14)
            backing:SetTint(.92, .96, .97, .94)
            rank:SetPosition(16 - width/2, -14)
            rank:MoveToFront()
            rank:SetClickable(false)
        end
        node:SetOnClick(function()
            if self.selected_node ~= node then self:SelectTechNode(node)
            elseif TheInput:ControllerAttached() then self:SubmitResearch() end
        end)
        node:SetOnGainFocus(function()
            if TheInput:ControllerAttached() and self.selected_node ~= node then self:RevealNode(node) end
        end)
        self.by_id[point.id] = node
        table.insert(self.nodes, node)
    end
    LinkChartFocus(self.nodes)
end

function TechPage:SetScroll(x)
    self.scroll = math.clamp(x, 0, self.max_scroll)
    if self.saved_view then self.saved_view.scroll = self.scroll end
    self.tree:SetPosition(-VIEW_W/2-self.scroll, VIEW_H/2)
    local travel = VIEW_W-self.thumb_width
    self.thumb:SetPosition(-travel/2 + (self.max_scroll > 0 and travel*self.scroll/self.max_scroll or 0), 0)
end

function TechPage:ScrollTo(x)
    local target = math.clamp(x,0,self.max_scroll)
    if not self.target or (self.target-self.scroll)*(target-self.scroll) <= 0 then self.lead = self.scroll end
    self.target = target
    self:StartUpdating()
end

function TechPage:MouseInChart(x,y)
    local origin = self.viewport:GetWorldPosition()
    local scale = self.scale_marker:GetWorldPosition() - origin
    return (x-origin.x)*100/scale.x, (y-origin.y)*100/scale.y
end

function TechPage:OnControl(control,down)
    if control == CONTROL_MENU_MISC_1 and TheInput:ControllerAttached() and self.disk_button:IsVisible() then
        if not down then self:SubmitResearch(true) end
        return true
    end
    if control == CONTROL_SCROLLBACK or control == CONTROL_SCROLLFWD then
        local mouse = TheInput:GetScreenPosition()
        local x,y = self:MouseInChart(mouse.x,mouse.y)
        if math.abs(x)<=VIEW_W/2 and y>=BAR_Y-11 and y<=VIEW_H/2 then
            if down then
                local step = control == CONTROL_SCROLLBACK and -72 or 72
                local base = self.target and (self.target-self.scroll)*step>0 and self.target or self.scroll
                self:ScrollTo(base+step)
            end
            return true
        end
    end
    return Widget.OnControl(self,control,down)
end

function TechPage:OnMouseButton(button,down,x,y)
    if button == MOUSEBUTTON_LEFT then
        local mx,my = self:MouseInChart(x,y)
        if down and self.max_scroll>0 and math.abs(my-BAR_Y)<=11 and math.abs(mx)<=VIEW_W/2 then
            local center = self.thumb:GetPosition().x
            if math.abs(mx-center)<=self.thumb_width/2 then
                self.drag_offset = mx-center
                self.target = nil
                self:StartUpdating()
            else
                self:ScrollTo((mx/(VIEW_W-self.thumb_width)+.5)*self.max_scroll)
            end
            return true
        elseif not down and self.drag_offset then
            self:DragThumb(mx)
            self.drag_offset = nil
            self:StopUpdating()
            return true
        end
    end
    return Widget.OnMouseButton(self,button,down,x,y)
end

function TechPage:DragThumb(mx)
    self:SetScroll(((mx-self.drag_offset)/(VIEW_W-self.thumb_width)+.5)*self.max_scroll)
end

function TechPage:OnUpdate(dt)
    if self.drag_offset then
        if TheInput:IsMouseDown(MOUSEBUTTON_LEFT) then
            local m = TheInput:GetScreenPosition()
            self:DragThumb(self:MouseInChart(m.x,m.y))
        else
            self.drag_offset = nil
            self:StopUpdating()
        end
    elseif self.target then
        local mix = 1-math.exp(-math.min(dt,.05)/.035)
        self.lead = self.lead+(self.target-self.lead)*mix
        self:SetScroll(self.scroll+(self.lead-self.scroll)*mix)
        if math.abs(self.target-self.scroll)<.45 then
            self:SetScroll(self.target)
            self.target = nil
            self:StopUpdating()
        end
    end
end

function TechPage:RevealNode(node)
    self.target, self.drag_offset = nil, nil
    self:StopUpdating()
    local x = node.point.x
    if x-self.scroll<28 or x-self.scroll>VIEW_W-28 then self:SetScroll(x-VIEW_W/2) end
    self:SelectTechNode(node)
end

function TechPage:HighlightPath(point)
    local path,taps = {},{}
    local function mark(id)
        if path[id] then return end
        path[id]=true
        for _, e in ipairs(self.edges) do
            if e.def.to.id==id and not e.def.tap then mark(e.def.from.id) end
        end
    end
    if not point.lab then mark(point.id) end
    for _, e in ipairs(self.edges) do
        local edge=e.def
        local active=path[edge.to.id] or (not point.lab and edge.from.id==point.id) or false
        if active~=e.highlight then
            local colour=active and HIGHLIGHT or (edge.tap and LINK or ARROW)
            for part in pairs(e.group.children) do part:SetTint(unpack(colour)) end
            e.highlight=active
        end
        if active then
            e.group:MoveToFront()
            if edge.tap then taps[edge.tap]=true end
        end
    end
    for x,dot in pairs(self.taps) do
        local texture = taps[x] and "tap_lit.tex" or "tap.tex"
        if dot.texture ~= texture then
            dot:SetTexture(TREE_ATLAS, texture)
            dot:SetSize(8,8)
        end
    end
    self.tap_layer:MoveToFront()
end

function TechPage:ShowResearchFacts(point)
    local facts, def = self.detail_facts, point.def
    facts:KillAllChildren()
    local y = 0
    local function field(label, value, x, width)
        DetailLabel(facts, label, 16, x + FACT_LABEL_WIDTH / 2, y, FACT_LABEL_WIDTH, Skin.muted)
        if value then
            DetailLabel(facts, value, 17, x + FACT_VALUE_LEFT + width / 2, y, width, Skin.ink)
        end
    end
    if point.cap then
        field("研究条件", string.format("%d 级实验室 · 每次 %d 秒", def.tier, def.duration), 0, FACT_VALUE_WIDTH)
        y = y - 22
        field("阶段强化", string.format("可强化 %d 次 · 上限 %d %s", point.count, point.cap,
            STAGE_UNITS[def.upgrade]), 0, FACT_VALUE_WIDTH)
    else
        local condition = def.bootstrap and "初始解锁"
            or string.format("%d 级实验室 · %d 秒", def.tier, def.duration)
        field("研究条件", condition, 0, FACT_VALUE_WIDTH)
    end
    y = y - 22
    if def.scans > 0 then
        field("生物扫描", string.format("%d 种", def.scans), 0, 65)
    end
    if point.lab then
        field("运行功率", Research.Defs.STATIONS[def.id].power .. " W", def.scans > 0 and 148 or 0, 82)
    end
    if def.scans > 0 or point.lab then y = y - 22 end

    local requires = point.requires or def.prerequisites
    if #requires == 0 then return end
    field("前置科技", nil, 0)
    local x = FACT_VALUE_LEFT
    for i, id in ipairs(requires) do
        local prior = self.by_id[id]
        if prior then
            local link = facts:AddChild(TextButton())
            link:SetFont(Skin.Font(NEWFONT))
            link:SetTextSize(17)
            link:SetTextColour(Skin.accent)
            link:SetTextFocusColour(Skin.ink)
            local name = prior.tech_name
            if prior.point.cap then
                name = string.format("%s（%d %s）", name, prior.point.cap, STAGE_UNITS[prior.point.def.upgrade])
            end
            link:SetText(name)
            local remaining = #requires - i
            local max_width = (FACT_VALUE_LEFT + FACT_VALUE_WIDTH - x - 8 * remaining) / (remaining + 1)
            local width, height = link:GetSize()
            if width > max_width then
                link.text:SetTruncatedString(name, max_width, nil, true)
                width = link.text:GetRegionSize()
                link.image:SetSize(width, height)
                Skin.Hint(link, name)
            end
            link:SetPosition(x + width / 2, y)
            link:SetOnClick(function() self:RevealNode(prior) end)
            x = x + width + 8
        end
    end
end

function TechPage:SelectTechNode(node)
    if self.selected_node == node then return end
    if self.selected_node then Skin.SetSelected(self.selected_node,false) end
    self.selected_node = node
    if self.saved_view then self.saved_view.selected = node.point.id end
    Skin.SetSelected(node,true)
    self:HighlightPath(node.point)
    local point,def = node.point,node.point.def
    self.detail_icon:KillAllChildren()
    AddResearchIcon(self.detail_icon,def,48)
    local key = def.prefab:upper()
    local description=def.description or (point.lab and STRINGS.CHARACTERS.GENERIC.DESCRIBE[key]) or STRINGS.RECIPE_DESC[key]
    self.detail_description:ResetRegionSize()
    local cost = def.materials and next(def.materials) and ResearchMaterials.Describe(def.materials)
    self.detail_description:SetMultilineTruncatedString(type(description) == "string" and description or "",
        cost and 1 or 2, SUMMARY_WIDTH, nil, true)
    self.detail_description:SetPosition(SUMMARY_LEFT + SUMMARY_WIDTH / 2, cost and 10 or 3)
    self.detail_description:SetRegionSize(SUMMARY_WIDTH, cost and 20 or 39)
    SetDetailText(self.material_cost, cost and ("材料：" .. cost) or "", SUMMARY_WIDTH, 21)
    self.research_materials = cost
    self.research_title = nil
    self:ShowResearchFacts(point)
    self:RefreshResearch()
end

function TechPage:SubmitResearch(use_disk)
    local node = self.selected_node
    if node == nil or self.research_button == nil or not self.research_button:IsEnabled() then return end
    local state = Research.GetState(self.owner)
    SendModRPCToServer(MOD_RPC.TendouKei.Research, node.tech_id,
        state.active == node.tech_id and state.attached == true, use_disk == true)
end

function TechPage:RefreshResearch()
    local state = Research.GetState(self.owner)
    for _, node in ipairs(self.nodes) do
        local point, def = node.point, node.point.def
        local complete
        if point.cap then complete = Research.GetUpgradeLevel(self.owner,def.upgrade) >= point.cap
        else complete = Research.IsComplete(self.owner,node.tech_id,state) end
        SetNodeStyle(node, complete and "complete" or (state.active == node.tech_id and "active" or "idle"))
    end
    local node = self.selected_node
    if not node then return end
    local def, complete = node.point.def, node.style == "complete"
    self.detail_state:SetString(STATE_TEXT[node.style])
    self.detail_state:SetColour(STATE_COLOUR[node.style])
    self.state_marker:SetTint(unpack(STATE_COLOUR[node.style]))
    self.research_button:Show()
    local active = not complete and state.active == node.tech_id
    local allowed, reason = Research.CanResearch(self.owner, node.tech_id, state)
    local progress = state.progress ~= nil and state.progress[node.tech_id] or 0
    local started = state.progress ~= nil and state.progress[node.tech_id] ~= nil
    local needs_payment = def.materials and next(def.materials) and not complete and not started and not active
    local xp, full = ResearchMaterials.ExperienceCost(self.owner, def)
    local title = node.tech_name
    if xp and not complete then
        title = title .. (started and " · 已支付" or string.format(full and " · 经验 %d（须满）" or " · 经验 %d", xp))
    end
    if self.research_title ~= title then
        self.research_title = title
        SetDetailText(self.detail_name, title, SUMMARY_WIDTH, 31)
        local extra = xp and not started and not complete and string.format("，另需 %d 点经验", xp) or ""
        local cost = self.research_materials
        Skin.Hint(self.research_button, needs_payment and ("娇小爱丽丝：" .. cost .. extra) or nil)
        if def.disk_cost then
            Skin.Hint(self.disk_button, string.format("消耗 %d 张数据磁盘替代材料", def.disk_cost) .. extra)
        end
    end
    local choose_payment = needs_payment and def.disk_cost ~= nil
    if choose_payment then
        self.disk_button:Show()
        if allowed and state.active == nil then self.disk_button:Enable() else self.disk_button:Disable() end
        local label = string.format("磁盘 ×%d", def.disk_cost)
        if TheInput:ControllerAttached() then
            label = TheInput:GetLocalizedControl(TheInput:GetControllerID(), CONTROL_MENU_MISC_1) .. " " .. label
        end
        self.disk_button:SetText(label)
    else
        self.disk_button:Hide()
    end
    if active and not state.attached then self.pause_button:Show() else self.pause_button:Hide() end
    local action = "开始研究"
    if complete then
        action = "已完成"
    elseif active and state.attached then
        action = "暂停研究"
    elseif active or started then
        action = "继续研究"
    elseif needs_payment then
        action = choose_payment and "交材料研究" or "交磁盘研究"
    end
    self.research_button:SetText(action)
    if active or (allowed and state.active == nil) then self.research_button:Enable() else self.research_button:Disable() end
    local text
    if state.notice_id == node.tech_id and state.notice ~= nil then
        text = state.notice
    elseif active then
        text = string.format("%d / %d 秒", progress, def.duration)
        if state.status and state.status ~= "研究中" then text = state.status .. " · " .. text end
    elseif complete then
        text = def.upgrade and "本阶段升级已满" or ""
    elseif not allowed then
        text = reason
        if reason == Research.SCAN_REQUIRED then
            text = string.format("已扫描 %d / %d 种不同生物", state.scans or 0, def.scans)
        end
    elseif state.active ~= nil then
        text = "请先暂停正在进行的研究"
    elseif node.point.cap then
        text = string.format("当前 %d / %d %s · 每次强化 1 次", Research.GetUpgradeLevel(self.owner, def.upgrade), def.cap, STAGE_UNITS[def.upgrade])
    elseif def.upgrade ~= nil then
        text = string.format("当前 %d / %d 级 · 靠近实验室启动", Research.GetUpgradeLevel(self.owner, def.upgrade), Research.GetCap(def))
    else
        text = "靠近已供电的实验室启动"
    end
    SetDetailText(self.research_status, text or "", STATUS_WIDTH, 23)
end

local TASK_BOOK_TABS = {
    { label = "状态", icon = "status", build_page = TaskPage },
    { label = "任务", icon = "tasks", build_page = TaskListPage },
    { label = "数据", icon = "data", build_page = DataPage },
    { label = "研究", icon = "tech", build_page = TechPage },
}

local KeiTaskBookWidget = Class(Widget, function(self, owner, initial_tab, on_close)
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
    close:SetOnClick(on_close)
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
end

return KeiTaskBookWidget
