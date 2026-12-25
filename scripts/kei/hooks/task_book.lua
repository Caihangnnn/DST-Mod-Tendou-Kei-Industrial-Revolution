local KeiTaskBookScreen = require("screens/kei_task_book_screen")

AddPopup("KEI_TASK_BOOK")

AddModRPCHandler("TendouKei", "SubmitTask", function(player, task_id)
    if player ~= nil and player.prefab == "kei" and type(task_id) == "string"
        and player.components.kei_taskbook ~= nil
    then
        player.components.kei_taskbook:SubmitTask(task_id)
    end
end)

AddModRPCHandler("TendouKei", "SetTaskShares", function(player, task_id, shares)
    if player ~= nil and player.prefab == "kei" and type(task_id) == "string"
        and player.components.kei_taskbook ~= nil
    then
        player.components.kei_taskbook:SetTaskShares(task_id, shares)
    end
end)

AddModRPCHandler("TendouKei", "RefuseTask", function(player, task_id)
    if player ~= nil and player.prefab == "kei" and type(task_id) == "string"
        and player.components.kei_taskbook ~= nil
    then
        player.components.kei_taskbook:RefuseTask(task_id)
    end
end)

-- The task book only exposes the Kei base skins. Keep the allow-list on
-- the server so the client cannot request an arbitrary skin name.
local KEI_TASK_BOOK_SKINS = {
    kei_none = true,
    kei_skin_decagrammaton = true,
    kei_skin_rulutieh = true,
    kei_skin_whalemaid = true,
    kei_skin_izumi_konata = true,
    kei_skin_suzumiya_haruhi = true,
}

AddModRPCHandler("TendouKei", "SetKeiTaskBookSkin", function(player, skin_name)
    if player == nil
        or player.prefab ~= "kei"
        or player:HasTag("playerghost")
        or type(skin_name) ~= "string"
        or not KEI_TASK_BOOK_SKINS[skin_name]
        or player.components.skinner == nil
    then
        return
    end

    if player.components.skinner.skin_name ~= skin_name then
        player.components.skinner:SetSkinName(skin_name)
        local cradle = player.kei_dormant_visual
        if cradle ~= nil and cradle:IsValid() and cradle.components.skinner ~= nil then
            cradle.components.skinner:CopySkinsFromPlayer(player, true)
        end
    end
end)

POPUPS.KEI_TASK_BOOK.fn = function(inst, show)
    if inst.HUD == nil then return end
    if not show then
        inst.HUD:CloseKeiTaskBookScreen()
    elseif not inst.HUD:OpenKeiTaskBookScreen() then
        POPUPS.KEI_TASK_BOOK:Close(inst)
    end
end

AddClassPostConstruct("screens/playerhud", function(self)
    function self:OpenKeiTaskBookScreen()
        if self.owner == nil or not self.owner:HasTag("kei") then
            return false
        end
        if self.kei_taskbookscreen == nil then
            local embedded = not TheInput:ControllerAttached()
            local book = KeiTaskBookScreen(self.owner, embedded)
            self.kei_taskbookscreen = book
            if embedded then
                self:AddChild(book)
            else
                self:OpenScreenUnderPause(book)
            end
        end
        return true
    end

    function self:CloseKeiTaskBookScreen()
        if self.kei_taskbookscreen ~= nil then
            self.kei_taskbookscreen:Close()
        end
    end

    local OnControl = self.OnControl
    function self:OnControl(control, down, ...)
        local book = self.kei_taskbookscreen
        if book ~= nil and book.embedded and TheFrontEnd.textProcessorWidget == nil
            and book:HandleDismissControl(control, down) then
            return true
        end
        return OnControl(self, control, down, ...)
    end
end)
