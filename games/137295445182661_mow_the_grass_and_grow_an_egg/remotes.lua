--!strict

local Remotes = {}
Remotes.__index = Remotes

local allowedActions = {
    Use = true, Stomp = true, Place = true, Hatch = true, SkipFor = true,
    Grass = true, Egg = true, Scythe = true, Can = true,
    ScytheMax = true, CanMax = true, Rebirth = true, Quest = true,
    Merge = true, EquipBest = true, Equip = true, Sell = true,
    ClaimSet = true, Medal = true, Medals = true, Afk = true,
    Setting = true, Wheel = true, Daily = true, BuddyBest = true, BuddyEquip = true,
    BuddyBox = true, Boss = true,
}

function Remotes.new(_player: any?, root: any?, rootResolver: (() -> any?)?): any
    local resolver = rootResolver or function()
        return game:GetService("ReplicatedStorage"):FindFirstChild("Remotes")
    end
    return setmetatable({ Root = root, RootResolver = resolver, Destroyed = false }, Remotes)
end

function Remotes:Resolve(name: string): any?
    if self.Destroyed then return nil end
    if not self.Root or (typeof(self.Root) == "Instance" and not self.Root.Parent) then
        self.Root = self.RootResolver()
    end
    if not self.Root then return nil end
    local remote = self.Root:FindFirstChild(name)
    if not remote or not remote.Parent then return nil end
    if type(remote.IsA) == "function" and not remote:IsA("RemoteEvent") then return nil end
    return remote
end

function Remotes:FireAction(actionName: string, ...: any): any
    if not allowedActions[actionName] then
        return { Success = false, Message = "Unsupported game action: " .. tostring(actionName) }
    end
    local remote = self:Resolve("Action")
    if not remote then return { Success = false, Message = "Game Action remote unavailable." } end
    local ok, err = pcall(remote.FireServer, remote, actionName, ...)
    return { Success = ok, Message = if ok then "Request sent; waiting for game state." else tostring(err) }
end

function Remotes:ConnectState(callback: (any) -> ()): any?
    local remote = self:Resolve("State")
    return if remote then remote.OnClientEvent:Connect(callback) else nil
end

function Remotes:TriggerPrompt(prompt: any, environment: any): any
    if not prompt or not prompt.Parent or not prompt.Enabled then
        return { Success = false, Message = "Game prompt is unavailable." }
    end
    local fire = environment and (environment.fireproximityprompt or environment.fire_proximity_prompt)
    if type(fire) == "function" then
        local ok, err = pcall(fire, prompt, 0)
        return { Success = ok, Message = if ok then "Prompt activated; waiting for game state." else tostring(err) }
    end
    local ok, err = pcall(function()
        prompt:InputHoldBegin()
        prompt:InputHoldEnd()
    end)
    return { Success = ok, Message = if ok then "Prompt activated; waiting for game state." else tostring(err) }
end

function Remotes:TriggerClick(clickDetector: any, environment: any): any
    if not clickDetector or not clickDetector.Parent then
        return { Success = false, Message = "Game click target is unavailable." }
    end
    local fire = environment and environment.fireclickdetector
    if type(fire) ~= "function" then
        return { Success = false, Message = "fireclickdetector is unavailable." }
    end
    local ok, err = pcall(fire, clickDetector)
    return { Success = ok, Message = if ok then "Click activated; waiting for game state." else tostring(err) }
end

function Remotes:Destroy()
    self.Destroyed = true
    self.Root = nil
end

return Remotes
