--!strict

local Remotes = {}
Remotes.__index = Remotes

-- Contracts observed in the Studio client, version 187. Every network call in
-- the package goes through this wrapper. Admin endpoints are not registered.
local PATHS = {
    GetCollection = { "CardSystem", "Events", "GetCollection" },
    CollectionUpdate = { "CardSystem", "Events", "CollectionUpdate" },
    CurrencyUpdate = { "CardSystem", "Events", "CurrencyUpdate" },
    BuyPack = { "CardSystem", "Events", "BuyPack" },
    OpenPack = { "CardSystem", "Events", "OpenPack" },
    SellDuplicate = { "CardSystem", "Events", "SellDuplicate" },
    SellDuplicateResult = { "CardSystem", "Events", "SellDuplicateResult" },
    GetDeskDisplay = { "CardSystem", "Events", "GetDeskDisplay" },
    StreamControl = { "CardSystem", "Events", "StreamControl" },
    StreamCareerUpdate = { "CardSystem", "Events", "StreamCareerUpdate" },
    LivestreamEvent = { "CardSystem", "Events", "LivestreamEvent" },
    TradeLobby = { "CardSystem", "Events", "TradeLobby" },
    DailyRewards = { "CardSystem", "DailyRewardsRequest" },
    DailyQuests = { "CardSystem", "Events", "DailyQuestsRequest" },
    Achievements = { "CardSystem", "AchievementsRequest" },
    Grading = { "CardSystem", "GradingRequest" },
    Marketplace = { "CardSystem", "MarketplaceRequest" },
}

local function Failure(code: string, message: string): any
    return { Success = false, Code = code, Message = message }
end

function Remotes.new(): any
    return setmetatable({ Cache = {} }, Remotes)
end

function Remotes:Resolve(name: string): (Instance?, any?)
    local cached = self.Cache[name]
    if cached and cached.Parent then return cached, nil end
    local path = PATHS[name]
    if not path then return nil, Failure("UNKNOWN_REMOTE", name) end
    local current: Instance = game:GetService("ReplicatedStorage")
    for _, segment in path do
        local child = current:FindFirstChild(segment)
        if not child then
            -- The client recognizes both locations for the listing service.
            if name == "Marketplace" then
                local fallback = game:GetService("ReplicatedStorage"):FindFirstChild("MarketplaceRequest")
                if fallback then self.Cache[name] = fallback; return fallback, nil end
            end
            return nil, Failure("REMOTE_MISSING", name .. " is unavailable at " .. segment)
        end
        current = child
    end
    self.Cache[name] = current
    return current, nil
end

function Remotes:Fire(name: string, ...: any): any
    local remote, failure = self:Resolve(name)
    if not remote then return failure end
    if not remote:IsA("RemoteEvent") then return Failure("WRONG_TYPE", name) end
    local ok, message = pcall(remote.FireServer, remote, ...)
    return if ok then { Success = true, Code = "SENT" } else Failure("CALL_FAILED", tostring(message))
end

function Remotes:Invoke(name: string, ...: any): any
    local remote, failure = self:Resolve(name)
    if not remote then return failure end
    if not remote:IsA("RemoteFunction") then return Failure("WRONG_TYPE", name) end
    local ok, value = pcall(remote.InvokeServer, remote, ...)
    return if ok then { Success = true, Code = "OK", Value = value } else Failure("CALL_FAILED", tostring(value))
end

function Remotes:Connect(name: string, callback: (...any) -> ()): (any?, any?)
    local remote, failure = self:Resolve(name)
    if not remote then return nil, failure end
    if not remote:IsA("RemoteEvent") then return nil, Failure("WRONG_TYPE", name) end
    local ok, connection = pcall(function() return remote.OnClientEvent:Connect(callback) end)
    return if ok then connection else nil, if ok then nil else Failure("CONNECT_FAILED", tostring(connection))
end

function Remotes:StopStream(button: any, activate: () -> boolean): any
    if button and button:IsA("GuiButton") and button.Text == "END LIVE" then
        -- Native stopStream also invalidates its local worker and resets the
        -- stream HUD. That callback owns the matching StreamControl(false).
        if activate() then return { Success = true, Code = "NATIVE_STOP", Message = "Stream stopped through the native controller." } end
        return Failure("NATIVE_INPUT_UNAVAILABLE", "Use the game's END LIVE button to stop; native cleanup cannot be invoked in this executor.")
    end
    return self:Fire("StreamControl", false)
end

function Remotes:Destroy()
    table.clear(self.Cache)
end

return Remotes
