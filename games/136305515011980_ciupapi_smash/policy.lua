--!strict

local Policy = {}

function Policy.Set(values: any): {[string]: boolean}
    local result = {}
    for key, value in (if type(values) == "table" then values else {}) do
        if type(key) == "string" and value == true then result[key] = true
        elseif type(value) == "string" then result[value] = true end
    end
    return result
end

function Policy.SelectTarget(candidates: {any}, options: any): any?
    local kinds = Policy.Set(options.Kinds or { "Tree", "Rock", "Crystal" })
    local zones = if type(options.Zones) == "string" then { [options.Zones] = true } else Policy.Set(options.Zones)
    local allZones = options.Zones == nil or zones.All == true
    local best = nil
    for _, candidate in candidates do
        if candidate.Active ~= true or not kinds[candidate.Kind]
            or (options.Zone ~= nil and candidate.Zone ~= options.Zone)
            or (not allZones and not zones["Zone " .. tostring(candidate.Zone)]) then continue end
        if not best then best = candidate; continue end
        local golden = options.GoldenFirst == true
        if options.Mode == "Highest Zone" and candidate.Zone ~= best.Zone then
            if candidate.Zone > best.Zone then best = candidate end
        elseif golden and (candidate.Golden == true) ~= (best.Golden == true) then
            if candidate.Golden then best = candidate end
        elseif candidate.Distance < best.Distance then
            best = candidate
        end
    end
    return best
end

function Policy.SelectUpgrade(state: any, selected: any, reserve: number): any?
    if type(state) ~= "table" or type(state.ups) ~= "table" then return nil end
    local keys = Policy.Set(selected)
    local available = math.max(0, (tonumber(state.wood) or 0) - math.max(0, reserve))
    local best = nil
    for _, upgrade in state.ups do
        local cost = tonumber(upgrade.cost)
        if keys[upgrade.key] and cost and cost >= 0 and cost <= available
            and (tonumber(upgrade.level) or 0) < (tonumber(upgrade.max) or math.huge)
            and (not best or cost < best.cost)
        then best = upgrade end
    end
    return best
end

function Policy.CanRebirth(state: any, reserve: number): boolean
    return type(state) == "table" and tonumber(state.wood) ~= nil
        and tonumber(state.rbCost) ~= nil and state.rbCost > 0
        and state.wood >= state.rbCost + math.max(0, reserve)
end

return Policy
