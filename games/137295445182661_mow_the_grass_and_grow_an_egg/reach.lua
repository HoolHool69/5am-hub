--!strict

local Reach = {}
Reach.__index = Reach

function Reach.new(context: any): any
    return setmetatable({ Context = context, Originals = {} }, Reach)
end

function Reach:Restore()
    for instance, properties in self.Originals do
        pcall(function()
            for name, value in properties do instance[name] = value end
        end)
    end
    table.clear(self.Originals)
end

function Reach:Apply(ownerModel: any?, tool: any?)
    local flags = self.Context.Flags
    if not flags or flags:Get("MowEggExpandLocalReach") ~= true then
        self:Restore()
        return
    end
    if ownerModel then
        for _, descendant in ownerModel:GetDescendants() do
            if descendant:IsA("ProximityPrompt") then
                if not self.Originals[descendant] then
                    self.Originals[descendant] = { MaxActivationDistance = descendant.MaxActivationDistance }
                end
                descendant.MaxActivationDistance = math.max(descendant.MaxActivationDistance, 96)
            end
        end
    end
    local handle = tool and tool:FindFirstChild("Handle")
    if handle and handle:IsA("BasePart") then
        if not self.Originals[handle] then
            self.Originals[handle] = { Size = handle.Size, Transparency = handle.Transparency,
                CanCollide = handle.CanCollide, Massless = handle.Massless }
        end
        local size = handle.Size
        local newVector = self.Context.NewVector or Vector3.new
        handle.Size = newVector(math.max(size.X, 48), math.max(size.Y, 48), math.max(size.Z, 48))
        handle.Transparency = 1
        handle.CanCollide = false
        handle.Massless = true
    end
end

function Reach:Destroy()
    self:Restore()
end

return Reach
