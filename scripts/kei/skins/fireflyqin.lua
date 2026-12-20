-- This bank uses Honeyhorn's flight timing and route names exactly.
-- Both have a 56-frame loop, 4-frame entry windows and 16-frame take-offs.
-- The route controller retains the current placement frame for either bank.
local Flight = require("kei/skins/honeyhorn")
local Qin = { SetWorking = Flight.SetWorking, Swap = Flight.Swap }

-- Only the three fireflies and the plucked sections of silk glow. Leave the
-- soundboard, flowers, foliage and resting strings in the local ambient light.
function Qin.UpdateLighting(inst, ambient, warmth)
    local a = inst.AnimState
    local warm = math.min(.41, warmth)
    a:SetSymbolLightOverride("lab", ambient)
    a:SetSymbolMultColour("lab", 1 - 2.21 * warm, 1 - .69 * warm, 1, 1)
    a:SetSymbolLightOverride("oldwood", ambient)
    a:SetSymbolMultColour("oldwood", 1 - 1.20 * warm, 1 - .87 * warm, 1 - .08 * warm, 1)
    a:SetSymbolLightOverride("camellia", ambient)
    a:SetSymbolMultColour("camellia", 1 - .89 * warm, 1 - 1.70 * warm, 1 - .78 * warm, 1)
    a:SetSymbolLightOverride("pollen", ambient)
    a:SetSymbolMultColour("pollen", 1 - .48 * warm, 1 - .52 * warm, 1 - .64 * warm, 1)
    a:SetSymbolLightOverride("silk", ambient)
    a:SetSymbolMultColour("silk", 1 - 1.20 * warm, 1 - 1.03 * warm, 1 - .56 * warm, 1)
    a:SetSymbolLightOverride("lab_glow", math.max(.7, ambient))
end

return Qin
