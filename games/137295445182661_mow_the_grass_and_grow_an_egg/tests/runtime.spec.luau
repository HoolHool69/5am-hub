--!strict

local Remotes = require("../remotes")
local Runtime = require("../runtime")

local calls = {}
local action = { Parent = true, FireServer = function(_, name, payload)
    table.insert(calls, { name, payload })
end }
local root = { FindFirstChild = function(_, name)
    if name == "Action" then return action end
    return nil
end }
local remotes = Remotes.new(nil, root)
assert(remotes:FireAction("Egg", { id = "Meadow", slot = 1 }).Success, "Known game action should be sent")
assert(calls[1][1] == "Egg" and calls[1][2].id == "Meadow", "Egg action must keep its payload")
assert(not remotes:FireAction("Admin", "Cash").Success and #calls == 1, "Unknown actions must not be sent")
assert(remotes:FireAction("BuddyBox", 5).Success and calls[2][1] == "BuddyBox" and calls[2][2] == 5,
    "The game remote wrapper must allow the observed five-box purchase action")
local availableRoot = nil
local lateRootRemotes = Remotes.new(nil, nil, function() return availableRoot end)
assert(not lateRootRemotes:FireAction("Medals").Success, "Missing Remotes root must be tolerated")
availableRoot = root
assert(lateRootRemotes:FireAction("Medals").Success, "Remotes root must resolve after late replication")

local fired = nil
local prompt = { Parent = true, Enabled = true }
local result = remotes:TriggerPrompt(prompt, { fireproximityprompt = function(received)
    fired = received
end })
assert(result.Success and fired == prompt, "Enabled prompt should use executor prompt activation")
prompt.Enabled = false
assert(not remotes:TriggerPrompt(prompt, { fireproximityprompt = function() error("should not run") end }).Success,
    "Disabled prompt must not be activated")

local function plot(owner)
    return { GetAttribute = function(_, name) return if name == "OwnerId" then owner else nil end }
end
local ownerPlot = plot(7)
local foreignPlot = plot(8)
local plotData = { GetChildren = function() return { foreignPlot, ownerPlot } end }
local runtime = Runtime.new({ LocalPlayer = { UserId = 7 }, PlotData = plotData })
assert(runtime:FindOwnerPlot() == ownerPlot, "Runtime must choose only the local player's plot")
assert(runtime:CanAttempt("Feed", "29", 10, 2), "First feed request should be allowed")
runtime:MarkAttempt("Feed", "29", 10)
assert(not runtime:CanAttempt("Feed", "29", 11, 2), "Unchanged food must block a premature retry")
assert(runtime:CanAttempt("Feed", "30", 11, 2), "Acknowledged food change should allow next action")
assert(runtime:CanAttempt("Feed", "29", 12, 2), "Timed-out action may retry")
assert(runtime:CanAttempt("Take", "Meadow:90", 100, -1), "A first transfer must be allowed")
runtime:MarkAttempt("Take", "Meadow:90", 100)
assert(not runtime:CanAttempt("Take", "Meadow:90", 1000, -1),
    "An unchanged transfer must not repeat while game state is stale")
assert(runtime:CanAttempt("Take", "Meadow:91", 1001, -1),
    "A changed transfer state must allow another attempt")
local clicked = false
local click = { Parent = true }
local cap = { FindFirstChildOfClass = function() return click end }
local field = { FindFirstChild = function() return cap end }
local model = { FindFirstChild = function() return field end }
local upgradeRuntime = Runtime.new({
    LocalPlayer = { UserId = 7 },
    Config = { Fields = { { tiles = 12, price = 0 }, { tiles = 18, price = 400 } }, Scythes = {}, Cans = {}, Grasses = {} },
    Policy = { NextField = function(_, soil, cash) return if soil == 12 and cash >= 400 then 2 else nil end },
    Flags = { Get = function(_, name) return name == "MowEggAutoBuyField" end },
    Environment = {},
    Remotes = { TriggerClick = function() clicked = true; return { Success = true } end },
})
upgradeRuntime.State = { plot = 1 }
upgradeRuntime:BuyStep({ Model = model, Info = { GetAttribute = function() return 12 end }, Cash = 400 })
assert(clicked, "A numerical plot id must not break affordable field buying")
local equipped = false
local petRuntime = Runtime.new({
    LocalPlayer = { UserId = 7 },
    Flags = { Get = function(_, name) return name == "MowEggAutoEquipBest" end },
    Policy = { MergeKeys = function() return {} end },
    Remotes = { FireAction = function(_, name)
        if name == "EquipBest" then equipped = true end
        return { Success = true }
    end },
    HttpService = { JSONDecode = function() return {} end },
})
petRuntime.State = { pets = {}, rebirths = 0 }
petRuntime:PetStep({ Info = { GetAttribute = function() return "[]" end } })
assert(equipped, "Missing equipped-pet state must not crash auto-equip")
local buddyCalls = {}
local buddyObjective = nil
local buddyRuntime = Runtime.new({
    LocalPlayer = { GetAttribute = function() return nil end },
    Config = { Buddies = {}, Grasses = {} },
    Flags = { Get = function(_, name)
        return if name == "MowEggAutoBuddyOptimizer" or name == "MowEggIndexFarm" then true else nil
    end },
    Policy = { EggStep = function(snapshot)
        return if snapshot.Tasks and snapshot.Tasks.water == 0 then { Action = "Care", Task = "water" } else nil
    end, SelectBuddyTeam = function(_, _, objective)
        buddyObjective = objective
        return { "Grow", "Reach" }
    end,
        SelectIndexGrass = function() return "Lawn" end },
    Remotes = { FireAction = function(_, name, value)
        table.insert(buddyCalls, { name, value })
        return { Success = true }
    end },
})
buddyRuntime.State = { team = { "Lucky", "Grow" }, buddies = {}, grass = { Lawn = true }, sel = "Star" }
local lowIndexSnapshot = { IndexSlot = 2 }
buddyRuntime:BuddyStep(lowIndexSnapshot)
assert(buddyObjective == "Farm", "Waiting without an active hatch should use farming buddies")
assert(buddyCalls[1][1] == "BuddyEquip" and buddyCalls[1][2] == "Lucky",
    "Objective team changes must remove an obsolete lucky buddy before adding one")
buddyRuntime:BuddyStep(lowIndexSnapshot)
assert(#buddyCalls == 1, "A buddy change must wait for a replicated team update")
buddyRuntime.State.team = { "Grow" }
buddyRuntime:BuddyStep(lowIndexSnapshot)
assert(buddyCalls[2][1] == "BuddyEquip" and buddyCalls[2][2] == "Reach",
    "A free buddy slot must equip the next objective-based companion")
buddyRuntime:IndexGrassStep(lowIndexSnapshot)
assert(buddyCalls[3][1] == "Grass" and buddyCalls[3][2] == "Lawn",
    "Low-rarity index mode must select the lowest-luck grass")
buddyRuntime:IndexGrassStep(lowIndexSnapshot)
assert(#buddyCalls == 3, "Grass selection must wait for replicated confirmation")
buddyRuntime:BuddyStep({ IndexSlot = 2, EggId = "Meadow" })
assert(buddyObjective == "LowIndex", "An active low-rarity hatch must exclude removable luck buddies")
buddyRuntime:BuddyStep({ IndexSlot = 3, ReadyEggId = 12 })
assert(buddyObjective == "Hatch", "A ready higher-rarity hatch should use hatch/luck buddies")
buddyRuntime:BuddyStep({ EggId = "Meadow", Tasks = { water = 0 } })
assert(buddyObjective == "CareWater", "Watering an egg should favor care-speed buddies")
local hatchCalls = 0
local hatchRuntime = Runtime.new({
    LocalPlayer = { GetAttributes = function() return {} end },
    Config = { Buddies = {}, Grasses = {} },
    Flags = { Get = function(_, name)
        return if name == "MowEggIndexFarm" or name == "MowEggAutoBuddyOptimizer" then true else nil
    end },
    Policy = { EggStep = function() return { Action = "Hatch", EggId = 99 } end,
        SelectBuddyTeam = function() return { "Grow" } end,
        SelectIndexGrass = function() return "Lawn" end },
    Remotes = { FireAction = function(_, actionName)
        if actionName == "Hatch" then hatchCalls += 1 end
        return { Success = true }
    end },
})
hatchRuntime.State = { team = { "Lucky" }, sel = "Star", grass = { Lawn = true } }
local readyIndex = { ReadyEggId = 99, IndexSlot = 2, SelectedEgg = "Meadow", PenCount = 1,
    Carry = nil, EggId = nil, Clippings = 0 }
hatchRuntime:EggStep(readyIndex)
assert(hatchCalls == 0, "Low-rarity hatch must wait for luck buddy and grass changes to replicate")
hatchRuntime.State.team = { "Grow" }
hatchRuntime.State.sel = "Lawn"
hatchRuntime:EggStep(readyIndex)
assert(hatchCalls == 1, "Prepared low-rarity hatch should resume immediately")
local optimizerTick = 0
local optimizerRuntime = Runtime.new({
    Clock = function() return optimizerTick end,
    LocalPlayer = { GetAttributes = function() return {} end },
    Config = { Buddies = {} },
    Flags = { Get = function(_, name) return if name == "MowEggAutoBuddyOptimizer" then true else nil end },
    Policy = { SelectBuddyTeam = function() return { "Grow" } end },
})
optimizerRuntime.State = { team = { "Lucky" } }
assert(not optimizerRuntime:HatchPrepared({ ReadyEggId = 99 }),
    "A hatch should first wait for the requested buddy team")
optimizerTick = 12
assert(optimizerRuntime:HatchPrepared({ ReadyEggId = 99 }),
    "An unacknowledged buddy change must not block hatching forever")
local repeatedHatches = 0
local hatchRetryRuntime = Runtime.new({
    LocalPlayer = { GetAttribute = function() return nil end },
    Config = { EggById = { Meadow = { id = "Meadow", price = 0 } } },
    Policy = require("../policy"),
    Flags = { Get = function(_, name) return if name == "MowEggAutoEgg" then true else nil end },
    Remotes = { FireAction = function(_, name)
        if name == "Hatch" then repeatedHatches += 1 end
        return { Success = true }
    end },
})
local unconfirmedHatch = { ReadyEggId = 99, PenCount = 1, PenCapacity = 6, Cash = 100,
    SelectedEgg = "Meadow" }
hatchRetryRuntime:EggStep(unconfirmedHatch)
hatchRetryRuntime.Pending.Hatch.At = os.clock() - 6
hatchRetryRuntime:EggStep(unconfirmedHatch)
assert(repeatedHatches == 2, "An unconfirmed hatch must retry instead of blocking the egg cycle forever")
local promptTick = 0
local promptCalls = 0
local promptRoutes = 0
local feedPrompt = { Parent = true, Enabled = true }
local promptPoint = { CFrame = "incubator", Position = 0,
    FindFirstChild = function(_, name) return if name == "FeedPrompt" then feedPrompt else nil end }
local promptModel = { FindFirstChild = function(_, name)
    return if name == "Incubator1" then { FindFirstChild = function(_, childName)
        return if childName == "Point" then promptPoint else nil
    end } else nil
end }
local promptRuntime = Runtime.new({
    Clock = function() return promptTick end,
    LocalPlayer = { Character = nil },
    Flags = { Get = function(_, name) return if name == "MowEggMovement" then "Remote Only" else nil end },
    Remotes = { TriggerPrompt = function() promptCalls += 1; return { Success = true } end },
})
promptRuntime.Running = true
promptRuntime.IncubatorTarget = function() return "incubator" end
promptRuntime.ParkAtIncubator = function() return true end
promptRuntime.AtPosition = function(_, _, _, callback)
    promptRoutes += 1
    callback()
    return true
end
promptRuntime:IncubatorPrompt({ Model = promptModel }, "FeedPrompt", "Feed", "Meadow:0")
promptTick = 6
promptRuntime:IncubatorPrompt({ Model = promptModel }, "FeedPrompt", "Feed", "Meadow:0")
feedPrompt.Enabled = false
promptTick = 12
promptRuntime:IncubatorPrompt({ Model = promptModel }, "FeedPrompt", "Feed", "Meadow:0")
assert(promptRoutes == 2, "A disabled feed prompt must not trigger repeated movement")
assert(promptCalls == 2, "An unconfirmed feed prompt must retry without requiring a rejoin")
local claimed = false
local questRuntime = Runtime.new({
    LocalPlayer = { GetAttribute = function(_, name) return if name == "Quests" then "ready" else nil end },
    Config = {},
    HttpService = { JSONDecode = function() return { { id = "Mow", n = 3, goal = 3, r = 1 } } end },
    Flags = { Get = function(_, name) return name == "MowEggAutoQuests" end },
    Policy = { SelectQuest = function() return nil end },
    Remotes = { FireAction = function(_, name, index)
        if name == "Quest" and index == 1 then claimed = true end
        return { Success = true }
    end },
})
questRuntime:QuestStep({ Now = 0 })
assert(claimed, "Auto Quests must claim completed quests to obtain new ones")
local excludedKind = false
local combinedRuntime = Runtime.new({
    LocalPlayer = { GetAttribute = function(_, name) return if name == "Quests" then "quest-json" else nil end },
    HttpService = { JSONDecode = function() return { { id = "Kind", n = 0, goal = 1, r = 2 } } end },
    Flags = { Get = function(_, name) return name == "MowEggAutoQuests" or name == "MowEggIndexFarm" end },
    Config = {},
    Policy = { SelectQuest = function(_, _, _, options)
        excludedKind = options.ExcludeGrassKind == true
        return nil
    end },
})
combinedRuntime:QuestStep({ IndexSlot = 2, Now = 0 })
assert(excludedKind, "Quest routing must avoid incompatible grass changes during low-luck index farming")
local questConfig = { Eggs = { { id = "Meadow", price = 0, need = 10, tasks = {} },
    { id = "Jade", price = 200, need = 20, tasks = {} } }, EggById = {},
    QuestRewards = { { kind = "Cash" }, { kind = "Skip" } } }
questConfig.EggById.Meadow = questConfig.Eggs[1]
questConfig.EggById.Jade = questConfig.Eggs[2]
local questFlags = { Get = function(_, name) return if name == "MowEggAutoQuests" then true else nil end }
local spendProgress = 0
local spendOrders = {}
local spendRuntime = Runtime.new({
    LocalPlayer = { GetAttribute = function(_, name)
        return if name == "Quests" then "quest-json" else nil
    end },
    Config = questConfig,
    Policy = require("../policy"),
    HttpService = { JSONDecode = function() return { { id = "Spend", n = spendProgress, goal = 1000, r = 2 },
        { id = "Mow", n = 0, goal = 10, r = 1 } } end },
    Flags = questFlags,
    Remotes = { FireAction = function(_, actionName, amount)
        if actionName == "BuddyBox" then table.insert(spendOrders, amount) end
        return { Success = true }
    end },
})
spendRuntime.State = { boxes = { 100, 190, 280, 370, 460 } }
local fullPen = { PenCount = 6, PenCapacity = 6, Cash = 1000, SelectedEgg = "Meadow", Now = 0 }
spendRuntime:QuestStep(fullPen)
assert(spendRuntime.QuestFocus and spendRuntime.QuestFocus.id == "Spend" and spendOrders[1] == 5,
    "A full pen must not block a five-buddy-box Spend purchase")
spendRuntime:QuestStep(fullPen)
assert(#spendOrders == 1, "A Spend purchase must wait for quest progress before repeating")
spendRuntime.Pending.SpendBox.At = os.clock() - 11
spendRuntime:QuestStep(fullPen)
assert(#spendOrders == 2, "A lost buddy-box request must be retried after a bounded wait")
spendProgress = 200
spendRuntime:QuestStep(fullPen)
assert(#spendOrders == 3 and spendOrders[3] == 5,
    "Replicated Spend progress must allow the next five-box purchase")
fullPen.Cash = 50
spendRuntime:QuestStep(fullPen)
assert(spendRuntime.QuestFocus and spendRuntime.QuestFocus.id == "Mow" and #spendOrders == 3,
    "Unaffordable buddy boxes must not keep an impossible Spend quest focused")
local spendNeedsFarm = false
local spendFarmRuntime = Runtime.new({
    Config = {},
    Flags = questFlags,
    Policy = { NeedsFarm = function(_, _, flags)
        spendNeedsFarm = flags.AutoQuests == true
        return false
    end },
})
spendFarmRuntime.QuestFocus = { id = "Spend" }
spendFarmRuntime:FarmStep({ Model = { FindFirstChild = function()
    return { GetChildren = function() return {} end }
end }, Now = 0 })
assert(not spendNeedsFarm, "A buddy-box Spend quest must not force grass farming for egg purchases")

local tickOrder = {}
local priorityRuntime = Runtime.new({})
priorityRuntime.Running = true
priorityRuntime.BindState = function() end
priorityRuntime.GetSnapshot = function() return {} end
priorityRuntime.AfkStep = function() end
priorityRuntime.QuestStep = function() end
priorityRuntime.IndexGrassStep = function() end
priorityRuntime.BuddyStep = function() end
priorityRuntime.EggStep = function() table.insert(tickOrder, "Egg") end
priorityRuntime.FarmStep = function() table.insert(tickOrder, "Farm") end
priorityRuntime.PetStep = function() end
priorityRuntime.ClaimIndexSets = function() end
priorityRuntime.ClaimMedals = function() end
priorityRuntime.BuyStep = function() end
priorityRuntime.RebirthStep = function() end
priorityRuntime:Tick()
assert(tickOrder[1] == "Egg" and tickOrder[2] == "Farm",
    "An incubator care action must get the tool cycle before continuous field farming")
table.clear(tickOrder)
priorityRuntime.EggStep = function(self) table.insert(tickOrder, "Egg"); self.CareActive = true end
priorityRuntime:Tick()
assert(#tickOrder == 1 and tickOrder[1] == "Egg",
    "Field automation must not steal the tool cycle while incubator care is active")

local stateRemote = nil
local stateConnected = false
local stateRoot = { FindFirstChild = function(_, name) return if name == "State" then stateRemote else action end }
local lateRemotes = Remotes.new(nil, nil, function() return stateRoot end)
assert(lateRemotes:ConnectState(function() end) == nil, "Missing State may occur at startup")
stateRemote = { Parent = true, OnClientEvent = { Connect = function(_, _callback)
    stateConnected = true
    return { Disconnect = function() end }
end } }
local stateRuntime = Runtime.new({ Remotes = lateRemotes })
stateRuntime:BindState()
assert(stateConnected and #stateRuntime.Connections == 1,
    "A late State remote must be bound after replication")

local routedRoot = { CFrame = "original", Parent = true }
local routed = false
local routeRuntime = Runtime.new({
    LocalPlayer = { Character = { FindFirstChild = function() return routedRoot end } },
    Flags = { Get = function() return "Plot Hop" end },
    Wait = function() end,
})
routeRuntime.Running = true
routeRuntime:AtPosition("destination", true, function()
    routed = true
    routeRuntime.Running = false
end)
assert(routed, "Plot-hop callback must execute")
assert(routedRoot.CFrame == "original", "Stopping during a plot hop must restore the player's position")
local stoppedRoot = { CFrame = "original", Parent = true }
local stopRuntime
stopRuntime = Runtime.new({
    LocalPlayer = { Character = { FindFirstChild = function() return stoppedRoot end } },
    Flags = { Get = function() return "Plot Hop" end },
    Remotes = { FireAction = function() return { Success = true } end },
    Wait = function()
        stopRuntime:Stop()
    end,
})
stopRuntime.Running = true
local stopAction = false
stopRuntime:AtPosition("destination", true, function() stopAction = true end)
assert(not stopAction and stoppedRoot.CFrame == "original",
    "Stop during a hop must cancel the pending action and restore position")
local routedAfterStop = false
local equipRuntime = Runtime.new({
    LocalPlayer = { Character = nil },
    Remotes = { FireAction = function() return { Success = true } end },
})
equipRuntime.EquipTool = function(self)
    self:Stop()
    return true
end
equipRuntime.AtPosition = function() routedAfterStop = true; return true end
equipRuntime:UseTool("Mow", "Mow", "tile-1", nil)
assert(not routedAfterStop, "Stopping during tool equip must cancel the pending use action")

local careTick = 0
local careUses = 0
local careRuntime = Runtime.new({
    Clock = function() return careTick end,
    LocalPlayer = { GetAttribute = function(_, name) return if name == "Buff_swing" then 1 else nil end },
    Policy = require("../policy"),
})
careRuntime.UseTool = function() careUses += 1; return true end
careRuntime:CareUse("Water", "care-water", "Egg:0", "owner-incubator")
careTick = 0.2
careRuntime:CareUse("Water", "care-water", "Egg:1", "owner-incubator")
assert(careUses == 1, "A changed care counter must not resend before the tool's normal buffed cycle")
careTick = 0.4
careRuntime:CareUse("Water", "care-water", "Egg:1", "owner-incubator")
assert(careUses == 2, "A new care action should fire as soon as the observed tool cycle permits")
careTick = 0.8
careRuntime:CareUse("Water", "care-water", "Egg:1", nil)
assert(careUses == 3, "Care at the incubator must continue at the tool cadence even if progress is delayed")
careRuntime.CareActive = true
assert(careRuntime:TickInterval() < 0.23, "Care polling must be fast enough to use a fully buffed scythe cycle")

local repeatClock = 0
local repeatUses = 0
local repeatRuntime = Runtime.new({
    Clock = function() return repeatClock end,
    LocalPlayer = { GetAttribute = function() return 0 end },
    Policy = require("../policy"),
})
repeatRuntime.Running = true
repeatRuntime.EquipTool = function() return true end
repeatRuntime.AtPosition = function(_, target, hop, callback)
    assert(target == nil and not hop, "Parked care must never start a one-off plot hop")
    callback()
    return true
end
repeatRuntime.TryAction = function(self, key, signature)
    repeatUses += 1
    self:MarkAttempt(key, signature, repeatClock)
    return true
end
assert(repeatRuntime:CareUse("Water", "Carewater", "Egg:1", nil))
repeatRuntime.Fallback.Carewater = "Egg:1"
repeatClock = 0.79
assert(not repeatRuntime:CareUse("Water", "Carewater", "Egg:1", nil))
repeatClock = 0.8
assert(repeatRuntime:CareUse("Water", "Carewater", "Egg:1", nil) and repeatUses == 2,
    "An unchanged care counter must allow the next natural water use, not wait five seconds")

local parkedDistance = 20
local parkingWaits = 0
local parkedRoot = { CFrame = "start", Position = setmetatable({}, {
    __sub = function() return { Magnitude = parkedDistance } end,
}), Parent = true }
local parkingRuntime = Runtime.new({
    LocalPlayer = { Character = { FindFirstChild = function() return parkedRoot end } },
    Flags = { Get = function(_, name) return if name == "MowEggMovement" then "Auto" else nil end,
        Set = function() end },
    Wait = function() parkingWaits += 1; parkedDistance = 6 end,
    Remotes = { FireAction = function() return { Success = true } end },
})
parkingRuntime.Running = true
assert(parkingRuntime:ParkAtIncubator("field-facing-incubator", "point")
    and parkedRoot.CFrame == "field-facing-incubator", "Care must move to the incubator once")
assert(parkingRuntime:ParkAtIncubator("field-facing-incubator", "point") and parkingWaits == 1,
    "Repeated care hits must stay beside the incubator without another teleport")
parkingRuntime:Stop()
assert(parkedRoot.CFrame == "field-facing-incubator", "Stopping care must not teleport back to the plot center")

local stepRuntime = Runtime.new({ LocalPlayer = { GetAttribute = function() return nil end } })
local stepPoint = { Position = "point" }
local stepModel = { FindFirstChild = function(_, name)
    return if name == "Incubator1" then { FindFirstChild = function() return stepPoint end } else nil
end }
local careTrace = {}
stepRuntime.IncubatorTarget = function() return "field-facing-incubator" end
stepRuntime.ParkAtIncubator = function(_, target)
    table.insert(careTrace, target)
    return true
end
stepRuntime.CareUse = function(_, kind, _, signature, target)
    table.insert(careTrace, kind .. ":" .. signature .. ":" .. tostring(target))
    return true
end
stepRuntime:CareStep({ Model = stepModel, Tasks = { crack = 2 }, EggId = "Meadow" }, "crack")
assert(careTrace[1] == "field-facing-incubator" and careTrace[2] == "Mow:Meadow:2:nil",
    "CareStep must park first, then use the tool without a proximity fallback route")

local feedPrompt = { Parent = true, Enabled = true, MaxActivationDistance = 50 }
local feedPoint = { Position = "point", CFrame = "point",
    FindFirstChild = function(_, name) return if name == "FeedPrompt" then feedPrompt else nil end }
local feedModel = { FindFirstChild = function(_, name)
    return if name == "Incubator1" then { FindFirstChild = function() return feedPoint end } else nil
end }
local promptTrace = {}
local promptRuntime = Runtime.new({
    Clock = function() return 1 end,
    Flags = { Get = function(_, name) return if name == "MowEggMovement" then "Auto" else nil end },
    LocalPlayer = { Character = nil },
    Environment = {},
    Remotes = { TriggerPrompt = function() table.insert(promptTrace, "feed"); return { Success = true } end },
})
promptRuntime.Running = true
promptRuntime.IncubatorTarget = function() return "field-facing-incubator" end
promptRuntime.ParkAtIncubator = function(_, target)
    table.insert(promptTrace, target)
    return true
end
promptRuntime.AtPosition = function(_, target, _, callback)
    assert(target == nil, "Feeding from the parked position must not start another hop")
    callback()
    return true
end
promptRuntime:IncubatorPrompt({ Model = feedModel }, "FeedPrompt", "Feed", "Meadow:1")
assert(promptTrace[1] == "field-facing-incubator" and promptTrace[2] == "feed",
    "Feeding must park once, then activate the incubator prompt in place")

local afkTrueCount = 0
local afkEnabled = false
local afkRuntime = Runtime.new({
    LocalPlayer = { GetAttribute = function(_, name) return if name == "Afk" then false else nil end },
    Flags = { Get = function(_, name) return name == "MowEggForceAfk" end },
    Afk = { SetEnabled = function(_, enabled) afkEnabled = enabled end },
    Remotes = { FireAction = function(_, name, value)
        if name == "Afk" and value == true then afkTrueCount += 1 end
        return { Success = true }
    end },
})
afkRuntime:AfkStep()
assert(afkEnabled and afkTrueCount == 1, "Replicated Afk false must reassert Afk true and enable the guard")

local tick = 0
local uses = {}
local smartRuntime = Runtime.new({
    Clock = function() return tick end,
    LocalPlayer = { Character = nil },
    Flags = { Get = function(_, name) return if name == "MowEggMovement" then "Auto" else nil end },
})
smartRuntime.Running = true
smartRuntime.EquipTool = function() return true end
smartRuntime.AtPosition = function(_, _, hop, callback)
    table.insert(uses, hop)
    callback()
    return true
end
smartRuntime.TryAction = function(self, key, signature)
    self:MarkAttempt(key, signature, tick)
    return true
end
smartRuntime:UseTool("Mow", "Mow", "tile-1", "owner-tile")
assert(#uses == 1 and not uses[1], "First tool action must run without a plot hop")
tick = 2
smartRuntime:UseTool("Mow", "Mow", "tile-1", "owner-tile")
assert(#uses == 1, "Unconfirmed tool use must wait for replicated progress")
tick = 3.1
smartRuntime:UseTool("Mow", "Mow", "tile-1", "owner-tile")
assert(#uses == 2 and uses[2], "Unchanged state should allow one hop after three seconds")
tick = 10
smartRuntime:UseTool("Mow", "Mow", "tile-1", "owner-tile")
assert(#uses == 2, "Same state must not cause repeated hops")
smartRuntime:UseTool("Mow", "Mow", "tile-2", "owner-tile")
assert(#uses == 3 and not uses[3], "Confirmed field progress starts the next action remotely")
local fieldTick = 0
local stalledRuntime = Runtime.new({
    Clock = function() return fieldTick end,
    Policy = require("../policy"),
})
local firstEmptyTile = { Name = "First" }
local secondEmptyTile = { Name = "Second" }
local emptyField = { { Instance = firstEmptyTile, Open = true }, { Instance = secondEmptyTile, Open = true } }
assert(type(stalledRuntime.SelectFarmAction) == "function", "Farm selection must handle stalled tiles")
local firstPlant = stalledRuntime:SelectFarmAction(emptyField, 0, { AutoPlant = true })
stalledRuntime:MarkAttempt("Sow", firstPlant.Signature, fieldTick)
stalledRuntime.Fallback.Sow = firstPlant.Signature
fieldTick = 3.1
local nextPlant = stalledRuntime:SelectFarmAction(emptyField, 0, { AutoPlant = true })
assert(nextPlant and nextPlant.Tile.Instance == secondEmptyTile,
    "A failed seed fallback must advance to another empty tile instead of stopping")
fieldTick = 13.2
local retryPlant = stalledRuntime:SelectFarmAction(emptyField, 0, { AutoPlant = true })
assert(retryPlant and retryPlant.Tile.Instance == firstEmptyTile
    and stalledRuntime:RouteDecision("Sow", retryPlant.Signature, "owner-tile") == false,
    "A stalled tile must become retryable without rejoining after its backoff")
local eggTick = 0
local eggRetry = Runtime.new({ Clock = function() return eggTick end })
for _, key in { "Place" } do
    eggRetry:MarkAttempt(key, "unchanged", 0)
    eggRetry.Fallback[key] = "unchanged"
    eggTick = 4.9
    assert(eggRetry:RouteDecision(key, "unchanged", "owner-egg") == nil,
        "An unconfirmed egg action must wait before another proximity fallback")
    eggTick = 5.1
    assert(eggRetry:RouteDecision(key, "unchanged", "owner-egg") == true,
        "An unconfirmed egg action must retry near the egg without rejoining")
end
local toolTick = 0
local toolUses = {}
local toolBuff = 0
local toolRuntime = Runtime.new({
    Clock = function() return toolTick end,
    LocalPlayer = { Character = nil, GetAttribute = function() return toolBuff end },
    Policy = require("../policy"),
    Flags = { Get = function() return nil end },
})
toolRuntime.Running = true
toolRuntime.EquipTool = function() return true end
toolRuntime.AtPosition = function(_, _, _, callback) callback(); return true end
toolRuntime.TryAction = function(_, _, signature)
    table.insert(toolUses, signature)
    return true
end
assert(toolRuntime:UseTool("Sow", "Sow", "empty-1", nil), "First seed use must fire")
assert(not toolRuntime:UseTool("Water", "Carewater", "egg-1", nil),
    "Care must not replace the seed tool in the same tick")
toolTick = 0.18
assert(not toolRuntime:UseTool("Sow", "Sow", "empty-2", nil),
    "New empty tiles must not bypass the seed tool's normal cycle")
toolTick = 0.5
assert(toolRuntime:UseTool("Sow", "Sow", "empty-2", nil) and #toolUses == 2,
    "The next seed use must resume at the earliest normal cycle")
toolRuntime.LastToolUseAt = nil
toolBuff = 1
toolTick = 1
assert(toolRuntime:UseTool("Mow", "Carecrack", "egg-1", nil))
toolTick = 1.24
assert(toolRuntime:UseTool("Mow", "Carecrack", "egg-2", nil),
    "The field guard must preserve the faster natural cycle from tool-speed buddies")

local disconnected = false
runtime.Connections = { { Disconnect = function() disconnected = true end } }
runtime.Running = true
runtime:Destroy()
assert(not runtime.Running and disconnected, "Destroy must stop loops and disconnect subscriptions")
print("PASS grass egg runtime boundary")
