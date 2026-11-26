local Cores = {}
-- 编号用于同步放置预览，0 表示空槽。
local insertable = {
    redgem = 1, bluegem = 2, purplegem = 3, orangegem = 4, greengem = 5, yellowgem = 6,
    alterguardianhatshard = 7, lunar_seed = 8,
}
local names = {}
for name, id in pairs(insertable) do names[id] = name end

local permanent = { alterguardianhatshard = true, lunar_seed = true }

function Cores.IsInsertable(name)
    return insertable[name] ~= nil
end

function Cores.IsPermanent(name)
    return permanent[name] == true
end

function Cores.GetID(name)
    return insertable[name] or 0
end

function Cores.FromID(id)
    return names[id]
end

function Cores.GetName(inst)
    return names[inst._kei_core_id:value()]
end

return Cores
