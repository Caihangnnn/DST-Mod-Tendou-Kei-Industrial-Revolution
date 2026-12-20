local Appearance = {}

-- 隐藏帽子时恢复头发和面部，不改变手持物或持握动作。
local BASE_LAYERS = {
    HAT = false, HAIR_HAT = false, HAIR_NOHAT = true, HAIR = true,
    HEAD = true, HEAD_HAT = false, HEAD_HAT_NOHELM = false, HEAD_HAT_HELM = false,
}
local BASE_SYMBOLS = {
    face = true, swap_face = true, beard = true, cheeks = true,
    swap_hat = false, swap_body = false, swap_body_tall = false, backpack = false,
}

local tracked = setmetatable({}, { __mode = "k" })
local original = {}

-- AnimState 没有读取图层可见性的接口。仅为服务端的凯伊记录装备请求的状态，
-- 隐藏期间仍接受换装，恢复时无需重放装备回调或重建皮肤覆盖。
local function TrackVisibility(methods, method, field, mask, visible)
    local apply = methods[method]
    original[method] = apply
    methods[method] = function(anim, name, ...)
        local state = tracked[anim]
        if state and mask[name] ~= nil then
            state[field][name] = visible
            if state.hidden then return end
        end
        return apply(anim, name, ...)
    end
end

function Appearance.Track(player)
    local anim = player.AnimState
    if not original.Show then
        local methods = getmetatable(anim).__index
        TrackVisibility(methods, "Show", "layers", BASE_LAYERS, true)
        TrackVisibility(methods, "Hide", "layers", BASE_LAYERS, false)
        TrackVisibility(methods, "ShowSymbol", "symbols", BASE_SYMBOLS, true)
        TrackVisibility(methods, "HideSymbol", "symbols", BASE_SYMBOLS, false)
        original.UseHeadHatExchange = methods.UseHeadHatExchange
        methods.UseHeadHatExchange = function(target, enabled)
            local state = tracked[target]
            if state then
                state.exchange = enabled
                if state.hidden then return end
            end
            return original.UseHeadHatExchange(target, enabled)
        end
    end
    tracked[anim] = { layers = {}, symbols = {}, hidden = false, exchange = false }
end

function Appearance.SetHidden(player, hidden)
    local anim = player.AnimState
    local state = tracked[anim]
    if not state or state.hidden == hidden then return end
    state.hidden = hidden
    for name, visible in pairs(state.layers) do
        if hidden then visible = BASE_LAYERS[name] end
        local apply = visible and original.Show or original.Hide
        apply(anim, name)
    end
    for name, visible in pairs(BASE_SYMBOLS) do
        if not hidden then visible = state.symbols[name] ~= false end
        local apply = visible and original.ShowSymbol or original.HideSymbol
        apply(anim, name)
    end
    original.UseHeadHatExchange(anim, not hidden and state.exchange)
end

return Appearance
