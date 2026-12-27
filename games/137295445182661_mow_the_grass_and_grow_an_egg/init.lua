--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local HttpService = game:GetService("HttpService")

local Policy = require(script.policy)
local Remotes = require(script.remotes)
local Runtime = require(script.runtime)
local Animations = require(script.animations)
local Reach = require(script.reach)
local Afk = require(script.afk)
local features = {
    require(script.features.farm),
    require(script.features.eggs),
    require(script.features.quests),
    require(script.features.pets),
    require(script.features.progression),
}

local activeCleanup: (() -> ())? = nil

local module = {
    Meta = {
        Name = "Mow the Grass and Grow an Egg",
        DisplayName = "Mow the Grass and Grow an Egg",
        Version = "1.0.0",
        Author = "5AM Hub",
        PlaceIds = { 137295445182661 },
    },
}

function module.Destroy()
    if activeCleanup then
        local cleanup = activeCleanup
        activeCleanup = nil
        cleanup()
    end
end

function module.Init(UI: any, Loader: any): any
    module.Destroy()
    local player = Players.LocalPlayer
    local configModule = ReplicatedStorage:FindFirstChild("Config")
    local plotData = ReplicatedStorage:FindFirstChild("PlotData")
    local plots = workspace:FindFirstChild("Plots")
    if not player or not configModule or not plotData or not plots then
        UI:Notify({ Title = "5AM Hub", Content = "Grass & Eggs game data is unavailable." })
        return nil
    end
    local ok, config = pcall(require, configModule)
    if not ok or type(config) ~= "table" then
        UI:Notify({ Title = "5AM Hub", Content = "Could not load this game's Config module: " .. tostring(config) })
        return nil
    end

    local shared = Loader and Loader.ActiveWindow
    local useShared = shared and shared.Instance and shared.Instance.Parent ~= nil
    local window = if useShared then shared else UI:CreateWindow({ Title = "5AM Hub", SubTitle = "Mow the Grass and Grow an Egg" })
    if window.SetSubTitle then window:SetSubTitle("Mow the Grass and Grow an Egg") end
    if Loader then Loader.ActiveWindow = window end

    local environment = if Loader and Loader.Utils and Loader.Utils.GetEnvironment
        then Loader.Utils:GetEnvironment() else getfenv(0)
    local remotes = Remotes.new(player)
    local context: any = {
        Window = window,
        Flags = UI.Flags,
        Config = config,
        Policy = Policy,
        Remotes = remotes,
        LocalPlayer = player,
        PlotData = plotData,
        Plots = plots,
        Workspace = workspace,
        HttpService = HttpService,
        Environment = environment,
        Game = game,
        Notify = function(title: string, message: string, duration: number?)
            UI:Notify({ Title = title, Content = message, Duration = duration or 5 })
        end,
    }
    local runtime = Runtime.new(context)
    local animations = Animations.new(context)
    local reach = Reach.new(context)
    local afk = Afk.new(context)
    context.Runtime = runtime
    context.Animations = animations
    context.Reach = reach
    context.Afk = afk
    local cleanups = {}
    local destroyingConnection: any = nil
    local cleaned = false
    local function Cleanup()
        if cleaned then return end
        cleaned = true
        runtime:Destroy()
        animations:Destroy()
        reach:Destroy()
        afk:Destroy()
        if destroyingConnection then destroyingConnection:Disconnect() end
        for index = #cleanups, 1, -1 do pcall(cleanups[index]) end
        remotes:Destroy()
        if Loader and Loader.ActiveWindow == window and not useShared then Loader.ActiveWindow = nil end
        if useShared then
            if window.SetSubTitle then window:SetSubTitle("Universal") end
        else
            window:Destroy()
        end
    end
    activeCleanup = Cleanup
    for _, feature in features do
        local featureOk, cleanup = pcall(feature.Init, context)
        if featureOk and type(cleanup) == "function" then
            table.insert(cleanups, cleanup)
        elseif not featureOk then
            context.Notify(feature.Name, tostring(cleanup), 8)
        end
    end
    if window.Instance and window.Instance.Destroying then
        destroyingConnection = window.Instance.Destroying:Connect(Cleanup)
    end
    runtime:Start()
    task.spawn(function()
        for _ = 1, 40 do
            if cleaned or animations:Start() then return end
            if animations.WarnedUnsupported then return end
            task.wait(0.25)
        end
        context.Notify("Animations", "Game reveal handlers did not load; animation skipping is unavailable.", 6)
    end)
    return window
end

return module
