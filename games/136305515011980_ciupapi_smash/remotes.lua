--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Remotes = {}
Remotes.__index = Remotes

local allowed = {
    SmashRequest = true, PoundRequest = true, FX = true, ComboUpdate = true,
    ZoneUpdate = true, ShopUpdate = true, ShopRequest = true,
}

function Remotes.new(): any
    return setmetatable({ Cache = {}, Destroyed = false }, Remotes)
end

function Remotes:Resolve(name: string): any
    if self.Destroyed or not allowed[name] then return nil end
    local remote = self.Cache[name]
    if remote and remote.Parent then return remote end
    remote = ReplicatedStorage:FindFirstChild(name)
    if remote and remote:IsA("RemoteEvent") then self.Cache[name] = remote; return remote end
    return nil
end

function Remotes:Fire(name: string, ...: any): any
    local remote = self:Resolve(name)
    if not remote then return { Success = false, Message = name .. " is unavailable." } end
    local ok, message = pcall(remote.FireServer, remote, ...)
    return { Success = ok, Message = if ok then "Request sent." else tostring(message) }
end

function Remotes:Connect(name: string, callback: (...any) -> ()): any?
    local remote = self:Resolve(name)
    return if remote then remote.OnClientEvent:Connect(callback) else nil
end

function Remotes:Smash(): any
    return self:Fire("SmashRequest")
end

function Remotes:Pound(phase: string): any
    if phase ~= "start" and phase ~= "land" then return { Success = false, Message = "Invalid pound phase." } end
    return self:Fire("PoundRequest", phase)
end

function Remotes:Buy(key: string): any
    if key ~= "value" and key ~= "swing" and key ~= "reach" and key ~= "move" then
        return { Success = false, Message = "Unknown upgrade." }
    end
    return self:Fire("ShopRequest", "buy", key)
end

function Remotes:Rebirth(): any
    return self:Fire("ShopRequest", "rebirth")
end

function Remotes:Sync()
    self:Fire("ShopRequest", "sync")
    self:Fire("ZoneUpdate")
end

function Remotes:UseGate(prompt: ProximityPrompt, environment: any): any
    if not prompt.Parent or not prompt.Enabled then return { Success = false, Message = "Gate is locked." } end
    local fire = environment.fireproximityprompt or environment.fire_proximity_prompt
    if type(fire) ~= "function" then return { Success = false, Message = "fireproximityprompt is unavailable." } end
    local ok, message = pcall(fire, prompt, 0)
    return { Success = ok, Message = if ok then "Gate activated." else tostring(message) }
end

function Remotes:Destroy()
    self.Destroyed = true
    table.clear(self.Cache)
end

return Remotes
