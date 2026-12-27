--!strict

local Afk = {}
Afk.__index = Afk

local SINGLETON_KEY = "FiveAMGrassEggAfkGuard"

function Afk.new(context: any): any
    return setmetatable({ Context = context, Guard = nil, Requested = false,
        Active = false, WarnedUnsupported = false }, Afk)
end

function Afk:GlobalStorage(): any?
    local environment = self.Context.Environment
    if type(environment) ~= "table" then return nil end
    if type(environment.getgenv) == "function" then
        local ok, globalEnvironment = pcall(environment.getgenv)
        if ok and type(globalEnvironment) == "table" then return globalEnvironment end
    end
    return if type(environment._G) == "table" then environment._G else environment
end

function Afk:Warn(message: string)
    if self.WarnedUnsupported then return end
    self.WarnedUnsupported = true
    if self.Context.Notify then self.Context.Notify("AFK", message, 6) end
end

function Afk:Start(): boolean
    if self.Active then return true end
    local environment = self.Context.Environment
    if not environment or type(environment.hookmetamethod) ~= "function"
        or type(environment.newcclosure) ~= "function"
        or type(environment.getnamecallmethod) ~= "function" then
        self:Warn("This executor cannot hold game AFK during active input; AFK reassertion remains available.")
        return false
    end
    local action = self.Context.Remotes and self.Context.Remotes:Resolve("Action")
    if not action then return false end
    local storage = self:GlobalStorage()
    if not storage then self:Warn("A shared executor environment is needed for the AFK guard."); return false end
    local guard = storage[SINGLETON_KEY]
    if guard then
        if guard.Current and guard.Current ~= self then
            guard.Current.Active = false
            guard.Current.Requested = false
        end
        guard.Current = self
        guard.Action = action
        self.Guard = guard
        self.Active = true
        return true
    end
    guard = { Current = self, Action = action }
    local original: any = nil
    local wrapped, wrapper = pcall(environment.newcclosure, function(remote: any, ...: any)
        local current = guard.Current
        if current and current.Active and current.Requested and remote == guard.Action then
            local flags = current.Context.Flags
            if flags and flags:Get("MowEggForceAfk") == true then
                local ok, method = pcall(environment.getnamecallmethod)
                if ok and method == "FireServer" then
                    local actionName, enabled = ...
                    if actionName == "Afk" and enabled == false then return nil end
                end
            end
        end
        return original(remote, ...)
    end)
    if not wrapped or type(wrapper) ~= "function" then
        self:Warn("AFK input guard could not be installed; AFK reassertion remains available.")
        return false
    end
    local ok, previous = pcall(environment.hookmetamethod, self.Context.Game or game, "__namecall", wrapper)
    if not ok or type(previous) ~= "function" then
        self:Warn("AFK input guard could not be installed; AFK reassertion remains available.")
        return false
    end
    original = previous
    storage[SINGLETON_KEY] = guard
    self.Guard = guard
    self.Active = true
    return true
end

function Afk:SetEnabled(enabled: boolean): boolean
    self.Requested = enabled == true
    if not self.Requested then return true end
    if not self:Start() then return false end
    local action = self.Context.Remotes:Resolve("Action")
    if action then self.Guard.Action = action end
    return true
end

function Afk:Destroy()
    self.Requested = false
    self.Active = false
    local guard = self.Guard
    if guard and guard.Current == self then guard.Current = nil end
    self.Guard = nil
end

return Afk
