--!strict

local Policy = require("../policy")

local config = {
    Eggs = {
        { id = "Meadow", price = 0, need = 30, tasks = {} },
        { id = "Jade", price = 200, need = 100, tasks = { crack = 2, gold = 1 } },
    },
    EggById = {},
    QuestRewards = { { kind = "Cash" }, { kind = "Skip" }, { kind = "Luck" } },
    MergeCount = 3,
    RebirthPrice = function(n) return 100 * (n + 1) end,
    Slots = function() return { 1, 2, 3 } end,
    MergeKey = function(pet) return pet.e .. ":" .. pet.r .. ":" .. (pet.m or 0) end,
    MergePick = function(pets) return if #pets >= 3 then { pets[1], pets[2], pets[3] } else nil end,
}
config.EggById.Meadow = config.Eggs[1]
config.EggById.Jade = config.Eggs[2]

local quest, index = Policy.SelectQuest({
    { id = "Mow", n = 2, goal = 10, r = 1 },
    { id = "Hatch", n = 1, goal = 2, r = 2 },
    { id = "Run", n = 0, goal = 600, r = 2 },
}, config, 100)
assert(index == 2 and quest.id == "Hatch", "Actionable egg-skip quest must take priority")

quest, index = Policy.SelectQuest({
    { id = "Mow", n = 9, goal = 10, r = 1 },
    { id = "Hatch", n = 0, goal = 4, r = 3 },
}, config, 100)
assert(index == 1, "Without a skip reward, choose the quest nearest completion")
assert(Policy.SelectQuest({}, config, 100) == nil, "Empty quest list must not invent a target")
local movementQuest = { { id = "Visit", n = 0, goal = 2, r = 2 } }
assert(Policy.SelectQuest(movementQuest, config, 100) == nil, "Movement quests must stay off unless selected")
assert(Policy.SelectQuest(movementQuest, config, 100, { MovementQuests = true }).id == "Visit",
    "Optional movement mode must allow cross-farm visit quests")
assert(Policy.SelectQuest({ false }, config, 100, { MovementQuests = true }) == nil,
    "Malformed quest entries must be ignored")
assert(Policy.SelectQuest({ { id = "Kind", n = 0, goal = 1, r = 2 },
    { id = "Mow", n = 0, goal = 2, r = 1 } }, config, 100, { ExcludeGrassKind = true }).id == "Mow",
    "Low-luck index farming must choose a compatible quest instead of switching grass away")
local spendQuests = { { id = "Spend", n = 0, goal = 200, r = 2 },
    { id = "Mow", n = 0, goal = 10, r = 1 } }
assert(Policy.SelectQuest(spendQuests, config, 100, { SpendPossible = false }).id == "Mow",
    "A full pen with no available purchase must not monopolize skip-quest focus")
assert(Policy.SelectQuest(spendQuests, config, 100, { SpendPossible = true }).id == "Spend",
    "An affordable buddy box can make Spend actionable")
assert(Policy.SelectQuest({ { id = "Spend", n = 200, goal = 200, r = 2 },
    { id = "Mow", n = 0, goal = 10, r = 1 } }, config, 100, { SpendPossible = true }).id == "Mow",
    "A completed Spend quest must be claimed, not keep buying buddy boxes")
assert(type(Policy.SelectSpendBox) == "function", "Spend quests must select a buddy-box purchase")
assert(Policy.SelectSpendBox({ 100, 190, 280, 370, 460 }, 500) == 5,
    "A Spend quest should open five boxes when affordable")
assert(Policy.SelectSpendBox({ 100, 190, 280, 370, 460 }, 300) == 3,
    "A Spend quest should choose the largest affordable box batch")
assert(Policy.SelectSpendBox({ 100, 190, 280, 370, 460 }, 50) == nil,
    "An unaffordable buddy box must not be requested")

local state = { index = { ["Meadow:1"] = true, ["Meadow:2"] = true } }
local eggId, slot = Policy.SelectIndexEgg(state, config, "Meadow")
assert(eggId == "Meadow" and slot == 3, "Index targeting must choose the missing slot of the selected egg")
state.index["Meadow:3"] = true
assert(Policy.SelectIndexEgg(state, config, "Meadow") == nil, "A completed selected egg must stop index farming")
assert(Policy.SelectIndexEgg(nil, config, "Meadow") == nil, "A missing state snapshot must not guess index progress")

local base = { EggId = "Meadow", BaseId = "Meadow", Food = 29, Tasks = {}, PenCount = 0, PenCapacity = 6, Cash = 1000 }
local step = Policy.EggStep(base, config, { GrowthTarget = 3 })
assert(step.Action == "Feed" and step.TargetFood == 90, "Normal farming must target 300% food")
assert(Policy.IndexGrowth(1, 3) == 1 and Policy.IndexGrowth(2, 3) == 1,
    "Common and uncommon index slots must use 100% growth to avoid bonus luck")
assert(Policy.IndexGrowth(3, 3) == 3, "Later index slots must preserve the configured growth target")
step = Policy.EggStep(base, config, { GrowthTarget = 3, IndexSlot = 2 })
assert(step.Action == "Feed" and step.TargetFood == 30,
    "Uncommon index farming must not feed to 300%")
base.ReadyEggId = 99
assert(Policy.EggStep(base, config, { GrowthTarget = 3, AutoHatch = false }).Action == "Feed",
    "A ready pen egg must not stall incubator work when Auto Hatch is off")
base.ReadyEggId = nil
step = Policy.EggStep(base, config, { GrowthTarget = 3, IndexSlot = 1 })
assert(step.Action == "Feed" and step.TargetFood == 30, "Common index targets must use 100% growth")
base.Food = 300
base.EggId = "Jade"
base.BaseId = "Jade"
base.Tasks = { crack = 1, gold = 0 }
step = Policy.EggStep(base, config, { GrowthTarget = 3 })
assert(step.Action == "Care" and step.Task == "crack", "Missing care tasks must block take")
base.Tasks = { crack = 2, gold = 1 }
assert(Policy.EggStep(base, config, { GrowthTarget = 3 }).Action == "Take", "Ready cared egg must be taken")
base.PenCount = 6
assert(Policy.EggStep(base, config, { GrowthTarget = 3 }) == nil, "A full pen must block taking another egg")
base.Food = 0
local fullPenFeed = Policy.EggStep(base, config, { GrowthTarget = 3 })
assert(fullPenFeed and fullPenFeed.Action == "Feed",
    "A full pen must not block feeding an egg already in the incubator")
base.Food = 300
base.EggId = nil
base.Carry = true
assert(Policy.EggStep(base, config, { GrowthTarget = 3 }) == nil, "A full pen must block placement")
base.PenCount = 5
assert(Policy.EggStep(base, config, { GrowthTarget = 3 }).Action == "Place", "A carried egg needs a pen slot")
base.ReadyEggId = 99
assert(Policy.EggStep(base, config, { GrowthTarget = 3 }).Action == "Place",
    "A carried egg must be placed before unrelated ready eggs are hatched")
base.PenCount = 6
assert(Policy.EggStep(base, config, { GrowthTarget = 3 }).Action == "Hatch",
    "A full pen must hatch a ready egg to make space for the carried one")
base.PenCount = 5
base.ReadyEggId = nil
base.Carry = nil
assert(Policy.EggStep(base, config, { GrowthTarget = 3 }).Action == "Buy", "An empty incubator should buy the selected egg")
assert(Policy.EggStep(base, config, { GrowthTarget = 3, IndexMode = true, SelectedEgg = nil }) == nil,
    "A completed index target must not fall back to buying Meadow eggs")

local fields = { { tiles = 12, price = 0 }, { tiles = 18, price = 400 }, { tiles = 24, price = 6000 } }
assert(Policy.NextField(fields, 12, 400) == 2, "Exact field price should unlock the next field")
assert(Policy.NextField(fields, 18, 5999) == nil, "An unaffordable field must not be clicked")
assert(Policy.NextField(fields, 24, 100000) == nil, "A maximum field must not be clicked")
local harvest = { EggId = "Jade", BaseId = "Jade", Food = 300, Clippings = 1000, Tasks = { crack = 2, gold = 0 } }
assert(Policy.NeedsFarm(harvest, config, { AutoEgg = true, GrowthTarget = 3 }),
    "A missing golden-grass task must keep farming after food is full")
harvest.Tasks.gold = 1
assert(not Policy.NeedsFarm(harvest, config, { AutoEgg = true, GrowthTarget = 3 }),
    "A completed egg must not force unnecessary farming")
harvest.Food = 0
harvest.Clippings = 0
assert(Policy.NeedsFarm(harvest, config, { AutoEgg = true, GrowthTarget = 3 }),
    "Insufficient clippings must resume farming")
local fieldTiles = {
    { Open = true, Grass = "Lawn", T0 = 0, Dur = 5, Wet = true },
    { Open = true, Grass = "Lawn", T0 = 9, Dur = 5, Wet = false },
    { Open = true },
}
assert(Policy.SelectFieldAction(fieldTiles, 10, { AutoMow = true, AutoPlant = true }).Kind == "Mow",
    "Ripe grass must be mowed before replanting")
assert(Policy.SelectFieldAction(fieldTiles, 10, { AutoMow = true, AutoPlant = true, Focus = "Sow" }).Kind == "Sow",
    "A Sow quest must plant an open tile even when another tile is ripe")
assert(Policy.SelectFieldAction(fieldTiles, 10, { AutoMow = true, AutoPlant = true, Focus = "Water", AutoWaterQuest = true }).Kind == "Water",
    "A dry growing tile must be watered for a water quest")
fieldTiles[1].Grass = nil
fieldTiles[2].Wet = true
assert(Policy.SelectFieldAction(fieldTiles, 10, { AutoPlant = true }).Kind == "Sow",
    "An empty open tile must trigger planting")
local firstTile = { Name = "TileA" }
local secondTile = { Name = "TileB" }
local firstRipe = Policy.SelectFieldAction({ { Instance = firstTile, Open = true, Grass = "Lawn", T0 = 0, Dur = 5 } },
    10, { AutoMow = true })
local secondRipe = Policy.SelectFieldAction({ { Instance = secondTile, Open = true, Grass = "Lawn", T0 = 0, Dur = 5 } },
    10, { AutoMow = true })
local regrown = Policy.SelectFieldAction({ { Instance = firstTile, Open = true, Grass = "Lawn", T0 = 1, Dur = 5 } },
    10, { AutoMow = true })
assert(firstRipe.Signature ~= secondRipe.Signature and firstRipe.Signature ~= regrown.Signature,
    "A new tile or growth epoch must reset the movement fallback state")
local emptyTiles = { { Instance = firstTile, Open = true }, { Instance = secondTile, Open = true } }
local firstEmpty = Policy.SelectFieldAction(emptyTiles, 10, { AutoPlant = true })
local nextEmpty = Policy.SelectFieldAction(emptyTiles, 10,
    { AutoPlant = true, BlockedSignatures = { [firstEmpty.Signature] = true } })
assert(nextEmpty and nextEmpty.Tile.Instance == secondTile,
    "A stalled empty tile must not block planting on another open tile")
assert(Policy.SelectIndexGrass({ { id = "Lawn", price = 0, luck = 0 },
    { id = "Clover", price = 500, luck = 0.1 }, { id = "Star", price = 600, luck = 0.75 } },
    { Clover = true, Star = true }) == "Lawn", "Low-rarity index must select the lowest-luck owned grass")

local buddyConfig = { Slots = 3, list = {
    { id = "Grow", buffs = { grow = 0.45 } }, { id = "Reach", buffs = { reach = 0.4 } },
    { id = "Cash", buffs = { cash = 0.5 } }, { id = "FastHatch", buffs = { hatch = 0.6 } },
    { id = "Lucky", buffs = { luck = 0.8 } }, { id = "NotOwned", buffs = { grow = 1 } },
    { id = "PaidLucky", pass = "PaidLucky", buffs = { luck = 1 } },
} }
local buddyState = { buddies = { Grow = 1, Reach = 1, Cash = 1, FastHatch = 1, Lucky = 1 } }
local farmTeam = Policy.SelectBuddyTeam(buddyState, buddyConfig, "Farm", {})
assert(#farmTeam == 3 and table.find(farmTeam, "Grow") and table.find(farmTeam, "Reach")
    and not table.find(farmTeam, "NotOwned"), "Farm team must favor growth and reach within owned slots")
local hatchTeam = Policy.SelectBuddyTeam(buddyState, buddyConfig, "Hatch", {})
assert(table.find(hatchTeam, "FastHatch") and table.find(hatchTeam, "Lucky"),
    "Hatch team must favor speed and luck")
local lowTeam = Policy.SelectBuddyTeam(buddyState, buddyConfig, "LowIndex", { PassPaidLucky = true })
assert(#lowTeam == 3 and not table.find(lowTeam, "Lucky") and not table.find(lowTeam, "PaidLucky"),
    "Low-rarity index team must remove all removable lucky buddies")
local careTeam = Policy.SelectBuddyTeam({ buddies = { Speed = 1, Water = 1, Luck = 1, Grow = 1, Cash = 1 } }, {
    Slots = 2, list = { { id = "Speed", buffs = { swing = 0.75 } },
        { id = "Water", buffs = { water = 0.6 } }, { id = "Luck", buffs = { luck = 1 } },
        { id = "Grow", buffs = { grow = 1.5 } }, { id = "Cash", buffs = { cash = 1.5 } } },
}, "CareWater", {})
assert(table.find(careTeam, "Speed") and table.find(careTeam, "Water") and not table.find(careTeam, "Luck"),
    "Water care must use tool-speed and water buddies instead of hatch luck")
assert(math.abs(Policy.CareInterval("Mow", 1) - 0.23) < 0.0001
    and math.abs(Policy.CareInterval("Water", 1) - 0.4) < 0.0001,
    "Care pacing must reflect the game's normal swing interval and speed buff")
assert(math.abs(Policy.ToolInterval("Sow", 0) - 0.5) < 0.0001,
    "Seed use must observe the game's normal plant cycle")

local keys = Policy.MergeKeys({
    { e = "Meadow", r = 1 }, { e = "Meadow", r = 1 }, { e = "Meadow", r = 1 },
    { e = "Jade", r = 2 },
}, config)
assert(#keys == 1 and keys[1] == "Meadow:1:0", "Only eligible three-of-a-kind pets should merge")

assert(not Policy.ShouldRebirth({ cash = 99, rebirths = 0 }, config, { AutoRebirth = true }), "Unaffordable rebirth must wait")
assert(Policy.ShouldRebirth({ cash = 100, rebirths = 0 }, config, { AutoRebirth = true }), "Exact rebirth cost should qualify")
assert(not Policy.ShouldRebirth({ cash = 100, rebirths = 0 }, config, { AutoRebirth = false }), "Disabled rebirth must not fire")
print("PASS grass egg policy")
