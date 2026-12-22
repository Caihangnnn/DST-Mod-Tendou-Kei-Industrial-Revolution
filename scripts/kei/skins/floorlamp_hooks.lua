local Skin = require("kei/skins/floorlamp")

-- Register the kit and building for each design before Prefab() builds
-- dependencies, and keep the bidirectional recipe RPC indexes in sync.
local function Register(base, id, style)
    local list = PREFAB_SKINS[base] or {}
    local ids = PREFAB_SKINS_IDS[base] or {}
    PREFAB_SKINS[base], PREFAB_SKINS_IDS[base] = list, ids
    if not table.contains(list, id) then table.insert(list, id) end
    for i, name in ipairs(list) do ids[name] = i end
    STRINGS.SKIN_NAMES[id] = style.NAME
    STRINGS.SKIN_DESCRIPTIONS[id] = style.DESCRIPTION
end
for _, style in ipairs(Skin.ALL) do
    if style.KIT then Register(style.KIT, style.ICON, style) end
    Register(style.DEVICE, style.BUILD, style)
    -- Direct-deploy recipes select style.ICON in the menu while PREFAB_SKINS_IDS
    -- keys RPC skin indices by recipe.product (style.DEVICE).
    if style.ICON ~= style.BUILD then Register(style.DEVICE, style.ICON, style) end
end

-- Point placement sends the building itself. Kit recipes still use
-- their item product, even when named after the deployed building.
local function RecipeStyle(name)
    local recipe = AllRecipes[name]
    local product = recipe and recipe.product or name
    local style = Skin.KITS[product] or Skin.DEVICES[product]
    if style and (style.DEVICE == product or style.KIT == product) then return style end
end

-- A free mod cosmetic is available offline too. Do not change TheInventory
-- or the game's validation of account items.
local function AddOption(widget, options)
    local recipe = widget.recipe
    local style = recipe and RecipeStyle(recipe.name)
    if not style or recipe.chooseskin ~= nil then return end
    for i, entry in ipairs(widget.skins_list) do
        if entry.item == style.ICON and options[i + 1] then return end
    end
    -- The base UI can suppress account options in offline mode.
    if #options == 1 then widget.skins_list = {} end
    if options[1] and recipe.image then
        options[1].image = { recipe:GetAtlas(), recipe.image, "default.tex" }
    end
    table.insert(widget.skins_list, { item = style.ICON, timestamp = 0 })
    table.insert(options, {
        text = style.NAME, colour = SKIN_RARITY_COLORS[style.RARITY], new_indicator = false,
        image = { style.ATLAS, style.ICON .. ".tex", "default.tex" },
    })
    widget.spinner_has_named_skins = true
    widget.spinner_empty = false
    return true
end

if not TheNet:IsDedicated() then
    AddClassPostConstruct("widgets/redux/craftingmenu_skinselector", function(self, recipe, owner, selected)
        if not AddOption(self, self.skins_options) then return end
        local spinner = self.spinner
        spinner.fgimage:SetPosition(0, 15)
        spinner.fgimage:SetScale(1)
        spinner.text:Show()
        spinner:SetWrapEnabled(true)
        spinner:SetOptions(self.skins_options)
        self:SelectSkin(selected)
    end)

    AddClassPostConstruct("widgets/recipepopup", function(self)
        local getoptions = self.GetSkinOptions
        function self:GetSkinOptions()
            local options = getoptions(self)
            AddOption(self, options)
            return options
        end
    end)

    AddClassPostConstruct("widgets/redux/craftingmenu_pinslot", function(self)
        local function Cycle(previous)
            return function(slot, current)
                local style = RecipeStyle(slot.recipe_name)
                if style then
                    if current == nil then return style.ICON end
                    if current == style.ICON then return nil end
                end
                return previous(slot, current)
            end
        end
        self.GetNextSkin = Cycle(self.GetNextSkin)
        self.GetPrevSkin = Cycle(self.GetPrevSkin)
    end)

    -- Show the selected mod skin directly on the build placement ghost while
    -- keeping the original placer instance (and third-party grid hooks) intact.
    AddComponentPostInit("playercontroller", function(pc)
        local old_start = pc.StartBuildPlacementMode
        function pc:StartBuildPlacementMode(recipe, skin, ...)
            local ret = old_start(self, recipe, skin, ...)
            local style = recipe and RecipeStyle(recipe.name)
            if style and skin == style.ICON and self.placer ~= nil and self.placer.AnimState ~= nil then
                local anim = self.placer.AnimState
                anim:SetBank(style.BUILD)
                anim:SetBuild(style.BUILD)
                if style == Skin.SOLAR then
                    require("kei/power/solar_visual").ApplyFlowerPose(self.placer)
                elseif style == Skin.TIDE then
                    require("kei/power/tidal").AttachLotusPlacer(self.placer)
                end
            end
            return ret
        end
    end)
end

-- Use the standard crafting RPC, ingredient checks and queued BUILD action.
-- Kit selections travel through the menu. Placed structures already have
-- their skin on the BUILD action. Both consume the choice inside DoBuild.
AddComponentPostInit("builder", function(builder)
    local menu, make, build = builder.MakeRecipeFromMenu, builder.MakeRecipe, builder.DoBuild
    local selected
    function builder:MakeRecipeFromMenu(recipe, skin, ...)
        local style = recipe and (Skin.KITS[recipe.product] or Skin.DEVICES[recipe.product])
        if not style or skin ~= style.ICON then
            return menu(self, recipe, skin, ...)
        end
        local previous = selected
        selected = style
        local success, ok, reason = pcall(menu, self, recipe, nil, ...)
        selected = previous
        if not success then error(ok, 0) end
        return ok, reason
    end
    function builder:MakeRecipe(recipe, pt, rot, skin, ...)
        if selected and recipe and (recipe.product == selected.KIT or recipe.product == selected.DEVICE) then skin = selected.ICON end
        return make(self, recipe, pt, rot, skin, ...)
    end
    function builder:DoBuild(name, pt, rot, skin, ...)
        local style = RecipeStyle(name)
        if not style or skin ~= style.ICON then return build(self, name, pt, rot, skin, ...) end
        local previous = self._kei_device_build
        self._kei_device_build = style
        -- Vanilla builder only calls prod:onPreBuilt for inventory items, so
        -- direct-deploy structures receive their skin via buildstructure.
        local function ApplyBuiltSkin(_, data)
            local prod = data and data.item
            if prod ~= nil and prod._kei_device_style == style then
                Skin.Set(prod, true)
            end
        end
        self.inst:ListenForEvent("buildstructure", ApplyBuiltSkin)
        local success, ok, reason = pcall(build, self, name, pt, rot, nil, ...)
        self.inst:RemoveEventCallback("buildstructure", ApplyBuiltSkin)
        self._kei_device_build = previous
        if not success then error(ok, 0) end
        return ok, reason
    end
end)

-- Clean Sweeper retains the ordinary spellcaster range and target checks.
AddPrefabPostInit("reskin_tool", function(inst)
    if not TheWorld.ismastersim then return end
    local caster = inst.components.spellcaster
    if not caster then return end
    local cancast, spell = caster.can_cast_fn, caster.spell
    local function Allowed(doer, target)
        return not target.reskin_tool_cannot_target_this
            and (target._playerlink == nil or target._playerlink == doer)
    end
    caster:SetCanCastFn(function(doer, target, pos, tool)
        if target and target._kei_device_style then return Allowed(doer, target) end
        return cancast(doer, target, pos, tool)
    end)
    caster:SetSpellFn(function(tool, target, pos, doer)
        if not (target and target._kei_device_style) then return spell(tool, target, pos, doer) end
        if not Allowed(doer, target) then return end
        Skin.Set(target, not Skin.IsEnabled(target))
        local fx = SpawnPrefab("explode_reskin")
        if fx then fx.Transform:SetPosition(target.Transform:GetWorldPosition()) end
    end)
end)
