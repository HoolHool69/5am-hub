# Ciupapi Smash

Place `136305515011980`, saved version 7. The public title is filtered; this package uses the gameplay controller's Ciupapi name.

Features: auto smash, auto ground pound, local ground-pound cooldown override, instant pound mode, resource farming, golden-tree priority, resource/zone filters, upgrade automation, rebirth automation, wood reserve, zone teleports, gate shortcuts, bookmarks, and resource highlights. All feature controls have titles only and persist through `UI.Flags`.

Enable Auto Farm to visit resources and smash them. Enable No Ground Pound Cooldown and Auto Ground Pound for repeated pounds. Instant Ground Pound sends the observed start/land sequence without the jump animation. The cooldown override also intercepts Q and controller L2. Touch users can use Ground Pound Once or Auto Ground Pound.

Farm Zones supports multiple selections and an All option. Farming always prioritizes the highest selected zone with eligible resources, then golden targets and distance within that zone. Exhausted zones fall back to other selected zones; higher-zone respawns immediately regain priority. Cross-zone moves teleport even when Movement is Walk; walking applies within the destination island. Existing resource-type filters still apply, and an empty zone selection pauses targeting.

## Source findings

- Gameplay source: `StarterPlayer.StarterPlayerScripts.CiupapiInput`, fully inspected.
- `SmashRequest()` has no target or damage argument; the module moves beside and faces the resource.
- `PoundRequest("start")`, jump with vertical velocity 72, 0.5-second ascent, downward velocity -140, then `PoundRequest("land")`. The original input function enforces four seconds locally. The module keeps the start/land ordering and prevents overlapping pounds.
- `ShopRequest("buy", key)` accepts the observed keys `value`, `swing`, `reach`, and `move`; other observed actions are `sync` and `rebirth`. Wood is spent directly; no separate sell endpoint exists in this client.
- `ShopUpdate("state", state)` supplies wood, upgrade levels/costs, and rebirth state. Automation waits for the requested level/count increase. An unknown result holds further spending. Reset Shop Queue pauses spending and explicitly clears that queue; an earlier request may still finish.
- Resources are under `Workspace.Plots.Plot_<UserId>.Objects`. Saved resources include 130 trees, 33 rocks, and 18 crystals across zones 0–8. Zones, hub, spawn, and gate prompts are discovered from the current player's plot. Other players' plots are never used as a fallback.
- Zone gates use ProximityPrompts; there is no client teleport remote. Locked prompt state is preserved.
- No separate combat, damage, item-spawn, quest, or anti-cheat implementation was found outside the standard Roblox player modules.
- ServerScriptService is empty. Server smash range, damage, pound cooldown, and instant-pound acceptance cannot be established from this saved copy. No fake damage, wood, or zone-unlock parameters are sent.

## Verification

`tests/policy.spec.luau` runs with the Luau CLI. `tests/runtime.spec.luau` receives the package modules in Studio and tests controlled transport requests, the actual saved resource hierarchy, isolated character movement, shop state, persisted control options, and cleanup. Tests do not modify the saved game or spend live currency. All source and the generated bundle are compiled with Luau.

Build/deploy from the repository root using `node tools/build.js` and, when ready to publish, `node tools/deploy.js -m "feat: add Ciupapi Smash module"`. This change does not deploy automatically.
