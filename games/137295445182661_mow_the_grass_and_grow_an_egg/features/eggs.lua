--!strict

local Eggs = { Name = "Eggs" }

function Eggs.Init(context: any): () -> ()
    local tab = context.Window:AddTab({ Title = "Eggs" })
    local cycle = tab:AddSection("Egg Cycle")
    local care = tab:AddSection("Incubator")
    local values = {}
    for _, egg in context.Config.Eggs do
        if not egg.hidden or egg.weekend then table.insert(values, egg.id) end
    end
    cycle:AddDropdown("MowEggSelectedEgg", { Title = "Egg", Values = values, Default = "Meadow", Flag = "MowEggSelectedEgg" })
    cycle:AddToggle("MowEggAutoEgg", { Title = "Auto Egg Cycle", Default = false, Flag = "MowEggAutoEgg" })
    cycle:AddToggle("MowEggAutoHatch", { Title = "Auto Hatch", Default = true, Flag = "MowEggAutoHatch" })
    cycle:AddToggle("MowEggSkipHatchAnimation", { Title = "Skip Hatch Animation", Default = true, Flag = "MowEggSkipHatchAnimation" })
    cycle:AddSlider("MowEggGrowthTarget", { Title = "Growth Target", Min = 1, Max = 3, Default = 3, Increment = 1, Flag = "MowEggGrowthTarget" })
    care:AddToggle("MowEggAutoCare", { Title = "Auto Care", Default = true, Flag = "MowEggAutoCare" })
    care:AddButton({ Title = "Run Egg Step", Callback = function()
        local snapshot = context.Runtime:GetSnapshot()
        if snapshot then context.Runtime:EggStep(snapshot) end
    end })
    care:AddButton({ Title = "Egg Status", Callback = function()
        local snapshot = context.Runtime:GetSnapshot()
        if not snapshot then context.Notify("Eggs", "Owned plot not found."); return end
        local name = snapshot.EggId or "Empty"
        context.Notify("Eggs", name .. " | food " .. tostring(snapshot.Food) .. " | pen " .. tostring(snapshot.PenCount) .. "/" .. tostring(snapshot.PenCapacity))
    end })
    return function() tab:Destroy() end
end

return Eggs
