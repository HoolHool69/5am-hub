--!strict

local Policy = require("../policy")
assert(type(Policy.SelectTarget) == "function", "Resource targeting is not implemented")
local candidates = {
    { Id = "near", Kind = "Tree", Zone = 0, Distance = 2, Active = true },
    { Id = "best", Kind = "Crystal", Zone = 8, Distance = 400, Active = true },
    { Id = "dead", Kind = "Tree", Zone = 9, Distance = 1, Active = false },
    { Id = "gold", Kind = "Tree", Zone = 1, Distance = 100, Active = true, Golden = true },
}
assert(Policy.SelectTarget(candidates, { Mode = "Nearest", Kinds = { "Tree", "Crystal" } }).Id == "near", "Nearest mode must use distance")
assert(Policy.SelectTarget(candidates, { Mode = "Highest Zone", Kinds = { "Tree", "Crystal" } }).Id == "best", "Highest zone must ignore dead targets")
assert(Policy.SelectTarget(candidates, { Mode = "Highest Zone", GoldenFirst = true, Kinds = { "Tree", "Crystal" } }).Id == "best", "A lower golden tree must never override the highest available zone")
assert(Policy.SelectTarget(candidates, { Mode = "Highest Zone", Zones = { "Zone 0", "Zone 1" } }).Id == "gold", "Only selected zones may be farmed")
assert(Policy.SelectTarget(candidates, { Mode = "Highest Zone", Zones = { ["Zone 0"] = true } }).Id == "near", "Persisted zone maps must work")
assert(Policy.SelectTarget(candidates, { Mode = "Highest Zone", Zones = {} }) == nil, "An empty zone selection must pause farming")
assert(Policy.SelectTarget(candidates, { Mode = "Highest Zone", Zones = { "All" } }).Id == "best", "All must include every currently available zone")
assert(Policy.SelectTarget(candidates, { Mode = "Highest Zone", Zones = "Zone 0" }).Id == "near", "Legacy single-zone selections must still work")
local growing = {
    { Id = "lower-near", Kind = "Tree", Zone = 3, Distance = 5, Active = true },
    { Id = "higher-far", Kind = "Tree", Zone = 7, Distance = 300, Active = true },
    { Id = "higher-near", Kind = "Tree", Zone = 7, Distance = 20, Active = true },
}
local options = { Mode = "Highest Zone", Zones = { "Zone 3", "Zone 7" } }
assert(Policy.SelectTarget(growing, options).Id == "higher-near", "Choose the nearest target inside the highest selected zone")
growing[2].Active = false
growing[3].Active = false
assert(Policy.SelectTarget(growing, options).Id == "lower-near", "An exhausted zone must fall back to another selected nonempty zone")
growing[2].Active = true
assert(Policy.SelectTarget(growing, options).Id == "higher-far", "Respawned higher-zone targets must immediately regain priority")
assert(Policy.SelectTarget(candidates, { Zone = 8, Kinds = { "Tree" } }) == nil, "Both zone and resource filters must apply")
assert(Policy.SelectTarget(candidates, { Zone = 0, Kinds = { Tree = true } }).Id == "near", "Persisted multiselect maps must work")
local state = { wood = 100, rbCost = 150, ups = {
    { key = "value", level = 1, max = 10, cost = 80 },
    { key = "swing", level = 2, max = 10, cost = 40 },
    { key = "move", level = 10, max = 10, cost = 1 },
} }
assert(Policy.SelectUpgrade(state, { "value", "swing", "move" }, 60).key == "swing", "Budget must retain the reserve and ignore maxed upgrades")
assert(Policy.SelectUpgrade(state, { "value" }, 21) == nil, "Unaffordable upgrades must not be bought")
assert(not Policy.CanRebirth(state, 0), "Insufficient wood must block rebirth")
state.wood = 150
assert(Policy.CanRebirth(state, 0), "Exact rebirth cost must work")
assert(not Policy.CanRebirth(state, 1), "Rebirth reserve must apply")
print("PASS Ciupapi policy: resource ranking, filters, golden priority, upgrade budgets and rebirth boundaries")
