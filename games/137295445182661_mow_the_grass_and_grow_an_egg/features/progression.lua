--!strict

local Progression = { Name = "Progression" }

function Progression.Init(context: any): () -> ()
    local tab = context.Window:AddTab({ Title = "Progression" })
    local upgrades = tab:AddSection("Upgrades")
    local rewards = tab:AddSection("Rewards")
    upgrades:AddToggle("MowEggAutoBuyTools", { Title = "Auto Buy Scythe & Can", Default = false, Flag = "MowEggAutoBuyTools" })
    upgrades:AddToggle("MowEggAutoBuyGrass", { Title = "Auto Buy Grass", Default = false, Flag = "MowEggAutoBuyGrass" })
    upgrades:AddToggle("MowEggAutoBuyField", { Title = "Auto Buy Field", Default = false, Flag = "MowEggAutoBuyField" })
    upgrades:AddToggle("MowEggAutoRebirth", { Title = "Auto Rebirth", Default = false, Flag = "MowEggAutoRebirth" })
    upgrades:AddToggle("MowEggSkipRebirthAnimation", { Title = "Skip Rebirth Animation", Default = true, Flag = "MowEggSkipRebirthAnimation" })
    upgrades:AddSlider("MowEggRebirthReserve", { Title = "Rebirth Cash Reserve", Min = 0, Max = 1000000000, Default = 0, Increment = 1000000, Flag = "MowEggRebirthReserve" })
    rewards:AddToggle("MowEggAutoMedals", { Title = "Auto Claim Medals", Default = false, Flag = "MowEggAutoMedals" })
    rewards:AddToggle("MowEggForceAfk", { Title = "Keep AFK Mode", Default = false, Flag = "MowEggForceAfk" })
    rewards:AddButton({ Title = "Module Status", Callback = function() context.Notify("5AM Hub", context.Runtime.Status) end })
    return function() tab:Destroy() end
end

return Progression
