--!strict
local path = "../policy"
local loaded, Policy = pcall(require, path)
assert(loaded, "Inventory policy is not implemented yet")
local catalog = {
    [1] = { Id = 1, Name = "First", Rarity = "R", Series = "Moon02" },
    [2] = { Id = 2, Name = "Favorite", Rarity = "SR", Series = "Moon03" },
    [3] = { Id = 3, Name = "Protected", Rarity = "R", Series = "Moon02" },
    [4] = { Id = 4, Name = "Rare", Rarity = "ZR", Series = "Moon03" },
}
local snapshot = Policy.Normalize({
    cards = { [1] = 3, ["2"] = 4, ["3"] = 5, ["4"] = 2, ["999"] = 4 },
    favorites = { ["2"] = true },
    coins = 200,
})
local options = { Rarities = { "R", "SR" }, Keep = 1, ProtectFavorites = true, Protected = "3" }
local sales = Policy.PlanSales(snapshot, catalog, options)
assert(#sales == 1 and sales[1].Id == 1 and sales[1].Count == 2, "Keep/favorite/protected filters must constrain sales")
assert(Policy.Normalize({ cards = { ["1"] = -2, ["2"] = 0 / 0 } }).Cards["1"] == nil, "Invalid counts must be discarded")
assert(Policy.CanStream(149, 100, 0) == false, "Streaming must preserve pack cost")
assert(Policy.CanStream(175, 100, 25) == true, "Exact stream budget must be accepted")
local selected = Policy.PickPack(snapshot, catalog, "Most Missing", "Moon03")
assert(selected == "Moon03", "Completion ties must respect selected series")
assert(Policy.PickPack(Policy.Normalize({ cards = { ["1"] = 1, ["3"] = 1 } }), catalog, "Most Missing", "Moon02") == "Moon03", "Most-missing mode must choose incomplete series")
local changed = Policy.Diff(snapshot, Policy.Normalize({ cards = { ["1"] = 5, ["2"] = 4, ["3"] = 5, ["4"] = 2, ["999"] = 4 } }))
assert(changed["1"] == 2, "Audit must compare quantities rather than UI tiles")
print("PASS inventory policy: protection, normalization, budgets, pack selection, snapshot differences")
