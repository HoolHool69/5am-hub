--!strict

local Teleports = { Name = "Teleports" }

function Teleports.Init(context: any)
    local runtime = context.Runtime
    local tab = context.Window:AddTab({ Title = "Teleports" })
    local locations = tab:AddSection("Locations")
    local gates = tab:AddSection("Gates")
    local bookmark = nil
    local selection = locations:AddDropdown("CiupapiDestination", { Title = "Destination", Values = runtime:LocationNames(), Default = "Hub", Searchable = true, Flag = "CiupapiDestination" })
    locations:AddButton({ Title = "Teleport", Callback = function()
        local result = runtime:Teleport(tostring(runtime:Flag("Destination", "Hub")))
        if not result.Success then context.Notify("Teleport", result.Message) end
    end })
    locations:AddButton({ Title = "Refresh Locations", Callback = function() selection:SetValues(runtime:LocationNames()) end })
    locations:AddButton({ Title = "Return to Hub", Callback = function() runtime:Teleport("Hub") end })
    locations:AddButton({ Title = "Save Position", Callback = function()
        local _, root = runtime:Character()
        if root then bookmark = root.CFrame end
    end })
    locations:AddButton({ Title = "Return to Saved Position", Callback = function()
        local _, root = runtime:Character()
        if root and bookmark then root.CFrame = bookmark; root.AssemblyLinearVelocity = Vector3.zero end
    end })
    gates:AddToggle("CiupapiInstantGates", { Title = "Instant Gate Prompts", Default = false, Flag = "CiupapiInstantGates" })
    gates:AddButton({ Title = "Use Nearest Unlocked Gate", Callback = function()
        local result = runtime:NearestGate()
        if not result.Success then context.Notify("Gates", result.Message) end
    end })
    return function() tab:Destroy() end
end

return Teleports
