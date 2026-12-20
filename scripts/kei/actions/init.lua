-- Kei 动作与状态机统一入口。
local ACTION_MODULES = {
    "misc_and_power",
    "dormant_and_teleport",
    "combat",
    "analysis_and_recorder",
    "ore",
    "component_actions",
}

for _, name in ipairs(ACTION_MODULES) do
    modimport("scripts/kei/actions/" .. name .. ".lua")
end
