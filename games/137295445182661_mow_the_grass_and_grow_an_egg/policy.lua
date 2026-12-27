--!strict

local Policy = {}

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
        if (actionableQuests[quest.id] or movement) and type(quest.goal) == "number" and quest.goal > 0 then
            local reward = config.QuestRewards and config.QuestRewards[quest.r]
            local remaining = math.max(0, quest.goal - (tonumber(quest.n) or 0))
            local score = (reward and reward.kind == "Skip" and 10 or 0)
                + (quest.goal - remaining) / quest.goal
                + (remaining == 0 and 5 or 0)
            if score > bestScore then
                bestQuest, bestIndex, bestScore = quest, index, score
            end
        end
    end
    return bestQuest, bestIndex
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
    if snapshot.ReadyEggId and flags.AutoHatch ~= false then
        return { Action = "Hatch", EggId = snapshot.ReadyEggId }
    end
    local penCount = tonumber(snapshot.PenCount) or 0
    local penCapacity = tonumber(snapshot.PenCapacity) or 6
    if snapshot.Carry then
        return if penCount < penCapacity then { Action = "Place" } else nil
    end
    if penCount >= penCapacity then return nil end
    local eggId = snapshot.EggId
    if not eggId then
        if flags.IndexMode and not flags.SelectedEgg then return nil end
        local selected = flags.SelectedEgg or "Meadow"
        local egg = config.EggById[selected]
        if not egg or (tonumber(snapshot.Cash) or 0) < (egg.price or 0) then return nil end
        return { Action = "Buy", EggId = selected }
    end
    local egg = config.EggById[eggId]
    local base = config.EggById[snapshot.BaseId or eggId]
    if not egg or not base then return nil end
    local growth = math.clamp(tonumber(flags.GrowthTarget) or 3, 1, 3)
    if flags.IndexSlot == 1 then growth = 1 end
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
    local growth = if flags.IndexSlot == 1 then 1 else math.clamp(tonumber(flags.GrowthTarget) or 3, 1, 3)
    local missingFood = math.max(0, base.need * growth - (tonumber(snapshot.Food) or 0))
    if (tonumber(snapshot.Clippings) or 0) < missingFood then return true end
    for _, taskName in { "gold", "rain" } do
        local needed = (egg.tasks or {})[taskName]
        if needed and (tonumber((snapshot.Tasks or {})[taskName]) or 0) < needed then return true end
    end
    return false
end

function Policy.SelectFieldAction(tiles: {any}, now: number, options: any): any?
    local ripe, empty, dry = nil, nil, nil
    local ripeCount, emptyCount, dryCount = 0, 0, 0
    for _, tile in tiles do
        if tile.Open then
            if not tile.Grass then
                emptyCount += 1
                empty = empty or tile
            elseif type(tile.T0) == "number" and type(tile.Dur) == "number" and tile.T0 + tile.Dur <= now then
                ripeCount += 1
                ripe = ripe or tile
            elseif not tile.Wet then
                dryCount += 1
                dry = dry or tile
            end
        end
    end
    if options.Focus == "Water" and options.AutoWaterQuest and dry then
        return { Kind = "Water", Tile = dry, Signature = tostring(dryCount) }
    end
    if options.AutoMow and ripe then
        return { Kind = "Mow", Tile = ripe, Signature = tostring(ripeCount) }
    end
    if options.AutoPlant and empty then
        return { Kind = "Sow", Tile = empty, Signature = tostring(emptyCount) }
    end
    return nil
end

return Policy
