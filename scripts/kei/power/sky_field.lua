-- The umbrella component is shared by clients and server. It registers its
-- actual radius with weather, lunar hail and rain particles.
local RADIUS = TUNING.SHADE_CANOPY_RANGE_SMALL
local RADIUS_SQ = RADIUS * RADIUS
local SKY = { WATTS = 600, RADIUS = RADIUS }
local BANK = "kei_sky_field"
local HIT = "kei_sky_deflect_fx"
-- Height of the equator. The centre of the cap is another radius above it.
local SPRING = 3.4
local DEPLOY, CLOSE = 36, 20 -- 30 fps

-- Keep precipitation clipping without the void umbrella's fullscreen image,
-- fisheye, or barrier hum sound. An overlapping void umbrella still sends its
-- own enter / inside / exit events and barrier sound.
local client_fields = setmetatable({}, { __mode = "k" })

function SKY.WatchWeather(watcher)
    local update = watcher.OnUpdate

    function watcher:OnUpdate(dt)
        self._kei_sheltered = nil
        if next(client_fields) == nil then return update(self, dt) end
        local x, _, z = self.inst.Transform:GetWorldPosition()
        local domes = GetRainDomesAtXZ(x, z)
        for i = #domes, 1, -1 do
            if domes[i].prefab == BANK then
                self._kei_sheltered = true
                table.remove(domes, i)
            end
        end
        if not self._kei_sheltered then return update(self, dt) end
        local visible = #domes > 0
        if self.underdome ~= visible then
            self.underdome = visible
            self.inst:PushEvent(visible and "enterraindome" or "exitraindome")
        end
        if visible then self.inst:PushEvent("underraindomes", domes) end
    end
end

function SKY.Cools(player)
    if not player:HasTag("player") or TheWorld:HasTag("cave") then return false end
    local x, _, z = player.Transform:GetWorldPosition()
    for _, dome in ipairs(GetRainDomesAtXZ(x, z)) do
        if dome.prefab == BANK then return true end
    end
    return false
end

local function DeflectFn()
    local inst = CreateEntity()
    inst.entity:AddTransform()
    inst.entity:AddAnimState()
    inst.entity:AddNetwork()
    inst:AddTag("FX")
    inst:AddTag("NOCLICK")
    inst.persists = false
    inst.AnimState:SetBank(BANK)
    inst.AnimState:SetBuild(BANK)
    inst.AnimState:SetLightOverride(1)
    inst.AnimState:PlayAnimation("deflect")
    inst.entity:SetPristine()
    if TheWorld.ismastersim then
        -- A sleeping FX on a headless shard can miss animover.
        inst:DoTaskInTime(20 * FRAMES, inst.Remove)
    end
    return inst
end

function SKY.DeflectPrefab()
    return Prefab(HIT, DeflectFn, { Asset("ANIM", "anim/" .. BANK .. ".zip") })
end

-- Ordinary earthquakes and Antlion cave-ins share the quaker's airborne
-- debris. A quake_blocker would affect a 40-unit circle, well past the rim.
local SPLASH = 2
local ROCKS = { "quakedebris", "caveindebris" }
local SKIP = { "INLIMBO" }
local TARGETS = { "_combat", "NPC_workable", "structure", "smashable", "quakedebris", "_inventoryitem" }

local function Inside(cx, cz, x, z)
    return (cx - x)^2 + (cz - z)^2 <= RADIUS_SQ
end

-- At the very edge a rock just outside the canopy can still hit a player
-- or a structure inside. Intercept those impacts, not an extra ring of land.
local function CoveredImpact(cx, cz, x, z)
    if Inside(cx, cz, x, z) then return true end
    for _, target in ipairs(TheSim:FindEntities(x, 0, z, SPLASH, nil, SKIP, TARGETS)) do
        local tx, _, tz = target.Transform:GetWorldPosition()
        if Inside(cx, cz, tx, tz) then return true end
    end
    return false
end

-- Match the surface of the spherical shell. For an impact which only
-- grazes the protected area, clamp to the height of the outer edge.
local function ShellHeight(cx, cz, x, z)
    local d2 = (cx - x)^2 + (cz - z)^2
    if d2 > (RADIUS + SPLASH)^2 then return nil end
    return SPRING + math.sqrt(math.max(0, RADIUS_SQ - d2))
end

-- Only sample individual falling rocks frame-by-frame near the surface.
-- Bound each burst by the next broad query and stop it as soon as power
-- goes away. The Guardian's obstacles must always follow their usual fall.
local SCAN_FRAMES = 6
local function CheckRock(inst, obj, x, z, remaining)
    if not inst.components.raindome.enabled or not obj:IsValid()
        or obj.prefab == "ruins_cavein_obstacle" or obj.persists
        or obj.updatetask == nil or obj.shadow == nil
        or obj.shadow.prefab ~= "warningshadow" or not obj.shadow:IsValid() then
        return
    end
    local tx, ty, tz = obj.Transform:GetWorldPosition()
    local height = ShellHeight(x, z, tx, tz)
    if not height then return end
    local gap = ty - height
    if gap <= .6 then
        if CoveredImpact(x, z, tx, tz) then
            obj:Remove() -- The native fall handler also removes the linked shadow.
            local fx = SpawnPrefab(HIT)
            if fx ~= nil then fx.Transform:SetPosition(tx, height, tz) end
        end
    elseif remaining > 0 and gap <= 12 then
        inst:DoTaskInTime(FRAMES, CheckRock, obj, x, z, remaining - 1)
    end
end

local function Intercept(inst, x, z)
    for _, obj in ipairs(TheSim:FindEntities(x, SPRING + RADIUS * .5, z, RADIUS + 7, nil, SKIP, ROCKS)) do
        CheckRock(inst, obj, x, z, SCAN_FRAMES - 1)
    end
end

local function Protect(inst)
    local rain = inst.components.raindome
    if not rain.enabled then return end
    local x, _, z = inst.Transform:GetWorldPosition()
    local cave = TheWorld:HasTag("cave")
    -- The native component normally polls about once a second. Refresh sooner
    -- on player crossings so that an acid tick cannot slip through on entry.
    local refresh = false
    for _, player in ipairs(AllPlayers) do
        if player:IsValid() and not player:IsInLimbo() and player:HasTag("inspectable") then
            local px, _, pz = player.Transform:GetWorldPosition()
            local inside = Inside(x, z, px, pz)
            if inside ~= (rain.targets[player] == true) then refresh = true end
            if inside and not cave then
                local temperature = player.components.temperature
                if temperature and temperature:GetCurrent() > temperature.overheattemp - 5 then
                    temperature:SetTemperature(temperature.overheattemp - 5)
                end
            end
        end
    end
    if refresh then
        rain.delay = 0
        rain:OnUpdate(0)
    end
    -- On the surface, raindome already blocks rain particles and the
    -- lunarhailbuildup component. Only caves need a debris query.
    if cave then Intercept(inst, x, z) end
end

local function StopProtection(inst)
    if inst._sky_task then
        inst._sky_task:Cancel()
        inst._sky_task = nil
    end
    inst:RemoveTag("shadecanopysmall")
    inst.components.raindome:Disable()
end

local function StartProtection(inst)
    local dome = inst.components.raindome
    -- Vanilla wildfires checks this tag using the same radius as the dome.
    if not TheWorld:HasTag("cave") then inst:AddTag("shadecanopysmall") end
    dome:Enable()
    dome.delay = 0
    dome:OnUpdate(0)
    Protect(inst)
    inst._sky_task = inst:DoPeriodicTask(SCAN_FRAMES * FRAMES, Protect)
end

-- A sphere has a circular silhouette at every camera heading. Draw only
-- small projected reflections along its upper edge, with no ground plane.
-- These are local children, never additional network entities.
local function Sheet(inst)
    local fx = CreateEntity()
    fx.entity:AddTransform()
    fx.entity:AddAnimState()
    fx:AddTag("FX")
    fx:AddTag("NOCLICK")
    fx.persists = false
    fx.entity:SetParent(inst.entity)
    fx.Transform:SetPosition(0, SPRING, 0)
    local a = fx.AnimState
    a:SetBank(BANK)
    a:SetBuild(BANK)
    a:SetOrientation(ANIM_ORIENTATION.BillBoard)
    a:SetLayer(LAYER_WORLD)
    a:SetSortOrder(1)
    a:SetLightOverride(1)
    local scale = RADIUS / 22
    a:SetScale(scale, scale)
    return fx
end

local function RemoveRim(inst)
    if inst._sky_rim then
        inst._sky_rim:Remove()
        inst._sky_rim = nil
    end
end

local function RemoveSheets(inst)
    inst._sky_cleanup = nil
    if inst._sky_sheet then
        inst._sky_sheet:Remove()
        inst._sky_sheet = nil
    end
    RemoveRim(inst)
end

-- A third, much smaller glint at the crown is present only in wet weather.
local function WeatherGlint(inst, kind)
    if not inst._sky_sheet or inst._sky_cleanup or inst._sky_fade then return end
    if kind == "rain" or kind == "lunarhail" or kind == "acidrain" then
        if not inst._sky_rim then
            inst._sky_rim = Sheet(inst)
            local a = inst._sky_rim.AnimState
            a:SetMultColour(.67, .95, 1, .19)
            a:PlayAnimation("rim", true)
        end
    else
        RemoveRim(inst)
    end
end

-- Keep the same mechanical position if power reverses mid-transition.
local function Transition(anim, on, opening, closing, loop)
    local count = on and DEPLOY or CLOSE
    local start = 0
    if anim:IsCurrentAnimation(on and closing or opening) then
        local time = anim:GetCurrentAnimationFrame() / (anim:GetCurrentAnimationNumFrames() - 1)
        start = math.floor(math.clamp(1 - time, 0, 1) * (count - 1) + .5)
    end
    anim:PlayAnimation(on and opening or closing)
    if start > 0 then anim:SetFrame(start) end
    if loop then anim:PushAnimation(loop, true) end
    return (count - start) * FRAMES
end

-- The opening pulse settles into a few faint reflections. There is no
-- colour update task while the canopy is at rest.
local function Dim(inst)
    inst._sky_fade_step = inst._sky_fade_step + 1
    inst._sky_sheet.AnimState:SetMultColour(.66, .96, 1, .56 - .033 * inst._sky_fade_step)
    if inst._sky_fade_step >= 10 then
        inst._sky_fade:Cancel()
        inst._sky_fade = nil
        WeatherGlint(inst, TheWorld.state.precipitation)
    end
end

local function Show(inst, on)
    if TheNet:IsDedicated() then return end
    if inst._sky_fade then
        inst._sky_fade:Cancel()
        inst._sky_fade = nil
    end
    if inst._sky_cleanup then
        inst._sky_cleanup:Cancel()
        inst._sky_cleanup = nil
    end
    if on then
        RemoveRim(inst)
        inst._sky_sheet = inst._sky_sheet or Sheet(inst)
        local a = inst._sky_sheet.AnimState
        local duration = Transition(a, true, "bloom", "fold", "canopy")
        a:SetMultColour(.66, .96, 1, .56)
        inst._sky_fade_step = 0
        inst._sky_fade = inst:DoPeriodicTask(2 * FRAMES, Dim, duration)
    elseif inst._sky_sheet then
        local duration = Transition(inst._sky_sheet.AnimState, false, "bloom", "fold")
        if inst._sky_rim then inst._sky_rim.AnimState:PlayAnimation("rim_fade") end
        inst._sky_cleanup = inst:DoTaskInTime(duration, RemoveSheets)
    end
end

local function SetVisual(inst, on)
    if TheWorld.ismastersim then
        local a = inst.AnimState
        if not POPULATING then
            Transition(a, on, "working_pre", "working_pst", on and "working_loop" or "off")
        else
            a:PlayAnimation(on and "working_loop" or "off", true)
        end
    end
    Show(inst, on)
end

local function FinishDeployment(inst)
    inst._sky_deploy = nil
    if inst._kei_powered:value() then
        SetVisual(inst, true)
    else
        inst.AnimState:PlayAnimation("off", true)
    end
end

local function Deploy(inst)
    inst.AnimState:PlayAnimation("deploy")
    inst._sky_deploy = inst:DoTaskInTime(DEPLOY * FRAMES, FinishDeployment)
end

function SKY.SetPowered(inst, on)
    if inst.kei_power_animation_powered == on then return end
    inst.kei_power_animation_powered = on
    if TheWorld.ismastersim then
        if on then StartProtection(inst) else StopProtection(inst) end
    end
    if not inst._sky_deploy then SetVisual(inst, on) end
end

function SKY.Attach(inst)
    inst.entity:AddMiniMapEntity()
    inst.MiniMapEntity:SetIcon(BANK .. ".tex")
    inst.AnimState:SetSymbolLightOverride("field_light", 1)
    inst.AnimState:SetSymbolMultColour("lab_glow", .74, .96, 1, 1)
    inst:AddComponent("raindome")
    if not TheNet:IsDedicated() then
        client_fields[inst] = true
        inst:WatchWorldState("precipitation", WeatherGlint)
        inst:ListenForEvent("onremove", function(field) client_fields[field] = nil end)
    end
    if TheWorld.ismastersim then
        inst.components.raindome:SetRadius(RADIUS)
        inst:ListenForEvent("onbuilt", Deploy)
        inst:ListenForEvent("onremove", StopProtection)
    end
end

function SKY.Describe(inst)
    local status = inst._kei_powered:value() and "屏障已展开" or "屏障已收起"
    local effect = TheWorld:HasTag("cave") and "阻挡酸雨和落石" or "阻挡雨水和月雹，防过热和夏季自燃"
    return status .. " · 半径 5.5 块地皮\n" .. effect
end

return SKY
