--!strict

local Animations = require("../animations")

local values = { MowEggSkipHatchAnimation = true, MowEggSkipMergeAnimation = false,
    MowEggSkipRebirthAnimation = true, MowEggSkipBuddyBoxAnimation = true }
local played = { Hatch = 0, Rebirth = 0, BuddyBox = 0 }
local closed = 0
local originalHatch = function() played.Hatch += 1 end
local originalRebirth = function() played.Rebirth += 1 end
local originalBuddyBox = function() played.BuddyBox += 1 end
local handlers = { Hatch = originalHatch, Rebirth = originalRebirth,
    BuddyBox = originalBuddyBox, Toast = function() end }
local gameContext = {
    overlay = { Name = "HatchUI", Parent = true },
    handlers = handlers,
    current = function() return true end,
    close = function() closed += 1 end,
}
local notifications = {}
local context = {
    Flags = { Get = function(_, key) return values[key] end },
    Environment = { getgc = function() return { {}, gameContext } end },
    Notify = function(_, message) table.insert(notifications, message) end,
}
local animations = Animations.new(context)
assert(animations:Start(), "Known game reveal handlers must be discovered")
handlers.Hatch({ pet = { e = "Meadow", r = 1 } })
assert(played.Hatch == 0, "Enabled Hatch skip must bypass the reveal queue")
handlers.Hatch({ merged = true, pet = { e = "Meadow", r = 1 } })
assert(played.Hatch == 1, "Disabled Merge skip must allow the original merged reveal")
values.MowEggSkipMergeAnimation = true
handlers.Hatch({ merged = true, pet = { e = "Meadow", r = 1 } })
assert(played.Hatch == 1, "Enabled Merge skip must bypass merged reveals independently")
handlers.Rebirth({ count = 2 })
assert(played.Rebirth == 0 and closed == 1, "Skipped Rebirth must close the open game page without a scene")
handlers.BuddyBox({ all = { "Buddy" }, next = 10 })
assert(played.BuddyBox == 0, "Enabled buddy-box skip must bypass the reveal queue")
values.MowEggSkipHatchAnimation = false
values.MowEggSkipRebirthAnimation = false
values.MowEggSkipBuddyBoxAnimation = false
handlers.Hatch({ pet = { e = "Meadow", r = 1 } })
handlers.Rebirth({ count = 3 })
handlers.BuddyBox({ all = { "Buddy" }, next = 10 })
assert(played.Hatch == 2 and played.Rebirth == 1,
    "Disabled toggles must delegate to each original game handler")
assert(played.BuddyBox == 1, "Disabled buddy-box skip must run the original reveal")
local replacement = Animations.new(context)
assert(replacement:Start(), "Re-init must replace an active controller")
handlers.Hatch({ pet = { e = "Meadow", r = 1 } })
assert(played.Hatch == 3, "Replacing an active controller must not stack wrappers")
animations:Destroy()
replacement:Destroy()
assert(handlers.Hatch == originalHatch and handlers.Rebirth == originalRebirth
    and handlers.BuddyBox == originalBuddyBox,
    "Unload must restore the game's handlers exactly")
local second = Animations.new(context)
assert(second:Start(), "Re-init must be able to install the wrappers again")
handlers.Hatch({ pet = { e = "Meadow", r = 1 } })
assert(played.Hatch == 4, "Re-init must not stack old wrappers")
second:Destroy()

local missing = Animations.new({ Flags = context.Flags, Environment = {}, Notify = context.Notify })
assert(not missing:Start() and #notifications > 0, "Missing executor introspection must report unsupported")
local warningCount = #notifications
assert(not missing:Start() and #notifications == warningCount,
    "Retrying an unsupported executor must not spam notifications")
local available = false
local lateNotifications = {}
local late = Animations.new({ Flags = context.Flags,
    Environment = { getgc = function() return if available then { gameContext } else {} end },
    Notify = function(_, message) table.insert(lateNotifications, message) end })
assert(not late:Start() and #lateNotifications == 0, "Loading game UI later must not be reported as unsupported")
available = true
assert(late:Start(), "Reveal handlers must bind when the game UI loads later")
late:Destroy()
local sharedGlobal = {}
local function proxyEnvironment()
    return { getgc = function() return { gameContext } end,
        getgenv = function() return sharedGlobal end }
end
local oldLoad = Animations.new({ Flags = context.Flags, Environment = proxyEnvironment() })
local newLoad = Animations.new({ Flags = context.Flags, Environment = proxyEnvironment() })
assert(oldLoad:Start() and newLoad:Start(), "Both script loads must find the game handlers")
assert(not oldLoad.Active, "A second loader execution must retire the previous reveal controller")
newLoad:Destroy()
assert(handlers.Hatch == originalHatch and handlers.Rebirth == originalRebirth
    and handlers.BuddyBox == originalBuddyBox,
    "A second loader execution must restore the original handlers on unload")
assert(Animations.Classify("Hatch", { merged = true }) == "Merge", "Merged Hatch must classify as Merge")
print("PASS grass egg animation skips")
