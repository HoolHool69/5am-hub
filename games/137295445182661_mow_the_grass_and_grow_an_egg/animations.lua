--!strict

local Animations = {}
Animations.__index = Animations

local SINGLETON_KEY = "FiveAMGrassEggAnimations"

function Animations.new(context: any): any
    return setmetatable({
        Context = context,
        GameContext = nil,
        OriginalHatch = nil,
        OriginalRebirth = nil,
        OriginalBuddyBox = nil,
        HatchWrapper = nil,
        RebirthWrapper = nil,
        BuddyBoxWrapper = nil,
        Active = false,
        WarnedUnsupported = false,
        Storage = nil,
    }, Animations)
end

function Animations.Classify(key: string, payload: any): string?
    if key == "Hatch" then
        return if type(payload) == "table" and payload.merged == true then "Merge" else "Hatch"
    end
    return if key == "Rebirth" then "Rebirth" else nil
end

function Animations:Enabled(kind: string): boolean
    local flags = self.Context.Flags
    if not flags then return true end
    return flags:Get("MowEggSkip" .. kind .. "Animation") ~= false
end

function Animations:GlobalStorage(): any?
    local environment = self.Context.Environment
    if type(environment) ~= "table" then return nil end
    if type(environment.getgenv) == "function" then
        local ok, globalEnvironment = pcall(environment.getgenv)
        if ok and type(globalEnvironment) == "table" then return globalEnvironment end
    end
    return environment
end

function Animations:FindGameContext(): any?
    local environment = self.Context.Environment
    local getGc = environment and environment.getgc
    if type(getGc) ~= "function" then return nil end
    local ok, objects = pcall(getGc, true)
    if not ok or type(objects) ~= "table" then ok, objects = pcall(getGc) end
    if not ok or type(objects) ~= "table" then return nil end
    for _, candidate in objects do
        if type(candidate) == "table" then
            local handlers = rawget(candidate, "handlers")
            local overlay = rawget(candidate, "overlay")
            if type(handlers) == "table" and type(handlers.Hatch) == "function"
                and type(handlers.Rebirth) == "function" and type(handlers.BuddyBox) == "function"
                and overlay and overlay.Name == "HatchUI"
                and type(candidate.current) == "function" and type(candidate.close) == "function" then
                return candidate
            end
        end
    end
    return nil
end

function Animations:Start(): boolean
    if self.Active then return true end
    local environment = self.Context.Environment
    if not environment or type(environment.getgc) ~= "function" then
        if not self.WarnedUnsupported and self.Context.Notify then
            self.Context.Notify("Animations", "Reveal skipping needs executor getgc table access.", 6)
        end
        self.WarnedUnsupported = true
        return false
    end
    local storage = self:GlobalStorage()
    if storage then
        local previous = storage[SINGLETON_KEY]
        if previous and previous ~= self and type(previous.Destroy) == "function" then
            previous:Destroy()
        end
    end
    local gameContext = self:FindGameContext()
    if not gameContext then return false end
    local handlers = gameContext.handlers
    local originalHatch = handlers.Hatch
    local originalRebirth = handlers.Rebirth
    local originalBuddyBox = handlers.BuddyBox
    self.GameContext = gameContext
    self.OriginalHatch = originalHatch
    self.OriginalRebirth = originalRebirth
    self.OriginalBuddyBox = originalBuddyBox
    self.HatchWrapper = function(payload)
        if self.Active and self:Enabled(Animations.Classify("Hatch", payload) or "Hatch") then return end
        return originalHatch(payload)
    end
    self.RebirthWrapper = function(payload)
        if self.Active and self:Enabled("Rebirth") then
            if gameContext.current() then gameContext.close() end
            return
        end
        return originalRebirth(payload)
    end
    self.BuddyBoxWrapper = function(payload)
        if self.Active and self:Enabled("BuddyBox") then return end
        return originalBuddyBox(payload)
    end
    handlers.Hatch = self.HatchWrapper
    handlers.Rebirth = self.RebirthWrapper
    handlers.BuddyBox = self.BuddyBoxWrapper
    self.Active = true
    self.Storage = storage
    if storage then storage[SINGLETON_KEY] = self end
    return true
end

function Animations:Destroy()
    self.Active = false
    local gameContext = self.GameContext
    if gameContext then
        local handlers = gameContext.handlers
        if handlers.Hatch == self.HatchWrapper then handlers.Hatch = self.OriginalHatch end
        if handlers.Rebirth == self.RebirthWrapper then handlers.Rebirth = self.OriginalRebirth end
        if handlers.BuddyBox == self.BuddyBoxWrapper then handlers.BuddyBox = self.OriginalBuddyBox end
    end
    local storage = self.Storage
    if storage and storage[SINGLETON_KEY] == self then storage[SINGLETON_KEY] = nil end
    self.Storage = nil
    self.GameContext = nil
end

return Animations
