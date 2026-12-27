--!strict

local Farm = { Name = "Farm" }

function Farm.Init(context: any): () -> ()
    local tab = context.Window:AddTab({ Title = "Farm" })
    local field = tab:AddSection("Field")
    local tools = tab:AddSection("Tools")
    field:AddToggle("MowEggAutoFarm", { Title = "Auto Farm", Default = false, Flag = "MowEggAutoFarm" })
    field:AddToggle("MowEggAutoMow", { Title = "Auto Mow", Default = true, Flag = "MowEggAutoMow" })
    field:AddToggle("MowEggAutoPlant", { Title = "Auto Plant", Default = true, Flag = "MowEggAutoPlant" })
    field:AddToggle("MowEggAutoWaterQuest", { Title = "Water for Quests", Default = true, Flag = "MowEggAutoWaterQuest" })
    tools:AddToggle("MowEggAutoEquipTools", { Title = "Auto Equip Tools", Default = true, Flag = "MowEggAutoEquipTools" })
    tools:AddToggle("MowEggExpandLocalReach", { Title = "Expand Local Reach", Default = true, Flag = "MowEggExpandLocalReach" })
    tools:AddDropdown("MowEggMovement", { Title = "Movement", Values = { "Auto", "Plot Hop", "Remote Only" }, Default = "Auto", Flag = "MowEggMovement" })
    tools:AddSlider("MowEggActionInterval", { Title = "Action Interval", Min = 0.1, Max = 2, Default = 0.46, Increment = 0.02, Flag = "MowEggActionInterval" })
    field:AddButton({ Title = "Farm Once", Callback = function()
        local snapshot = context.Runtime:GetSnapshot()
        if snapshot then context.Runtime:FarmStep(snapshot) end
    end })
    field:AddButton({ Title = "Stop All Automation", Callback = function() context.Runtime:Stop() end })
    return function() tab:Destroy() end
end

return Farm
