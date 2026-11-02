--!strict

-- Pure inventory rules; no UI, executor APIs, or network access.
local Policy = {}

Policy.Rarities = { "R", "SR", "SSR", "HR", "LSR", "UR", "SGR", "ZR", "SC", "◇ZR" }
Policy.SellValues = { R = 5, SR = 10, SSR = 20, HR = 35, LSR = 60, UR = 100, SGR = 175, ZR = 300, SC = 450, ["◇ZR"] = 700 }

function Policy.Normalize(raw: any): any
    raw = if type(raw) == "table" then raw else {}
    local normalized: any = { Cards = {}, Favorites = {}, Raw = raw }
    for id, count in (if type(raw.cards) == "table" then raw.cards else {}) do
        local numberId = tonumber(id)
        local numberCount = tonumber(count)
        if numberId and numberId > 0 and numberId % 1 == 0
            and numberCount and numberCount == numberCount and numberCount < math.huge
            and numberCount > 0
        then
            normalized.Cards[tostring(numberId)] = math.floor(numberCount)
        end
    end
    for id, value in (if type(raw.favorites) == "table" then raw.favorites else {}) do
        if value == true then
            normalized.Favorites[tostring(id)] = true
        end
    end
    local coins = tonumber(raw.coins or raw.Coins)
    normalized.Coins = if coins and coins == coins and math.abs(coins) < math.huge then coins else nil
    return normalized
end

function Policy.Set(values: any): {[string]: boolean}
    local result = {}
    if type(values) == "string" then
        for value in string.gmatch(values, "[^,%s;]+") do
            result[value] = true
        end
    elseif type(values) == "table" then
        for key, value in values do
            if type(key) == "string" and value == true then
                result[key] = true
            elseif type(value) == "string" or type(value) == "number" then
                result[tostring(value)] = true
            end
        end
    end
    return result
end

function Policy.PlanSales(snapshot: any, catalog: any, options: any): {any}
    local selected = Policy.Set(options.Rarities)
    local protected = Policy.Set(options.Protected)
    local keep = math.max(0, math.floor(tonumber(options.Keep) or 1))
    local sales = {}
    for id, count in snapshot.Cards do
        local info = catalog[tonumber(id)]
        if not info or not selected[info.Rarity]
            or protected[id]
            or (options.ProtectFavorites ~= false and snapshot.Favorites[id])
        then
            continue
        end
        local disposable = count - keep
        if disposable > 0 then
            table.insert(sales, { Id = tonumber(id), Count = disposable, Info = info })
        end
    end
    table.sort(sales, function(a, b) return a.Id < b.Id end)
    return sales
end

function Policy.CanStream(coins: number, packCost: number, reserve: number): boolean
    return coins >= 50 + math.max(0, packCost) + math.max(0, reserve)
end

function Policy.PickPack(snapshot: any, catalog: any, mode: string, selected: string): string
    if mode ~= "Most Missing" then
        return selected
    end
    local totals = { Moon02 = 0, Moon03 = 0 }
    local missing = { Moon02 = 0, Moon03 = 0 }
    for id, info in catalog do
        if totals[info.Series] ~= nil then
            totals[info.Series] += 1
            if not snapshot.Cards[tostring(id)] then
                missing[info.Series] += 1
            end
        end
    end
    local second = if selected == "Moon02" then "Moon03" else "Moon02"
    local selectedRatio = missing[selected] / math.max(1, totals[selected])
    local secondRatio = missing[second] / math.max(1, totals[second])
    return if secondRatio > selectedRatio then second else selected
end

function Policy.Diff(before: any, after: any): {[string]: number}
    local result = {}
    for id, count in before.Cards do
        local delta = (after.Cards[id] or 0) - count
        if delta ~= 0 then result[id] = delta end
    end
    for id, count in after.Cards do
        if before.Cards[id] == nil then result[id] = count end
    end
    return result
end

return Policy
