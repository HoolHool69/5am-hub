--!strict

local modules = {
    require("../features/farm"),
    require("../features/eggs"),
    require("../features/quests"),
    require("../features/pets"),
    require("../features/progression"),
}
local registered = {}
local section = {}
for _, method in { "AddToggle", "AddSlider", "AddDropdown", "AddButton" } do
    section[method] = function(_, idOrOptions, options)
        local item = options or idOrOptions
        if item.Flag then registered[item.Flag] = item end
        return { Set = function() end, SetValues = function() end }
    end
end
local tab = { AddSection = function() return section end, Destroy = function() end }
local context = {
    Window = { AddTab = function() return tab end },
    Config = { Eggs = { { id = "Meadow", name = "Meadow Egg" }, { id = "Jade", name = "Jade Egg" } } },
    Runtime = { Stop = function() end, GetSnapshot = function() return nil end },
    Notify = function() end,
}
for _, feature in modules do
    assert(type(feature.Init(context)) == "function", "Every feature tab must return cleanup")
end
for _, flag in { "AutoFarm", "AutoMow", "AutoPlant", "Movement", "AutoEgg", "SelectedEgg", "GrowthTarget",
    "AutoQuests", "AutoClaimQuests", "MovementQuests", "IndexFarm", "IndexEgg", "AutoClaimIndex", "AutoMerge",
    "AutoEquipBest", "AutoBuyTools", "AutoBuyGrass", "AutoRebirth", "AutoMedals", "ForceAfk",
    "SkipHatchAnimation", "SkipMergeAnimation", "SkipRebirthAnimation", "SkipBuddyBoxAnimation", "AutoBuddyOptimizer",
    "ExpandLocalReach" } do
    assert(registered["MowEgg" .. flag], "Missing persistent UI flag: " .. flag)
end
print("PASS grass egg UI controls")
