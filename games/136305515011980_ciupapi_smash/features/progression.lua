--!strict

local Progression = { Name = "Progression" }

function Progression.Init(context: any)
    local runtime = context.Runtime
    local tab = context.Window:AddTab({ Title = "Progression" })
    local upgrades = tab:AddSection("Upgrades")
    local rebirth = tab:AddSection("Rebirth")
    upgrades:AddToggle("CiupapiAutoUpgrade", { Title = "Auto Upgrade", Default = false, Flag = "CiupapiAutoUpgrade" })
    upgrades:AddDropdown("CiupapiUpgrades", { Title = "Upgrade Selection", Values = { "value", "swing", "reach", "move" }, Multi = true, Default = { "value", "swing", "reach", "move" }, Flag = "CiupapiUpgrades" })
    upgrades:AddSlider("CiupapiWoodReserve", { Title = "Keep Wood", Min = 0, Max = 1000000, Default = 0, Increment = 100, Flag = "CiupapiWoodReserve" })
    for _, entry in { { "value", "Upgrade Tree Value" }, { "swing", "Upgrade Swing" }, { "reach", "Upgrade Reach" }, { "move", "Upgrade Movement" } } do
        upgrades:AddButton({ Title = entry[2], Callback = function()
            local result = runtime:BuyUpgrade(entry[1])
            if not result.Success then context.Notify("Upgrades", result.Message) end
        end })
    end
    upgrades:AddButton({ Title = "Refresh Shop", Callback = function() context.Remotes:Sync() end })
    upgrades:AddButton({ Title = "Reset Shop Queue", Callback = function() runtime:ResetShopQueue() end })
    rebirth:AddToggle("CiupapiAutoRebirth", { Title = "Auto Rebirth", Default = false, Flag = "CiupapiAutoRebirth" })
    rebirth:AddButton({ Title = "Rebirth", Callback = function()
        local result = runtime:Rebirth()
        if not result.Success then context.Notify("Rebirth", result.Message) end
    end })
    rebirth:AddButton({ Title = "Show Progress", Callback = function() context.Notify("Ciupapi Smash", runtime:Summary(), 8) end })
    return function() tab:Destroy() end
end

return Progression
