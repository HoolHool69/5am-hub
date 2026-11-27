--!strict

local Visuals = { Name = "Visuals" }

function Visuals.Init(context: any)
    local tab = context.Window:AddTab({ Title = "Visuals" })
    local resources = tab:AddSection("Resources")
    resources:AddToggle("CiupapiResourceESP", { Title = "Resource Highlights", Default = false, Flag = "CiupapiResourceESP" })
    resources:AddToggle("CiupapiGoldenESP", { Title = "Golden Tree Highlight", Default = false, Flag = "CiupapiGoldenESP" })
    return function() tab:Destroy() end
end

return Visuals
