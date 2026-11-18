local RotorSurveyRegistry = require("kei/drone/registry")
local ClientSettings = require("kei/client_settings")

if not TheNet:IsDedicated() and TheInput ~= nil then
    local function UseRotorShortcut(pilot)
        local player = ThePlayer
        local hud = player ~= nil and player.HUD or nil
        if hud == nil or TheFrontEnd:GetActiveScreen() ~= hud or TheFrontEnd.textProcessorWidget ~= nil then
            return
        end

        local open = hud:GetCurrentOpenSpellBook()
        local rotor_wheel = open ~= nil and open:HasTag("kei_rotor_survey_controller")
        if rotor_wheel and not pilot then
            hud:CloseSpellWheel()
            return
        end
        if not player:HasTag("kei") or (not rotor_wheel and hud:HasInputFocus()) then return end

        local controller = RotorSurveyRegistry.FindControllerInOwner(player, player.userid)
        local book = controller ~= nil and controller.components.spellbook or nil
        if book == nil or not book:CanBeUsedBy(player) then return end
        if not pilot then
            book:OpenSpellBook(player)
            return
        end
        if (open ~= nil and open ~= controller) or hud:IsCraftingOpen() or hud:IsCommandWheelOpen() then
            return
        end

        -- 和点击轮盘一样，先选择技能，再由物品栏发出一次驾驶动作。
        for id, item in ipairs(book.items) do
            if item.kei_skill == "pilot" and item.execute ~= nil then
                book:SelectSpell(id)
                item.execute(controller)
                if hud:GetCurrentOpenSpellBook() == controller then hud:CloseSpellWheel(true) end
                return
            end
        end
    end

    ClientSettings:RegisterActionHandler("rotor", function() UseRotorShortcut(false) end)
    ClientSettings:RegisterActionHandler("rotor_pilot", function() UseRotorShortcut(true) end)
end
