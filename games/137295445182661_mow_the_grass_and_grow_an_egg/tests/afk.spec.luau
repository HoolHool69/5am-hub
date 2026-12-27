--!strict

local Afk = require("../afk")

local shared = {}
local method = "FireServer"
local action = {}
local other = {}
local gameTarget = {}
local hooked = nil
local installed = 0
local forwarded = {}
local function original(remote, name, value)
    table.insert(forwarded, { remote, name, value })
    return "forwarded"
end
local environment = {
    getgenv = function() return shared end,
    getnamecallmethod = function() return method end,
    newcclosure = function(callback) return callback end,
    hookmetamethod = function(_, metamethod, callback)
        assert(metamethod == "__namecall")
        hooked = callback
        installed += 1
        return original
    end,
}
local flags = { Get = function(_, key) return key == "MowEggForceAfk" end }
local context = { Environment = environment, Flags = flags, Game = gameTarget,
    Remotes = { Resolve = function(_, key) return if key == "Action" then action else nil end } }
local afk = Afk.new(context)
assert(afk:SetEnabled(true), "AFK guard should install when executor hooks are available")
hooked(action, "Afk", false)
assert(#forwarded == 0, "Only this game's Afk-false request should be filtered")
assert(hooked(action, "Afk", true) == "forwarded", "Afk-true should be forwarded")
assert(hooked(action, "Use") == "forwarded", "Other game actions should be forwarded")
assert(hooked(other, "Afk", false) == "forwarded", "Other remotes should be forwarded")
method = "InvokeServer"
assert(hooked(action, "Afk", false) == "forwarded", "Other namecall methods should be forwarded")
method = "FireServer"
afk:SetEnabled(false)
assert(hooked(action, "Afk", false) == "forwarded", "Disabled guard must forward Afk-false")
afk:Destroy()
assert(hooked(action, "Afk", false) == "forwarded", "Unloaded guard must stay inert")
local replacement = Afk.new(context)
assert(replacement:SetEnabled(true) and installed == 1, "Re-initialization must reuse the installed namecall hook")
hooked(action, "Afk", false)
assert(#forwarded == 6, "Replacement controller should filter through the original guard")
replacement:Destroy()

local warnings = 0
local unsupported = Afk.new({ Environment = {}, Flags = flags,
    Notify = function() warnings += 1 end })
assert(not unsupported:SetEnabled(true) and warnings == 1, "Unsupported executor should report fallback")
assert(not unsupported:SetEnabled(true) and warnings == 1, "Unsupported warning should not repeat")
print("PASS grass egg AFK guard")
