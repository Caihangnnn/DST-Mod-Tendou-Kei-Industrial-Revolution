-- 无人机相关钩子统一入口。保持注册顺序便于定位。

local DRONE_HOOKS = {
    "builder",
    "inventory",
    "controller",
    "wheel",
    "target_lock",
    "survey_map",
    "containers",
    "itemtile",
    "network",
}

for _, name in ipairs(DRONE_HOOKS) do
    modimport("scripts/kei/drone/hooks/" .. name .. ".lua")
end
