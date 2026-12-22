local ATLAS = "images/hud/kei_machine_containers.xml"
local PORT = { atlas = ATLAS, image = "port.tex" }

-- Coordinates are in container-widget units, measured from the centre of each plate.
local function Faceplate(image, width, height, port_x, top, bottom, label_x, input, output)
    return {
        bgatlas = ATLAS,
        bgimage = image .. ".tex",
        slotpos = { Vector3(port_x, top, 0), Vector3(port_x, bottom, 0) },
        slotbg = { PORT, PORT },
        slotscale = 1,
        slothighlightscale = 1.10,
        pos = Vector3(0, 112, 0),
        side_align_tip = width / 2 + 8,
        plate_width = width,
        plate_height = height,
        label_x = label_x,
        labels = { input, output },
    }
end

-- A common geometry keeps the two battery trays aligned. The offsets are the
-- top centres of the stationary building frames in animation coordinates.
local function BatteryTray(image, roof_x, roof_y)
    local slot = { atlas = ATLAS, image = "power_slot.tex" }
    return {
        bgatlas = ATLAS,
        bgimage = image .. ".tex",
        slotpos = { Vector3(-43, 50, 0), Vector3(-43, -43, 0) },
        slotbg = { slot, slot },
        slotscale = 1.25,
        slothighlightscale = 1.33,
        pos = Vector3(0, 200, 0),
        side_align_tip = 108,
        plate_width = 200,
        plate_height = 216,
        label_x = 46,
        labels = { "存入", "取出" },
        roof = Vector3(roof_x, roof_y, 0),
    }
end

local function InputTray(image, roof, silhouettes)
    local atlas = "images/hud/kei_wheel_fan_slots.xml"
    local slot = { atlas = atlas, image = image .. "_slot.tex" }
    local positions, backgrounds = {}, {}
    local spacing = 88
    for i = 1, #silhouettes do
        positions[i] = Vector3(0, ((#silhouettes + 1) / 2 - i) * spacing, 0)
        backgrounds[i] = slot
    end
    return {
        bgatlas = atlas,
        bgimage = image .. ".tex",
        slotpos = positions,
        slotbg = backgrounds,
        slotscale = 1.15,
        slothighlightscale = 1.24,
        pos = Vector3(0, 200, 0),
        side_align_tip = 64,
        plate_width = 112,
        plate_height = 112 + (#silhouettes - 1) * spacing,
        roof = roof,
        silhouettes = silhouettes,
    }
end

local function DiscPressTray()
    local atlas = "images/hud/kei_disc_press_slots.xml"
    local backgrounds, icons = {}, {}
    for i, item in ipairs(require("kei/power/disc_press").ITEMS) do
        backgrounds[i] = {
            atlas = atlas, image = "slot_" .. i .. ".tex",
            icon_atlas = i == 1 and "images/inventoryimages/kei_items_ir.xml" or "images/inventoryimages/kei_items.xml",
        }
        icons[i] = item .. ".tex"
    end
    return {
        bgatlas = atlas, bgimage = "press.tex",
        slotpos = {
            Vector3(-104, 0, 0),
            Vector3(24, 41, 0), Vector3(106, 41, 0),
            Vector3(24, -41, 0), Vector3(106, -41, 0),
        },
        slotbg = backgrounds, silhouettes = icons,
        slotscale = 1.1, slothighlightscale = 1.19,
        pos = Vector3(0, 200, 0), side_align_tip = 168,
        plate_width = 320, plate_height = 192, roof = Vector3(0, -377, 0),
    }
end

local function AnalyzerTray()
    local atlas = "images/hud/kei_battery_tray.xml"
    local input = { atlas = atlas, image = "input.tex" }
    local output = { atlas = atlas, image = "output.tex" }
    return {
        bgatlas = "images/hud/kei_analyzer_tray.xml", bgimage = "tray.tex",
        slotpos = {
            Vector3(-148, 41, 0), Vector3(-66, 41, 0),
            Vector3(-148, -41, 0), Vector3(-66, -41, 0),
            Vector3(66, 41, 0), Vector3(148, 41, 0),
            Vector3(66, -41, 0), Vector3(148, -41, 0),
        },
        slotbg = { input, input, input, input, output, output, output, output },
        slotscale = 1.1, slothighlightscale = 1.19,
        pos = Vector3(0, 200, 0), side_align_tip = 212,
        plate_width = 408, plate_height = 192, roof = Vector3(0, -220, 0),
    }
end

return {
    kei_battery_synth = {
        bgatlas = "images/hud/kei_battery_tray.xml", bgimage = "tray.tex",
        slotpos = { Vector3(-112, 0, 0), Vector3(-26, 0, 0), Vector3(112, 0, 0) },
        slotbg = {
            { atlas = "images/hud/kei_battery_tray.xml", image = "input.tex" },
            { atlas = "images/hud/kei_battery_tray.xml", image = "input.tex" },
            { atlas = "images/hud/kei_battery_tray.xml", image = "output.tex",
              icon_atlas = "images/inventoryimages/kei_items_ir.xml" },
        },
        silhouettes = { "nitre.tex", "goldnugget.tex", "kei_battery.tex" },
        slotscale = 1.1, slothighlightscale = 1.19,
        pos = Vector3(0, 200, 0), side_align_tip = 176,
        plate_width = 336, plate_height = 112, roof = Vector3(0, -390, 0),
    },
    kei_disc_press = DiscPressTray(),
    kei_rabbit_wheel = InputTray("wheel", Vector3(0, -503, 0), { "rabbit.tex" }),
    kei_fanice = InputTray("fan", Vector3(12, -200, 0), { "ice.tex", "oceanfish_medium_8_inv.tex" }),
    kei_electrobank_charger_small = BatteryTray("charger", -9.5, -233.75),
    kei_electrobank_discharger_large = BatteryTray("discharger", 5.75, -227.75),
    kei_genetic_analysis_station = AnalyzerTray(),
}
