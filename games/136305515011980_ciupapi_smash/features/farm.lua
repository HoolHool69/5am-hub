--!strict

local Farm = { Name = "Farm" }

function Farm.Init(context: any)
    local runtime = context.Runtime
    local tab = context.Window:AddTab({ Title = "Farm" })
    local actions = tab:AddSection("Smashing")
    local farming = tab:AddSection("Resources")
    local function Toggle(section: any, key: string, title: string, default: boolean?)
        section:AddToggle("Ciupapi" .. key, { Title = title, Default = default == true, Flag = "Ciupapi" .. key })
    end
    local function Slider(section: any, key: string, title: string, low: number, high: number, default: number, step: number)
        section:AddSlider("Ciupapi" .. key, { Title = title, Min = low, Max = high, Default = default, Increment = step, Flag = "Ciupapi" .. key })
    end
    local function Button(title: string, callback: () -> any)
        actions:AddButton({ Title = title, Callback = function()
            local result = callback()
            if result and not result.Success then context.Notify("Smash", result.Message) end
        end })
    end
    Toggle(actions, "AutoSmash", "Auto Smash")
    Slider(actions, "SmashInterval", "Smash Interval", 0.01, 1, 0.08, 0.01)
    Toggle(actions, "NoCooldown", "No Ground Pound Cooldown")
    Toggle(actions, "InstantPound", "Instant Ground Pound")
    Toggle(actions, "AutoPound", "Auto Ground Pound")
    Slider(actions, "PoundInterval", "Ground Pound Interval", 0.03, 5, 0.1, 0.01)
    Button("Smash Once", function() return context.Remotes:Smash() end)
    Button("Ground Pound Once", function() return runtime:Pound() end)
    Toggle(farming, "AutoFarm", "Auto Farm")
    Toggle(farming, "GoldenFirst", "Prioritize Golden Trees", true)
    farming:AddDropdown("CiupapiResources", { Title = "Resources", Values = { "Tree", "Rock", "Crystal" }, Multi = true, Default = { "Tree", "Rock", "Crystal" }, Flag = "CiupapiResources", Callback = function() runtime.Target = nil end })
    local function Zones(): {string}
        local result = { "All" }
        for _, name in runtime:LocationNames() do
            if string.match(name, "^Zone %d+$") then table.insert(result, name) end
        end
        return result
    end
    local previousZone = context.Flags:Get("CiupapiFarmZone")
    if type(previousZone) == "string" then context.Flags:Set("CiupapiFarmZone", { previousZone }) end
    local zones = farming:AddDropdown("CiupapiFarmZone", { Title = "Farm Zones", Values = Zones(), Multi = true, Default = { "All" }, Flag = "CiupapiFarmZone", Callback = function() runtime.Target = nil end })
    farming:AddDropdown("CiupapiMovement", { Title = "Movement", Values = { "Teleport", "Walk" }, Default = "Teleport", Flag = "CiupapiMovement" })
    Slider(farming, "StandDistance", "Distance from Target", 2, 20, 4, 0.5)
    Slider(farming, "TargetTime", "Seconds per Target", 0.25, 10, 3, 0.25)
    farming:AddButton({ Title = "Refresh Farm Zones", Callback = function() zones:SetValues(Zones()) end })
    farming:AddButton({ Title = "Select All Farm Zones", Callback = function() zones:Set({ "All" }) end })
    farming:AddButton({ Title = "Clear Farm Zones", Callback = function() zones:Set({}) end })
    farming:AddButton({ Title = "Stop All Automation", Callback = function() runtime:Stop() end })
    return function() tab:Destroy() end
end

return Farm
