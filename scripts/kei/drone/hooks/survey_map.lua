-- 旋翼调查仪复用 WX-78 旋翼测绘机的地图选中、航线和 mapdeliverable 流程。

local function IsKeiSurveyor(drone, doer)
    if drone == nil
        or not drone:IsValid()
        or not drone:HasTag("kei_rotor_surveyor")
        or doer == nil
        or doer.userid == nil
    then
        return false
    end

    local userid = drone._kei_drone_owner_userid
    if drone._kei_drone_owner_userid_net ~= nil then
        userid = drone._kei_drone_owner_userid_net:value()
    end
    return userid ~= nil and userid ~= "" and userid == doer.userid
end

local function IsMapControllableSurveyor(drone)
    if drone == nil or not drone:IsValid() or drone.sg == nil then
        return false
    end
    local state = drone.sg.currentstate
    return state ~= nil and state.name == "flight"
end

local function GetSurveyorFromMapIcon(mapent)
    if mapent ~= nil and mapent:HasTag("globalmapicon") then
        return mapent._target
    end
    return mapent
end

local function IsKeiAction(act)
    return act ~= nil and act.doer ~= nil and act.doer:HasTag("kei")
end

local old_select_check = ACTIONS.MAPSCOUTSELECT_MAP.maponly_checkvalidpos_fn
local old_select_pre_cb = ACTIONS.MAPSCOUTSELECT_MAP.pre_action_cb
local old_select_fn = ACTIONS.MAPSCOUTSELECT_MAP.fn
local old_move_check = ACTIONS.MAPSCOUT_MAP.maponly_checkvalidpos_fn
local old_toofar_check = ACTIONS.MAPSCOUT_MAP_TOOFAR.maponly_checkvalidpos_fn
local old_move_pre_cb = ACTIONS.MAPSCOUT_MAP.pre_action_cb
local old_move_fn = ACTIONS.MAPSCOUT_MAP.fn

-- 右键无人机的原版地图图标，进入原版的 SetNewMapTarget 选点模式。
ACTIONS.MAPSCOUTSELECT_MAP.maponly_checkvalidpos_fn = function(act)
    if act ~= nil and act.doer ~= nil and act.doer:HasTag("kei") then
        local act_pos = act:GetActionPoint()
        if act_pos == nil then
            return false
        end

        local x, y, z = act_pos:Get()
        local mapent = FindClosestMapIconInRange(
            "kei_rotor_surveyor",
            x,
            y,
            z,
            TUNING.KEI_ROTOR_MAP_SELECT_DETECTION_RADIUS or 10,
            act.doer
        )
        -- FindClosestMapIconInRange 使用自定义登记名时只会返回 Kei 的
        -- global icon；航程方法再作为第二层类型校验，避免误选其他图标。
        if mapent == nil or mapent.GetDroneRange == nil then
            return false, "NOTARGET"
        end
        local drone = GetSurveyorFromMapIcon(mapent)
        if drone ~= nil
            and (not IsKeiSurveyor(drone, act.doer)
                or not IsMapControllableSurveyor(drone))
        then
            return false, "NOTARGET"
        end
        return true, nil, x, z, mapent
    end

    return old_select_check(act)
end

-- 选中无人机后，复用原版地图界面的目标状态，而不是只改变合法性检查。
ACTIONS.MAPSCOUTSELECT_MAP.pre_action_cb = function(act)
    if not IsKeiAction(act) then
        if old_select_pre_cb ~= nil then
            return old_select_pre_cb(act)
        end
        return
    end
    if act.doer.HUD ~= nil
        and act.doer.HUD:IsMapScreenOpen()
    then
        local valid, _, _, _, mapent = ACTIONS.MAPSCOUTSELECT_MAP.maponly_checkvalidpos_fn(act)
        if valid then
            local mapscreen = TheFrontEnd:GetActiveScreen()
            if mapscreen ~= nil then
                mapscreen:SetNewMapTarget(mapent, ACTIONS.MAPSCOUT_MAP)
            end
        end
    end
end

ACTIONS.MAPSCOUTSELECT_MAP.fn = function(act)
    if not IsKeiAction(act) then
        if old_select_fn ~= nil then
            return old_select_fn(act)
        end
        return true
    end
    return true
end

-- 选中后的左键沿用原版距离限制和 MAPSCOUT_MAP 的视觉航线。
ACTIONS.MAPSCOUT_MAP.maponly_checkvalidpos_fn = function(act)
    if act ~= nil and act.doer ~= nil and act.doer:HasTag("kei") then
        local mapent = act.target
        local drone = GetSurveyorFromMapIcon(mapent)
        if mapent == nil
            or mapent.GetDroneRange == nil
            or (drone ~= nil
                and (not IsKeiSurveyor(drone, act.doer)
                    or not IsMapControllableSurveyor(drone)))
        then
            return false
        end

        local act_pos = act:GetActionPoint()
        if act_pos == nil then
            return false
        end

        local x, _, z = act_pos:Get()
        local x1, _, z1 = act.doer.Transform:GetWorldPosition()
        local range = mapent:GetDroneRange(act.doer)
        local dx, dz = x - x1, z - z1
        local distance = math.sqrt(dx * dx + dz * dz)
        local limited_distance = math.min(distance, range)
        if distance > 0 then
            dx, dz = dx / distance, dz / distance
        end
        return true, nil, dx * limited_distance + x1, dz * limited_distance + z1, mapent
    end

    return old_move_check(act)
end

ACTIONS.MAPSCOUT_MAP_TOOFAR.maponly_checkvalidpos_fn = function(act)
    if IsKeiAction(act) then
        return ACTIONS.MAPSCOUT_MAP.maponly_checkvalidpos_fn(act)
    end
    if old_toofar_check ~= nil then
        return old_toofar_check(act)
    end
    return false
end

-- 发送航向前清理地图的选中状态，并将目标点交给 mapdeliverable。
ACTIONS.MAPSCOUT_MAP.pre_action_cb = function(act)
    if not IsKeiAction(act) then
        if old_move_pre_cb ~= nil then
            return old_move_pre_cb(act)
        end
        return
    end
    if act.doer.HUD ~= nil
        and act.doer.HUD:IsMapScreenOpen()
    then
        local mapscreen = TheFrontEnd:GetActiveScreen()
        if mapscreen ~= nil then
            mapscreen:SetNewMapTarget(nil, nil)
        end
    end
end

ACTIONS.MAPSCOUT_MAP.fn = function(act)
    if not IsKeiAction(act) then
        if old_move_fn ~= nil then
            return old_move_fn(act)
        end
        return false
    end

    local valid, reason, act_posx, act_posz, mapent =
        ACTIONS.MAPSCOUT_MAP.maponly_checkvalidpos_fn(act)
    if not valid then
        return valid, reason
    end

    local target = mapent
    if target ~= nil and target:HasTag("globalmapicon") then
        target = target._target
    end

    if target ~= nil and target.components ~= nil
        and target.components.mapdeliverable ~= nil
    then
        target.components.mapdeliverable:Stop()
        return target.components.mapdeliverable:SendToPoint(
            Vector3(act_posx, 0, act_posz),
            act.doer
        )
    end

    return false
end

if not TheNet:IsDedicated() then
    local atlas = "images/map_icons/kei_drone.xml"
    local image = "kei_drone.png"
    local red, green, blue = 64 / 255, 165 / 255, 1

    local function SetSurveyorMarker(marker)
        local width, height = marker:GetSize()
        local size = math.min(width, height)
        marker:SetTexture(atlas, image)
        marker:SetSize(size, size)
    end

    AddClassPostConstruct("screens/mapscreen", function(screen)
        local process = screen.ProcessLMBDecorations
        local was_kei_scout = false
        screen.ProcessLMBDecorations = function(self, lmb, fresh)
            local kei_scout = (lmb.action == ACTIONS.MAPSCOUT_MAP or lmb.action == ACTIONS.MAPSCOUT_MAP_TOOFAR)
                and lmb.target ~= nil and (lmb.target.prefab == "kei_rotor_surveyor_globalicon"
                    or lmb.target.prefab == "kei_rotor_surveyor")
            -- 原版只在动作改变时重建控件，同一个探索动作也可能换到另一架无人机。
            if not fresh and kei_scout ~= was_kei_scout then
                self:RemoveLMBDecorations()
                fresh = true
            end
            was_kei_scout = kei_scout
            process(self, lmb, fresh)
            if kei_scout then
                local endpoint, line, cursor, overflow = unpack(self.decorationdata.lmbents)
                if fresh then
                    SetSurveyorMarker(endpoint)
                    SetSurveyorMarker(cursor)
                    line:SetTint(red * .9, green * .9, blue * .9, .5)
                    overflow:SetTint(red * .7, green * .7, blue * .7, .5)
                end
                -- 原版每次绘制都会按是否超出航程更新中心线的透明度。
                line.centerbar:SetTint(red, green, blue, line.centerbar.tint[4])
            end
        end
    end)
end
