local trades = {
    { level = 6, recipe = "kei_life_cd_durability_restore" },
    { level = 10, recipe = "kei_life_cd_map_teleport" },
}

-- Like Pearl's late friendship rewards, these belong to her station.
local function SyncTrades(inst)
    local station = inst.components.craftingstation
    local friendship = inst.components.friendlevels
    if not station or not friendship then return end

    local level = friendship:GetLevel()
    for _, trade in ipairs(trades) do
        if level >= trade.level then
            station:LearnItem(trade.recipe, trade.recipe)
        elseif station:KnowsRecipe(trade.recipe) then
            station:ForgetRecipe(trade.recipe)
        end
    end
end

AddPrefabPostInit("hermitcrab", function(inst)
    if not TheWorld.ismastersim then return end
    inst:ListenForEvent("friend_level_changed", SyncTrades)
    -- Reconcile saved station recipes after both components have loaded.
    inst:DoTaskInTime(0, SyncTrades)
end)

-- Older saves granted both CDs as permanent player recipes.
AddPlayerPostInit(function(player)
    if not TheWorld.ismastersim then return end
    player:DoTaskInTime(0, function(inst)
        local builder = inst.components.builder
        local slots = inst.components.kei_protocolslots
        for _, trade in ipairs(trades) do
            local id = trade.recipe
            if slots and slots.permanent_life_recipes then
                slots.permanent_life_recipes[id] = nil
            end
            if builder and table.contains(builder.recipes, id) then
                builder:RemoveRecipe(id)
                if builder.station_recipes[id] then
                    inst.replica.builder:AddRecipe(id)
                end
            end
        end
    end)
end)
