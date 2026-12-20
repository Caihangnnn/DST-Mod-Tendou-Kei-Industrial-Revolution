-- Read the real write cycle and the real output slot. No separate save or timer for progress.
local Visual = {}
local BUILD, START, STOP, MARKS = 50, 44, 34, 40
local function Lightcore(inst)
    local style = inst._kei_device_style
    return style and inst[style.FLAG]:value()
end

function Visual.Progress(inst)
    local step = math.clamp(math.floor(inst.kei_disk_progress * MARKS + .5), 0, MARKS)
    if inst._kei_miner_level == step then return end
    inst._kei_miner_level = step
    if step == 0 then
        inst.AnimState:ClearOverrideSymbol("write_level")
    else
        inst.AnimState:OverrideSymbol("write_level", inst.AnimState:GetBuild(), string.format("write_step_%02d", step))
    end
end

-- The five lip positions reuse a clipped region of one disk sprite.
local function FinishSlide(inst)
    if inst._kei_disk_slide then
        inst._kei_disk_slide:Cancel()
        inst._kei_disk_slide = nil
    end
    inst.AnimState:ClearOverrideSymbol("output_disk")
end

local function Slide(inst)
    local i = inst._kei_disk_step + 1
    inst._kei_disk_step = i
    if i > 5 then
        FinishSlide(inst)
    else
        inst.AnimState:OverrideSymbol("output_disk", inst.AnimState:GetBuild(), "disk_slide_" .. i)
    end
end

function Visual.Output(inst)
    local ready = inst.components.container:GetItemInSlot(1) ~= nil
    if inst._kei_miner_ready == ready then return end
    inst._kei_miner_ready = ready
    if ready then
        if not POPULATING and not inst:IsAsleep() then
            inst._kei_disk_step = 0
            Slide(inst)
            inst._kei_disk_slide = inst:DoPeriodicTask(2 * FRAMES, Slide)
        end
        inst.AnimState:Show("output_disk")
    else
        FinishSlide(inst)
        inst.AnimState:Hide("output_disk")
    end
end

-- A real deposit, including additions to a stack, ends the current light cycle.
-- This is cosmetic only. Sleep, load and deployment do not replay old completions.
function Visual.Written(inst)
    if Lightcore(inst) and not POPULATING and not inst:IsAsleep()
        and inst.AnimState:IsCurrentAnimation("working_loop") then
        inst.AnimState:PlayAnimation("write_done")
        inst.AnimState:PushAnimation("working_loop", true)
    end
end

-- Preserve the transition playhead and destination. FinishAssembly still owns deploy.
-- Overrides belong to the active build, even if neither the meter nor the slot changed.
function Visual.Swap(inst, bank)
    local anim = inst.AnimState
    local time = anim:GetCurrentAnimationTime()
    local clip, nextclip = "off", nil
    if anim:IsCurrentAnimation("deploy") then
        clip = "deploy"
    elseif anim:IsCurrentAnimation("working_pre") then
        clip, nextclip = "working_pre", "working_loop"
    elseif anim:IsCurrentAnimation("working_pst") then
        clip, nextclip = "working_pst", "off"
    elseif anim:IsCurrentAnimation("working_loop") or anim:IsCurrentAnimation("write_done") then
        clip = "working_loop"
    end
    anim:SetBankAndPlayAnimation(bank, clip, clip == "off" or clip == "working_loop")
    anim:SetBuild(bank)
    if time and time > 0 then anim:SetTime(time) end
    if nextclip then anim:PushAnimation(nextclip, true) end
    inst._kei_miner_level = nil
    Visual.Progress(inst)
    if inst._kei_miner_ready then
        if inst._kei_disk_slide then
            anim:OverrideSymbol("output_disk", bank, "disk_slide_" .. inst._kei_disk_step)
        end
        anim:Show("output_disk")
    else
        anim:Hide("output_disk")
    end
end

local function Run(inst, powered)
    local anim = inst.AnimState
    local steady = powered and "working_loop" or "off"
    if POPULATING then
        anim:PlayAnimation(steady, true)
        return
    end
    -- Reverse an in-flight start or stop without replaying the entire transition.
    local frame
    if powered and anim:IsCurrentAnimation("working_pst") then
        frame = (START - 1) * (1 - anim:GetCurrentAnimationFrame() / (STOP - 1))
    elseif not powered and anim:IsCurrentAnimation("working_pre") then
        frame = (STOP - 1) * (1 - anim:GetCurrentAnimationFrame() / (START - 1))
    end
    if frame and frame >= (powered and START or STOP) - 1.5 then
        anim:PlayAnimation(steady, true)
        return
    end
    anim:PlayAnimation(powered and "working_pre" or "working_pst")
    if frame then anim:SetFrame(math.floor(frame + .5)) end
    anim:PushAnimation(steady, true)
end

function Visual.SetPowered(inst, powered)
    if inst.kei_power_animation_powered == powered then return end
    inst.kei_power_animation_powered = powered
    if TheWorld.ismastersim and not inst._kei_miner_assembling then
        Run(inst, powered)
    end
end

local function FinishAssembly(inst)
    inst._kei_miner_assembling = nil
    if inst._kei_powered:value() then
        Run(inst, true)
    else
        inst.AnimState:PlayAnimation("off", true)
    end
end

local function OnBuilt(inst)
    inst.AnimState:PlayAnimation("deploy")
    inst._kei_miner_assembling = inst:DoTaskInTime(BUILD * FRAMES, FinishAssembly)
end

local LIGHT_SYMBOLS = { "coolant", "flow", "light_dust", "write_level", "chip_status" }

-- Sample the same light as the laboratory buildings. The warm daylight colour
-- cube particularly affects the water, so neutralize it more than the metal.
function Visual.UpdateLighting(inst, ambient, warmth)
    local a = inst.AnimState
    local sun = math.min(1, warmth * 2.5)
    a:SetSymbolLightOverride("symbol0", ambient)
    if Lightcore(inst) then
        -- Keep the plant grounded in ambient light. Only sap, core and the ready mark glow.
        a:SetSymbolMultColour("symbol0", 1 - .46 * sun, 1 - .22 * sun, 1, 1)
        for _, symbol in ipairs(LIGHT_SYMBOLS) do
            a:SetSymbolLightOverride(symbol, math.max(.92, ambient))
            a:SetSymbolMultColour(symbol, 1 - .45 * sun, 1 - .16 * sun, 1, 1)
        end
        a:SetSymbolLightOverride("output_disk", math.max(.85, ambient))
        return
    end
    a:SetSymbolLightOverride("output_disk", 0)
    a:SetSymbolMultColour("symbol0", 1 - .30 * sun, 1 - .19 * sun, 1, 1)
    a:SetSymbolLightOverride("coolant", ambient)
    a:SetSymbolMultColour("coolant", 1 - .79 * sun, 1 - .48 * sun, 1, 1)
    a:SetSymbolLightOverride("chip_status", math.max(ambient, .92))
    a:SetSymbolMultColour("chip_status", 1 - .68 * sun, 1 - .24 * sun, 1, 1)
    a:SetSymbolLightOverride("flow", math.max(ambient, .64))
    a:SetSymbolMultColour("flow", 1 - .45 * sun, 1 - .16 * sun, 1, 1)
    a:SetSymbolLightOverride("write_level", math.max(ambient, .66))
    a:SetSymbolMultColour("write_level", 1 - .53 * sun, 1 - .18 * sun, 1, 1)
end
function Visual.SetUp(inst)
    -- Initial lighting can run inside the prefab constructor, before inst.prefab exists.
    inst._kei_miner_visual = true
    if TheWorld.ismastersim then
        inst:ListenForEvent("onbuilt", OnBuilt)
        inst:ListenForEvent("itemget", Visual.Output)
        inst:ListenForEvent("itemlose", Visual.Output)
        inst.AnimState:Hide("output_disk")
        inst._kei_miner_ready = false
    end
end

return Visual
