--!strict

local Policy = {}
local tileIds = setmetatable({}, { __mode = "k" })
local nextTileId = 0

local function FieldSignature(tile: any, count: number): string
    local instance = tile.Instance
    local identity = 0
    if instance then
        if not tileIds[instance] then
            nextTileId += 1
            tileIds[instance] = nextTileId
        end
        identity = tileIds[instance]
    end
    return table.concat({ tostring(identity), tostring(tile.Grass), tostring(tile.T0),
        tostring(tile.Dur), tostring(tile.Wet), tostring(count) }, ":")
end

local actionableQuests = {
    Mow = true, Sow = true, Water = true, Kind = true, Golden = true,
    Rainbow = true, Feed = true, Grow = true, Place = true, Hatch = true,
    Rare = true, Merge = true, Play = true, Spend = true, Earn = true,
    Spin = true,
}

function Policy.SelectQuest(quests: {any}?, config: any, _petIncome: number?, options: any?): (any?, number?)
    if type(quests) ~= "table" then return nil, nil end
    local bestQuest, bestIndex, bestScore = nil, nil, -math.huge
    for index, quest in quests do
        if type(quest) ~= "table" then continue end
        local movement = options and options.MovementQuests
            and (quest.id == "Visit" or quest.id == "Ride" or quest.id == "Boss"
                or (quest.id == "Run" and config.Treadmill and config.Treadmill.on))
        if (actionableQuests[quest.id] or movement) and not (options and options.ExcludeGrassKind and quest.id == "Kind")
            and not (options and options.SpendPossible == false and quest.id == "Spend")
            and type(quest.goal) == "number" and quest.goal > 0
            and (tonumber(quest.n) or 0) < quest.goal then
            local reward = config.QuestRewards and config.QuestRewards[quest.r]
            local remaining = math.max(0, quest.goal - (tonumber(quest.n) or 0))
            local score = (reward and reward.kind == "Skip" and 10 or 0)
                + (quest.goal - remaining) / quest.goal
            if score > bestScore then
                bestQuest, bestIndex, bestScore = quest, index, score
            end
        end
    end
    return bestQuest, bestIndex
end

function Policy.SelectSpendBox(boxes: {any}?, cash: number?): number?
    if type(boxes) ~= "table" then return nil end
    for count = 5, 1, -1 do
        local price = tonumber(boxes[count])
        if price and price >= 0 and price <= (tonumber(cash) or 0) then return count end
    end
    return nil
end

function Policy.IndexGrowth(slot: number?, configuredGrowth: number?): number
    if slot and slot <= 2 then return 1 end
    return math.clamp(tonumber(configuredGrowth) or 3, 1, 3)
end

function Policy.SelectIndexGrass(grasses: {any}?, owned: any): string?
    local bestId, bestLuck = nil, math.huge
    for _, grass in grasses or {} do
        if (grass.price == 0 or owned and owned[grass.id]) and type(grass.luck) == "number" then
            if grass.luck < bestLuck or (grass.luck == bestLuck and (bestId == nil or grass.id < bestId)) then
                bestId, bestLuck = grass.id, grass.luck
            end
        end
    end
    return bestId
end

function Policy.SelectBuddyTeam(state: any, buddyConfig: any, objective: string, attributes: any): {string}
    local weights = if objective == "LowIndex" then {
        hatch = 3, grow = 2, reach = 2, swing = 2, food = 1.5, cash = 1, gold = 1, water = 0.5,
    } elseif objective == "CareWater" then {
        swing = 6, water = 5, reach = 2,
    } elseif objective == "CareCrack" then {
        swing = 6, reach = 2,
    } elseif objective == "Hatch" then {
        luck = 3, hatch = 3, grow = 0.25, cash = 0.25, food = 0.1,
    } else {
        grow = 3, reach = 3, swing = 2.5, food = 2, gold = 1.5, cash = 1.5, water = 0.5, hatch = 0.1,
    }
    local ranked = {}
    local owned = state and state.buddies or {}
    for _, buddy in buddyConfig.list or {} do
        local buffs = buddy.buffs or {}
        local hasBuddy = if buddy.pass then attributes and attributes["Pass" .. buddy.pass] == true
            else (tonumber(owned[buddy.id]) or 0) > 0
        local blocked = buddyConfig.blocked and buddyConfig.blocked(buddy, attributes and attributes.NoPaidLuck)
        if hasBuddy and not blocked and not (objective == "LowIndex" and (buffs.luck or 0) > 0) then
            local score = 0
            for kind, weight in weights do score += (buffs[kind] or 0) * weight end
            if score > 0 then table.insert(ranked, { Id = buddy.id, Score = score }) end
        end
    end
    table.sort(ranked, function(left, right)
        return if left.Score == right.Score then left.Id < right.Id else left.Score > right.Score
    end)
    local team = {}
    for index = 1, math.min(tonumber(buddyConfig.Slots) or 3, #ranked) do
        table.insert(team, ranked[index].Id)
    end
    return team
end

function Policy.ToolInterval(kind: string, buffSwing: number?): number
    local base = if kind == "Water" then 0.8 elseif kind == "Sow" then 0.5 else 0.46
    return base / (1 + math.max(0, tonumber(buffSwing) or 0))
end

function Policy.CareInterval(kind: string, buffSwing: number?): number
    return Policy.ToolInterval(kind, buffSwing)
end

function Policy.SelectIndexEgg(state: any, config: any, preferredId: string?): (string?, number?)
    if type(state) ~= "table" or type(state.index) ~= "table" then return nil, nil end
    for _, egg in config.Eggs or {} do
        if (preferredId == nil or preferredId == "Auto" or egg.id == preferredId) and not egg.hidden then
            for _, slot in config.Slots(egg) do
                if not state.index[egg.id .. ":" .. slot] then
                    return egg.id, slot
                end
            end
        end
    end
    return nil, nil
end

function Policy.EggStep(snapshot: any, config: any, flags: any): any?
    if type(snapshot) ~= "table" then return nil end
    local penCount = tonumber(snapshot.PenCount) or 0
    local penCapacity = tonumber(snapshot.PenCapacity) or 6
    if snapshot.Carry and penCount < penCapacity then return { Action = "Place" } end
    if snapshot.ReadyEggId and flags.AutoHatch ~= false then
        return { Action = "Hatch", EggId = snapshot.ReadyEggId }
    end
    if snapshot.Carry then return nil end
    local eggId = snapshot.EggId
    if not eggId then
        if penCount >= penCapacity then return nil end
        if flags.IndexMode and not flags.SelectedEgg then return nil end
        local selected = flags.SelectedEgg or "Meadow"
        local egg = config.EggById[selected]
        if not egg or (tonumber(snapshot.Cash) or 0) < (egg.price or 0) then return nil end
        return { Action = "Buy", EggId = selected }
    end
    local egg = config.EggById[eggId]
    local base = config.EggById[snapshot.BaseId or eggId]
    if not egg or not base then return nil end
    local growth = Policy.IndexGrowth(flags.IndexSlot, flags.GrowthTarget)
    local targetFood = base.need * growth
    if (tonumber(snapshot.Food) or 0) < targetFood then
        return { Action = "Feed", TargetFood = targetFood }
    end
    local tasks = snapshot.Tasks or {}
    for _, taskName in { "crack", "water", "gold", "rain" } do
        local required = (egg.tasks or {})[taskName]
        if required and (tonumber(tasks[taskName]) or 0) < required then
            return { Action = "Care", Task = taskName, Remaining = required - (tonumber(tasks[taskName]) or 0) }
        end
    end
    if penCount >= penCapacity then return nil end
    return { Action = "Take" }
end

function Policy.MergeKeys(pets: {any}?, config: any): {string}
    local groups = {}
    for _, pet in pets or {} do
        local key = config.MergeKey(pet)
        if key then
            groups[key] = groups[key] or {}
            table.insert(groups[key], pet)
        end
    end
    local keys = {}
    for key, group in groups do
        if config.MergePick(group) then table.insert(keys, key) end
    end
    table.sort(keys)
    return keys
end

function Policy.ShouldRebirth(state: any, config: any, flags: any): boolean
    if not flags.AutoRebirth or type(state) ~= "table" then return false end
    local price = config.RebirthPrice(tonumber(state.rebirths) or 0)
    return (tonumber(state.cash) or 0) >= price + (tonumber(flags.RebirthReserve) or 0)
end

function Policy.NextField(fields: {any}, soil: number, cash: number): number?
    for index, field in fields do
        if field.tiles > soil then
            return if cash >= field.price then index else nil
        end
    end
    return nil
end

function Policy.NeedsFarm(snapshot: any, config: any, flags: any): boolean
    if flags.AutoFarm or flags.AutoQuests then return true end
    if not flags.AutoEgg and not flags.IndexFarm then return false end
    local eggId = snapshot.EggId
    if not eggId then return false end
    local egg = config.EggById[eggId]
    local base = config.EggById[snapshot.BaseId or eggId]
    if not egg or not base then return false end
    local growth = Policy.IndexGrowth(flags.IndexSlot, flags.GrowthTarget)
    local missingFood = math.max(0, base.need * growth - (tonumber(snapshot.Food) or 0))
    if (tonumber(snapshot.Clippings) or 0) < missingFood then return true end
    for _, taskName in { "gold", "rain" } do
        local needed = (egg.tasks or {})[taskName]
        if needed and (tonumber((snapshot.Tasks or {})[taskName]) or 0) < needed then return true end
    end
    return false
end

function Policy.SelectFieldAction(tiles: {any}, now: number, options: any): any?
    local ripe, empty, dry = {}, {}, {}
    for _, tile in tiles do
        if tile.Open then
            if not tile.Grass then
                table.insert(empty, tile)
            elseif type(tile.T0) == "number" and type(tile.Dur) == "number" and tile.T0 + tile.Dur <= now then
                table.insert(ripe, tile)
            elseif not tile.Wet then
                table.insert(dry, tile)
            end
        end
    end
    local function Pick(kind: string, candidates: {any}): any?
        for _, tile in candidates do
            local signature = FieldSignature(tile, #candidates)
            if not options.BlockedSignatures or not options.BlockedSignatures[signature] then
                return { Kind = kind, Tile = tile, Signature = signature }
            end
        end
        return nil
    end
    if options.Focus == "Water" and options.AutoWaterQuest then
        local action = Pick("Water", dry)
        if action then return action end
    end
    if options.Focus == "Sow" and options.AutoPlant then
        local action = Pick("Sow", empty)
        if action then return action end
    end
    if options.AutoMow then
        local action = Pick("Mow", ripe)
        if action then return action end
    end
    if options.AutoPlant then return Pick("Sow", empty) end
    return nil
end

return Policy
