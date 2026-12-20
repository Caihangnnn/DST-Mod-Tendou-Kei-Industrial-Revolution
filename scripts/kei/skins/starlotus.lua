-- The ring and the three flower cups are part of one 30 fps bank. Skin
-- changes must not restart a charge, detach a player or consume another gem.
local Lotus = {}
local TRANSITIONS = { "deploy", "core_rise", "collapse" }

function Lotus.Switch(anim, bank, idle)
    local clip = idle
    for _, name in ipairs(TRANSITIONS) do
        if anim:IsCurrentAnimation(name) then
            clip = name
            break
        end
    end
    local time = anim:GetCurrentAnimationTime()
    anim:SetBankAndPlayAnimation(bank, clip, clip == idle)
    anim:SetBuild(bank)
    if time and time > 0 then anim:SetTime(time) end
    if clip ~= idle then anim:PushAnimation(idle, true) end
end

function Lotus.SetAppearance(anim, enabled)
    local r, g = enabled and .68 or 1, enabled and .83 or 1
    anim:SetSymbolMultColour("chassis_back", r, g, 1, 1)
    anim:SetSymbolMultColour("chassis_front", r, g, 1, 1)
    anim:SetSymbolLightOverride("lunar_seed_core", enabled and .78 or .5)
    if enabled then
        anim:SetSymbolMultColour("sepals", r, g, 1, 1)
        anim:SetSymbolLightOverride("bloom_east", 1)
        anim:SetSymbolLightOverride("crystal_sheen", 1)
        anim:SetSymbolLightOverride("folded", .28)
    else
        anim:SetSymbolLightOverride("folded", 0)
        anim:SetSymbolLightOverride("shard", 0)
        anim:SetSymbolMultColour("shard", 1, 1, 1, 1)
    end
end

-- The pale prism is shaded by the inserted item. A separate highlight stays
-- white even with a red gem. The two permanent cores have distinct facets.
function Lotus.Tint(anim, name, rgb, level)
    if name ~= "lunar_seed" then
        local symbol = name == "alterguardianhatshard" and "shard" or "gem3"
        local brightness = .46 + .54 * level
        anim:SetSymbolMultColour(symbol, brightness * rgb[1]^1.37, brightness * rgb[2]^1.37,
            brightness * rgb[3]^1.37, 1)
        anim:SetSymbolLightOverride(symbol, .14 + .68 * level)
    end
    anim:SetSymbolMultColour("core_halo", rgb[1], rgb[2], rgb[3], .66 * level)
end

function Lotus.SetFieldLight(anim, power, touch)
    anim:SetSymbolMultColour("bloom_east", .87, .98, 1, power * (.79 + .21 * touch))
    anim:SetSymbolMultColour("crystal_sheen", 1, 1, 1, power * (.8 + .2 * touch))
end

return Lotus
