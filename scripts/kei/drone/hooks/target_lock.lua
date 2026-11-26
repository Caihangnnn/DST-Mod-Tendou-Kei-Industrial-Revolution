local TargetLock = require("kei/drone/target_lock")
local RPC_NAMESPACE = "TendouKei"

AddModRPCHandler(RPC_NAMESPACE, "LockRotorTarget", function(player, controller, target)
    if type(controller) == "table" and controller.LockDroneTarget ~= nil and controller:IsValid() then
        controller:LockDroneTarget(player, target)
    end
end)

if TheNet:IsDedicated() then return end

local UIAnim = require("widgets/uianim")

local function EndSelection(hud)
    if hud.kei_rotor_target_cursor ~= nil then
        hud.kei_rotor_target_cursor:Kill()
        hud.kei_rotor_target_cursor = nil
    end
end

local function GetPointerTarget(owner, gamepad)
    if gamepad then
        local pc = owner.components.playercontroller
        return pc:GetControllerTarget() or pc:GetControllerAttackTarget()
    end
    return TheInput:GetWorldEntityUnderMouse()
end

local function StartSelection(hud, controller)
    EndSelection(hud)
    local gamepad = TheInput:ControllerAttached() and not TheFrontEnd.tracking_mouse
    local parent = gamepad and hud or hud.controls.mousefollow
    local cursor = parent:AddChild(UIAnim())
    hud.kei_rotor_target_cursor = cursor
    cursor.controller = controller
    cursor.gamepad = gamepad
    cursor:SetClickable(false)
    cursor:SetScale(.22)
    local anim = cursor:GetAnimState()
    anim:SetBank(TargetLock.BANK)
    anim:SetBuild(TargetLock.BANK)
    anim:PlayAnimation("selecting", true)
    anim:SetMultColour(.78, .86, .95, .85)
    cursor.OnUpdate = function()
        if TheFrontEnd:GetActiveScreen() ~= hud or TheFrontEnd.textProcessorWidget ~= nil
            or hud:IsSpellWheelOpen() or hud:IsCraftingOpen()
            or not controller:IsValid() or not controller.components.spellbook:CanBeUsedBy(hud.owner) then
            EndSelection(hud)
            return
        end
        local target = GetPointerTarget(hud.owner, gamepad)
        if gamepad then
            local x, y, z = (target or hud.owner).Transform:GetWorldPosition()
            cursor:SetPosition(TheSim:GetScreenPos(x, y + 1, z))
        end
        local selectable = TargetLock.IsSelectable(target)
        if cursor.selectable ~= selectable then
            cursor.selectable = selectable
            if selectable then
                anim:SetMultColour(1, 1, 1, 1)
            else
                anim:SetMultColour(.78, .86, .95, .85)
            end
        end
    end
    cursor:StartUpdating()
end

AddClassPostConstruct("screens/playerhud", function(hud)
    hud.StartKeiRotorTargetSelection = StartSelection

    local on_control = hud.OnControl
    function hud:OnControl(control, down)
        local cursor = self.kei_rotor_target_cursor
        if cursor ~= nil then
            -- 前端会把鼠标左键转成 ACCEPT。按下和松开都由选取处理，
            -- 所以点生物、物品或空地时不会同时攻击、拾取或行走。
            if control == CONTROL_ACCEPT or control == CONTROL_PRIMARY then
                if not down then
                    local target = GetPointerTarget(self.owner, cursor.gamepad)
                    if TargetLock.IsSelectable(target) then
                        SendModRPCToServer(MOD_RPC[RPC_NAMESPACE].LockRotorTarget, cursor.controller, target)
                        EndSelection(self)
                    end
                end
                return true
            elseif control == CONTROL_SECONDARY or control == CONTROL_CANCEL then
                if not down then EndSelection(self) end
                return true
            end
        end
        return on_control(self, control, down)
    end

    local on_lose_focus = hud.OnLoseFocus
    function hud:OnLoseFocus()
        EndSelection(self)
        return on_lose_focus(self)
    end
end)
