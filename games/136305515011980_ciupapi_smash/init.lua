--!strict

local Players = game:GetService("Players")
local Remotes = require(script.remotes)
local Runtime = require(script.runtime)
local features = {
    require(script.features.farm),
    require(script.features.progression),
    require(script.features.teleports),
    require(script.features.visuals),
}

local activeCleanup: (() -> ())? = nil
local activeWindow: any = nil
local ownsWindow = false
local activeLoader: any = nil

local module = {
    Meta = {
        Name = "Ciupapi Smash", DisplayName = "Ciupapi Smash", Version = "1.1.0",
        Author = "5AM Hub", PlaceIds = { 136305515011980 },
    },
}

function module.Destroy()
    if activeCleanup then activeCleanup(); activeCleanup = nil end
    if activeLoader and ownsWindow and activeLoader.ActiveWindow == activeWindow then activeLoader.ActiveWindow = nil end
    activeLoader = nil
    if ownsWindow and activeWindow then activeWindow:Destroy()
    elseif activeWindow and activeWindow.SetSubTitle then activeWindow:SetSubTitle("Universal") end
    activeWindow = nil
    ownsWindow = false
end

function module.Init(UI: any, Loader: any): any
    module.Destroy()
    local player = Players.LocalPlayer
    if not player then UI:Notify({ Title = "5AM Hub", Content = "The local player is unavailable." }); return nil end
    local shared = Loader and Loader.ActiveWindow
    local useShared = shared and shared.Instance and shared.Instance.Parent ~= nil
    local window = if useShared then shared else UI:CreateWindow({ Title = "5AM Hub", SubTitle = "Ciupapi Smash" })
    ownsWindow = not useShared
    activeWindow = window
    activeLoader = Loader
    if window.SetSubTitle then window:SetSubTitle("Ciupapi Smash") end
    if Loader then Loader.ActiveWindow = window end
    local remotes = Remotes.new()
    local context: any = {
        Window = window, Flags = UI.Flags, Remotes = remotes, LocalPlayer = player,
        Environment = if Loader and Loader.Utils and Loader.Utils.GetEnvironment then Loader.Utils:GetEnvironment() else getfenv(0),
        Notify = function(title: string, message: string, duration: number?)
            UI:Notify({ Title = title, Content = message, Duration = duration or 5 })
        end,
    }
    local runtime = Runtime.new(context)
    context.Runtime = runtime
    local cleanups = {}
    local destroyingConnection: any = nil
    local cleaned = false
    local function Cleanup()
        if cleaned then return end
        cleaned = true
        if destroyingConnection then destroyingConnection:Disconnect(); destroyingConnection = nil end
        runtime:Destroy()
        for index = #cleanups, 1, -1 do pcall(cleanups[index]) end
        remotes:Destroy()
    end
    activeCleanup = Cleanup
    for _, feature in features do
        local ok, cleanup = pcall(feature.Init, context)
        if ok and type(cleanup) == "function" then table.insert(cleanups, cleanup)
        elseif not ok then context.Notify(feature.Name, tostring(cleanup), 8) end
    end
    if window.Instance and window.Instance.Destroying then destroyingConnection = window.Instance.Destroying:Connect(Cleanup) end
    runtime:Start()
    return window
end

return module
