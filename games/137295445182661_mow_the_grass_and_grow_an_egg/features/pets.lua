--!strict

local Pets = { Name = "Pets & Index" }

function Pets.Init(context: any): () -> ()
    local tab = context.Window:AddTab({ Title = "Pets & Index" })
    local index = tab:AddSection("Index")
    local companions = tab:AddSection("Pets")
    local values = { "Auto" }
    for _, egg in context.Config.Eggs do
        if not egg.hidden then table.insert(values, egg.id) end
    end
    index:AddDropdown("MowEggIndexEgg", { Title = "Index Egg", Values = values, Default = "Meadow", Flag = "MowEggIndexEgg" })
    index:AddToggle("MowEggIndexFarm", { Title = "Farm Missing Index", Default = false, Flag = "MowEggIndexFarm" })
    index:AddToggle("MowEggAutoClaimIndex", { Title = "Auto Claim Index", Default = false, Flag = "MowEggAutoClaimIndex" })
    companions:AddToggle("MowEggAutoEquipBest", { Title = "Auto Equip Best", Default = true, Flag = "MowEggAutoEquipBest" })
    companions:AddToggle("MowEggAutoBuddyOptimizer", { Title = "Optimize Buddies for Goal", Default = true, Flag = "MowEggAutoBuddyOptimizer" })
    companions:AddToggle("MowEggAutoMerge", { Title = "Auto Merge", Default = false, Flag = "MowEggAutoMerge" })
    companions:AddToggle("MowEggSkipMergeAnimation", { Title = "Skip Merge Animation", Default = true, Flag = "MowEggSkipMergeAnimation" })
    companions:AddToggle("MowEggSkipBuddyBoxAnimation", { Title = "Skip Buddy Box Animation", Default = true, Flag = "MowEggSkipBuddyBoxAnimation" })
    companions:AddToggle("MowEggAutoBuddyBest", { Title = "Auto Equip Best Buddy", Default = false, Flag = "MowEggAutoBuddyBest" })
    companions:AddButton({ Title = "Equip Best Now", Callback = function()
        local result = context.Remotes:FireAction("EquipBest")
        if not result.Success then context.Notify("Pets", result.Message) end
    end })
    return function() tab:Destroy() end
end

return Pets
