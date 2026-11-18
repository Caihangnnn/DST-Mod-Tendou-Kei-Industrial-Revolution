local RotorSurveyRegistry = require("kei/drone/registry")
local ClientSettings = require("kei/client_settings")

if not TheNet:IsDedicated() and TheInput ~= nil then
    local key_held = false

    ClientSettings:RegisterActionHandler("rotor", function()
        if key_held then return end
        key_held = true

        local player = ThePlayer
        local hud = player ~= nil and player.HUD or nil
        if hud == nil or TheFrontEnd:GetActiveScreen() ~= hud or TheFrontEnd.textProcessorWidget ~= nil then
            return
        end

        local open = hud:GetCurrentOpenSpellBook()
        if open ~= nil and open:HasTag("kei_rotor_survey_controller") then
            hud:CloseSpellWheel()
            return
        end
        if not player:HasTag("kei") or hud:HasInputFocus() then return end

        local controller = RotorSurveyRegistry.FindControllerInOwner(player, player.userid)
        local book = controller ~= nil and controller.components.spellbook or nil
        if book ~= nil and book:CanBeUsedBy(player) then
            book:OpenSpellBook(player)
        end
    end, function()
        key_held = false
    end)
end
