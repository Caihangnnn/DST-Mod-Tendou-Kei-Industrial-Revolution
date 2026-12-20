local OutputSlot = require("kei/power/output_slot")
local Visual = require("kei/power/miner_visual")
local Miner = { POWER = 2000, NORMAL_SECONDS = 960, FAST_SECONDS = 720 }

local function Cycle(inst)
    return inst.kei_disk_calibrated and Miner.FAST_SECONDS or Miner.NORMAL_SECONDS
end

local function Remaining(inst)
    return (1 - inst.kei_disk_progress) * Cycle(inst)
end

local function Generate(inst, dt)
    local progress = inst.kei_disk_progress + dt / Cycle(inst)
    local disks = math.floor(progress + 1e-9)
    if disks > 0 and OutputSlot.Store(inst, "kei_data_disk", disks) then
        progress = math.max(0, progress - disks)
        Visual.Written(inst)
    end
    inst.kei_disk_progress = progress
    Visual.Progress(inst)
end

local function Calibrate(inst, data)
    local player = data and (data.builder or data.doer)
    local research = player and player.components.kei_research
    if research and research.completed.kei_research_data_decode then inst.kei_disk_calibrated = true end
end

function Miner.SetUp(inst)
    OutputSlot.SetUp(inst, "kei_data_miner")
    inst.kei_disk_progress = 0
    inst.kei_power_consumption = Miner.POWER
    inst.OnPowerTick = Generate
    inst:ListenForEvent("onbuilt", Calibrate)
    inst:ListenForEvent("onopen", Calibrate)
end

function Miner.Load(inst, data)
    -- The old machine banked a point for each four seconds already powered.
    local legacy_seconds = math.clamp(tonumber(data.research_data_stored) or 0, 0, 60) * 4
    inst.kei_disk_progress = math.clamp(tonumber(data.disk_progress) or legacy_seconds / Miner.NORMAL_SECONDS, 0, 1)
    inst.kei_disk_calibrated = data.disk_calibrated == true
    Visual.Progress(inst)
    Visual.Output(inst)
end

function Miner.Describe(inst)
    local disk = inst.components.container:GetItemInSlot(1)
    return string.format("待取磁盘 %d 张。%s写入 %d%%，还需通电 %d 秒。",
        disk and disk.components.stackable:StackSize() or 0, inst.kei_disk_calibrated and "高速" or "普通",
        math.floor(inst.kei_disk_progress * 100), math.ceil(Remaining(inst)))
end

return Miner
