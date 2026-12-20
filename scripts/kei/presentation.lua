-- Kei 的前端头像资源已统一为小写 kei；这里只保留角色按钮的展示微调。
local KEI_PREFAB = "kei"
local TaskBookSkin = require "widgets/kei_task_book_skin"
local TASK_BOOK_LAUNCHER_SCALE = .85

CHARACTER_BUTTON_OFFSET[KEI_PREFAB] = -45
CHARACTER_BUTTON_SCALE[KEI_PREFAB] = CHARACTER_BUTTON_SCALE.default

local function BindTaskBookButton(inventorybar)
    local button = inventorybar.inspectcontrol
    if button == nil or button.icon == nil or button._kei_taskbook_bound then return end
    button._kei_taskbook_bound = true

    -- The protocol column above the inventory shares the icon's centre.
    local centre = button.icon:GetPosition()
    local width, height = button.icon:GetSize()
    local scale_x, scale_y = button.icon:GetLooseScale()
    local frame_w, frame_h = button.image:GetSize()
    local frame_x, frame_y = button.image:GetLooseScale()
    frame_w, frame_h = frame_w * frame_x * TASK_BOOK_LAUNCHER_SCALE, frame_h * frame_y * TASK_BOOK_LAUNCHER_SCALE
    TaskBookSkin.ReskinButton(button, "launcher", frame_w, frame_h)
    button.image:SetPosition(centre)
    if button.highlight ~= nil then
        button.highlight:SetTexture(TaskBookSkin.atlas, "selection.tex")
        button.highlight:ScaleToSize(frame_w + 2, frame_h + 2)
        button.highlight:SetPosition(centre)
    end
    button.icon:SetTexture(TaskBookSkin.atlas, "journal.tex")
    button.icon:ScaleToSize(width * scale_x * TASK_BOOK_LAUNCHER_SCALE, height * scale_y * TASK_BOOK_LAUNCHER_SCALE)
    TaskBookSkin.Hint(button, "冒险手记（右键展开或收起协议槽）", 45)
    button:SetOnClick(function()
        local owner = inventorybar.owner
        if owner ~= nil and owner:IsValid() and POPUPS.KEI_TASK_BOOK ~= nil then
            -- Use the client popup handler, as with the task book hotkey.
            POPUPS.KEI_TASK_BOOK.fn(owner, true)
        end
    end)
end

AddClassPostConstruct("widgets/inventorybar", function(self)
    if self.owner == nil or not self.owner:HasTag("kei") then return end
    BindTaskBookButton(self)

    local old_Rebuild = self.Rebuild
    self.Rebuild = function(inventorybar, ...)
        local result = old_Rebuild(inventorybar, ...)
        BindTaskBookButton(inventorybar)
        return result
    end
end)

local function AddKeiExperienceDisplay(self)
    if self.owner == nil or not self.owner:HasTag("kei") then
        return
    end

    local KeiExperienceBadge = require("widgets/kei_experiencebadge")
    self.kei_experience = self:AddChild(KeiExperienceBadge(self.owner))
    self.kei_experience:SetPosition(self.column1-50, 35, 0)

    local function UpdateExperience()
        if self.kei_experience == nil then
            return
        end
        local current = self.owner._kei_experience_current ~= nil
            and self.owner._kei_experience_current:value()
            or 0
        local max = self.owner._kei_experience_max ~= nil
            and self.owner._kei_experience_max:value()
            or (TUNING.KEI_EXPERIENCE_BASE_MAX or 1000)
        local total = self.owner._kei_experience_total ~= nil
            and self.owner._kei_experience_total:value()
            or current
        self.kei_experience:SetValues(current, max, total)
    end

    self.inst:ListenForEvent("kei_experience_dirty", UpdateExperience, self.owner)
    UpdateExperience()

    -- Client HUD mods finish constructing and placing their numeric backings
    -- after the stock status display constructor.
    self.inst:DoStaticTaskInTime(0, function()
        require("widgets/kei_statusreadouts")(self)
    end)

    local old_SetGhostMode = self.SetGhostMode
    function self:SetGhostMode(ghostmode, ...)
        old_SetGhostMode(self, ghostmode, ...)
        if self.kei_experience ~= nil then
            if ghostmode then
                self.kei_experience:Hide()
            else
                self.kei_experience:Show()
            end
        end
    end

    if self.owner:HasTag("playerghost") then
        self.kei_experience:Hide()
    end
end

AddClassPostConstruct("widgets/statusdisplays", AddKeiExperienceDisplay)
