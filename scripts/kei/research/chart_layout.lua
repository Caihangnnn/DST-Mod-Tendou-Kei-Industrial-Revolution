-- Top-left coordinates, in unscaled book units. The lab spine and the nodes
-- share this coordinate system so scrolling cannot separate a lab from its tap.
local Defs = require("kei/research/defs")

local function Leaves(entry)
    local count = 0
    for _, child in ipairs(entry.children) do count = count + Leaves(child) end
    return math.max(count, 1)
end

return function()
    local layout = { nodes = {}, edges = {}, taps = {}, top = 38, start = 34 }
    local x = layout.start
    for tier, level in ipairs(Defs.LEVELS) do
        local lab = { id = level.building, def = Defs.NODES[level.building], x = x, y = layout.top, lab = true }
        table.insert(layout.nodes, lab)
        local by_id, entries = {}, {}
        local function add(entry, family)
            entry.family, entry.children = family, {}
            by_id[entry.id] = entry
            table.insert(entries, entry)
        end
        for side, rows in ipairs({level.left_rows, level.right_rows}) do
            for _, row in ipairs(rows) do
                for _, def in ipairs(row) do
                    add({ id = def.id, def = def, requires = def.prerequisites }, side == 1 and "drone" or "facilities")
                end
            end
        end
        for _, def in ipairs(Defs.CHARACTER_STAGES[tier]) do
            add({ id = def.id, def = def, count = def.count, cap = def.cap,
                requires = def.prerequisites }, "character")
        end
        local roots = { drone = {}, character = {}, facilities = {} }
        for _, entry in ipairs(entries) do
            local parent
            for _, id in ipairs(entry.requires) do
                if by_id[id] then
                    parent = parent or by_id[id]
                    table.insert(layout.edges, { from = by_id[id], to = entry })
                end
            end
            table.insert(parent and parent.children or roots[entry.family], entry)
        end

        local far = lab.x
        local function place(entry, px, row)
            local count = Leaves(entry)
            entry.x, entry.y = px, 94 + (row + (count - 1) / 2) * 57
            table.insert(layout.nodes, entry)
            far = math.max(far, px + 23)
            for _, child in ipairs(entry.children) do row = row + place(child, px + 72, row) end
            return count
        end
        local function lanes(side)
            local total = 0
            for _, entry in ipairs(side) do total = total + Leaves(entry) end
            return total
        end
        local function branch(left, right)
            if #left + #right == 0 then return end
            local tap = math.max(lab.x + 38, x + (#left > 0 and 62 or 3))
            local rows = math.max(lanes(left), lanes(right))
            table.insert(layout.taps, tap)
            for index, side in ipairs({left, right}) do
                local direction = index == 1 and -1 or 1
                local row = (rows - lanes(side)) / 2
                for _, entry in ipairs(side) do
                    row = row + place(entry, tap + direction * 39, row)
                    table.insert(layout.edges, { from = lab, to = entry, tap = tap, direction = direction })
                end
            end
            x = far + 24
        end

        x = lab.x + 12
        local beams, upgrades = {}, {}
        for _, entry in ipairs(roots.drone) do
            table.insert(entry.id:find("^kei_rotor_skill_") and #entry.children == 0 and beams or upgrades, entry)
        end
        branch(beams, upgrades)
        branch({}, roots.character)
        -- The book scrolls horizontally. Five 46px nodes fit down each
        -- side of a tap (centres at 94..322 inside the 348px viewport).
        local facilities = roots.facilities
        for first = 1, #facilities, 10 do
            local count = math.min(10, #facilities - first + 1)
            local left, right = {}, {}
            local limit = count > 3 and math.ceil(count / 2) or 0
            for i = first, first + count - 1 do
                local entry = facilities[i]
                table.insert(#entry.children == 0 and #left < limit and left or right, entry)
            end
            branch(left, right)
        end
        x = far + 36
    end
    layout.width = x - 14
    return layout
end
