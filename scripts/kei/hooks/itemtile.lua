if not TheNet:IsDedicated() then
    local Image = require("widgets/image")
    local KeiProtocolBackground = require("widgets/kei_protocol_background")
    local CombatProtocolDefs = require("kei/protocols/combat")

    local ANALYSIS_BACKGROUND_ATLAS = "images/inventoryimages/analysis_cd_slot.xml"
    local ANALYSIS_BACKGROUND_IMAGE = "analysis_cd_slot.tex"
    local PROTOCOL_BACKGROUND_SIZE = 64

    local function GetProtocolBackgroundTier(item)
        if item:HasTag("kei_life_protocol") then
            return "life"
        end
        if item:HasTag("kei_basic_attribute_protocol") then
            return "white"
        end
        if item:HasTag("kei_combat_protocol") then
            local protocol = CombatProtocolDefs.COMBAT_PROTOCOL_PREFABS[item.prefab]
            local def = protocol ~= nil and CombatProtocolDefs.COMBAT_PROTOCOLS[protocol] or nil
            if def ~= nil then
                if def.category == "biome" then
                    return "blue"
                elseif def.category == "beast" and def.tier == "basic" then
                    return "gold"
                end
            end
            return "purple"
        end
        return nil
    end

    AddClassPostConstruct("widgets/itemtile", function(self)
        if self.item == nil then
            return
        end

        if TUNING.KEI_ANALYSIS_USE_EQUIPMENT_VISUAL == true
            and self.item:HasTag("kei_analysis_protocol")
        then
            self.kei_analysis_background = self:AddChild(Image(
                ANALYSIS_BACKGROUND_ATLAS,
                ANALYSIS_BACKGROUND_IMAGE
            ))
            self.kei_analysis_background:SetClickable(false)
            self.kei_analysis_background:MoveToBack()
            return
        end

        local bg_tier = GetProtocolBackgroundTier(self.item)
        if bg_tier ~= nil then
            self.kei_protocol_background = self:AddChild(KeiProtocolBackground(
                bg_tier,
                PROTOCOL_BACKGROUND_SIZE
            ))
            self.kei_protocol_background:MoveToBack()

            local old_start_drag = self.StartDrag
            self.StartDrag = function(tile, ...)
                local result = old_start_drag(tile, ...)
                if tile.kei_protocol_background ~= nil then
                    tile.kei_protocol_background:Hide()
                end
                return result
            end
        end
    end)
end
