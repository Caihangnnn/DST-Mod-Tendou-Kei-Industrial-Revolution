-- 电力线 / 信号线及节点 Prefab 工厂。
local Power = require("kei/power/system")
local Automation = require("kei/power/automation")

-- Nodes are small ground sprites, so their render bounds are too small for
-- comfortable mouse targeting.  This is only the invisible physics hit
-- radius; it does not scale the node animation.
local POWER_NODE_HIT_RADIUS = 1

local WIRE_ASSETS = {
    Asset("ANIM", "anim/kei_utilities_electric.zip"),
    Asset("ANIM", "anim/kei_utilities_electric_conduct.zip"),
    Asset("ANIM", "anim/kei_utilities_electric_conduct_hiwatt.zip"),
    Asset("ANIM", "anim/kei_logic_wires.zip"),
}

local function SetWireAnim(inst, animation)
    if inst == nil or inst.AnimState == nil then
        return
    end
    animation = animation or "None"
    inst.AnimState:PlayAnimation(animation, true)

    -- Keep every wire below characters.  The corner piece is drawn above
    -- straight pieces so its joint covers the straight-wire ends cleanly.
    inst.AnimState:SetLayer(LAYER_BACKGROUND)
    local is_one_way = animation == "L"
        or animation == "U"
        or animation == "D"
        or animation == "R"
    local is_corner = animation == "LD"
        or animation == "LU"
        or animation == "RD"
        or animation == "RU"
        or animation == "LR_UD_Bridge"
    inst.AnimState:SetSortOrder(is_one_way and -1 or (is_corner and 1 or 0))
end

local function SetWireScale(inst, animation, scale)
    scale = scale or 1
    if animation == "UD" then
        inst.AnimState:SetScale(1, scale)
    elseif animation == "LR" then
        inst.AnimState:SetScale(scale, 1)
    else
        inst.AnimState:SetScale(1, 1)
    end
end

local function SetWireBuild(inst, grade)
    if inst == nil or inst.AnimState == nil then
        return
    end
    inst.AnimState:SetBank(grade or "kei_utilities_electric")
    inst.AnimState:SetBuild(grade or "kei_utilities_electric")
end

local function SetWireKind(inst, kind)
    if inst == nil or inst.AnimState == nil then
        return
    end
    local build = inst.kei_power_wire_build
    if not inst.kei_power_is_node then
        build = kind == "signal"
            and "kei_logic_wires"
            or (inst.kei_power_grade or "kei_utilities_electric")
    end
    inst.AnimState:SetBank(build or "kei_utilities_electric")
    inst.AnimState:SetBuild(build or "kei_utilities_electric")
end


local function RestoreConnections(inst, newents, data)
    Power.LoadPostPass(inst, newents, data)
end

local function WireOnHammered(inst)
    if inst:HasTag("kei_power_node") then
        -- A node owns the saved connection table.  Remove its visual
        -- segments before removing the node so no orphaned wire remains.
        Power.DisconnectAll(inst)
        inst:Remove()
        return
    end

    -- Every straight piece and corner belongs to one logical route.  A
    -- hammer hit on any visible piece therefore disconnects and removes the
    -- complete wire between its two endpoint nodes.
    if inst.kei_power_route ~= nil
        and Power.DisconnectRoute(inst.kei_power_route)
    then
        return
    end

    inst:Remove()
end

local function MakeWire(prefab, is_node, wire_kind, visual_build, default_animation, node_type)
    local function fn()
        local inst = CreateEntity()
        inst.entity:AddTransform()
        inst.entity:AddAnimState()
        inst.entity:AddNetwork()

        if is_node then
            -- Use a physics shape as the mouse hit area, while keeping it out
            -- of gameplay collision.  The ground-only mask prevents the
            -- node from blocking characters, items, or other obstacles.
            local physics = inst.entity:AddPhysics()
            physics:SetMass(0)
            physics:SetCollisionGroup(COLLISION.OBSTACLES)
            physics:ClearCollisionMask()
            physics:SetCollisionMask(COLLISION.GROUND)
            physics:SetSphere(POWER_NODE_HIT_RADIUS)
            physics:SetDontRemoveOnSleep(true)
        end

        local default_kind = wire_kind or "power"
        local default_build = visual_build or (default_kind == "signal"
            and "kei_logic_wires"
            or "kei_utilities_electric")
        inst.AnimState:SetBank(default_build)
        inst.AnimState:SetBuild(default_build)
        inst.AnimState:PlayAnimation("None", true)
        inst.AnimState:SetOrientation(ANIM_ORIENTATION.OnGround)
        inst.AnimState:SetLayer(LAYER_BACKGROUND)
        inst.AnimState:SetSortOrder(0)
        inst.kei_power_grade = default_build
        inst.kei_power_wire_kind = default_kind
        inst.kei_power_wire_build = default_build
        inst.kei_power_is_node = is_node == true
        inst.kei_power_node_type = is_node and (node_type or default_kind) or nil

        inst:AddTag("kei_power_wire")
        if is_node then
            inst:AddTag("kei_power_node")
            inst:AddTag("inspectable")
        end
        inst._kei_power_grade = net_hash(inst.GUID, prefab .. "._grade", "keipowergradedirty")
        inst._kei_wire_animation = net_hash(inst.GUID, prefab .. "._animation", "keiwiregeometrydirty")
        inst._kei_wire_length = net_float(inst.GUID, prefab .. "._length", "keiwiregeometrydirty")
        inst._kei_wire_rotation = net_float(inst.GUID, prefab .. "._rotation", "keiwiregeometrydirty")
        inst._kei_wire_kind = net_hash(inst.GUID, prefab .. "._kind", "keiwiregeometrydirty")
        if default_kind == "signal" then
            Automation.InitIndicator(inst)
        end
        inst.entity:SetPristine()

        if not TheWorld.ismastersim then
            inst:ListenForEvent("keipowergradedirty", function(entity)
                local grade = entity._kei_power_grade:value()
                if grade ~= nil and grade ~= "" then
                    SetWireKind(entity, entity.kei_power_wire_kind)
                end
            end)
            inst:ListenForEvent("keiwiregeometrydirty", function(entity)
                local animation = entity._kei_wire_animation:value()
                local length = entity._kei_wire_length:value()
                local rotation = entity._kei_wire_rotation:value()
                local kind = entity._kei_wire_kind:value()
                if animation ~= nil and animation ~= "" then
                    SetWireKind(entity, kind)
                    SetWireAnim(entity, animation)
                    -- A connection is made from repeated fixed-size pieces;
                    -- `length` carries the per-grade visual scale.
                    SetWireScale(entity, animation, length)
                    entity.Transform:SetRotation(rotation or 0)
                end
            end)
            return inst
        end

        inst.SetPowerGrade = function(entity, grade)
            entity.kei_power_grade = grade or "kei_utilities_electric"
            entity._kei_power_grade:set(grade or "kei_utilities_electric")
            SetWireKind(entity, entity.kei_power_wire_kind)
        end

        inst.SetWireKind = function(entity, kind)
            entity.kei_power_wire_kind = kind or "power"
            entity._kei_wire_kind:set(kind or "power")
            SetWireKind(entity, kind)
        end

        inst.SetWireGeometry = function(entity, animation, length, rotation)
            SetWireAnim(entity, animation or "LR")
            -- `length` is the per-piece visual scale.  It is not the total
            -- route length; long routes are split into repeated pieces.
            local scale = length or 1
            SetWireScale(entity, animation, scale)
            entity.Transform:SetRotation(rotation or 0)
            entity._kei_wire_animation:set(animation or "None")
            entity._kei_wire_length:set(scale)
            entity._kei_wire_rotation:set(rotation or 0)
            entity.kei_power_wire_animation = animation
            entity.kei_power_wire_length = scale
        end

        inst:SetPowerGrade(default_build)
        inst:SetWireKind(default_kind)
        inst:SetWireGeometry(default_animation or "None", 1)
        inst.OnSave = function(entity, data)
            data.grade = entity.kei_power_grade
        end
        inst.OnLoad = function(entity, data)
            if data ~= nil and data.grade ~= nil then
                entity:SetPowerGrade(data.grade)
            end
            if data ~= nil and data.wire_kind ~= nil then
                entity:SetWireKind(data.wire_kind)
            end
        end

        inst:AddComponent("workable")
        inst.components.workable:SetWorkAction(ACTIONS.HAMMER)
        inst.components.workable:SetWorkLeft(1)
        inst.components.workable:SetOnFinishCallback(WireOnHammered)
        if not is_node then
            inst.persists = false
        else
            inst:ListenForEvent("onremove", Power.DisconnectAll)
            if default_kind == "signal" then require("kei/power/signal").RegisterJunction(inst) end
            inst.OnSave = function(entity, data)
                data.grade = entity.kei_power_grade
                data.wire_kind = entity.kei_power_wire_kind
                return Power.SaveConnections(entity, data)
            end
            inst.OnLoadPostPass = RestoreConnections
        end
        return inst
    end

    return Prefab(prefab, fn, WIRE_ASSETS)
end

return MakeWire