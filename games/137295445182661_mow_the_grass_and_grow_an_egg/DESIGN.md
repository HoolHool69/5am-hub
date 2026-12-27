# Mow the Grass and Grow an Egg — 5AM module design

## Intent

Automate the existing grass → incubator → pen → hatch loop, with configurable egg selection, index completion, quest rewards, pets, medals, and rebirth. The module runs in the 5AM loader; the Studio place remains read-only.

## Approaches

- Remote-only: quickest, but incubator prompts and position-sensitive actions may be rejected.
- UI macro: follows every visible control, but is slow and disrupts play.
- Hybrid (approved): use the game's documented client actions and replicated state; perform a brief plot hop for prompt/range-gated actions, then return.

## Scope and constraints

- Create only `games/137295445182661_mow_the_grass_and_grow_an_egg/` plus its `games/manifest.json` entry. Do not edit `loader/`, `ui/`, or the Studio place.
- Use `Meta + Init`, Fluent-style 5AM UI, and persistent `UI.Flags`. Every remote call goes through `remotes.lua`.
- Default egg growth target is 300%; index mode may choose a lower target to pursue missing common pets. Never purchase Robux products automatically.
- Prioritize active quests with egg-skip rewards; when none are available, complete the easiest actionable quests. Claim ready index sets and medals.
- AFK reassertion and remote-only actions are best-effort because the saved client copy contains no server handlers. Do not claim server state changed until replicated attributes or state confirm it.

## State and behavior

- Load game `ReplicatedStorage.Config`; observe `Remotes.State`, `PlotData`, local-player attributes, inventory tools, and plot tiles.
- Model automation as small idempotent steps, with one egg-transfer action at a time and acknowledgment checks on `Egg1`, `Food1`, `Tasks1`, `Carry`, and `PenEggs`.
- Offer separate Farm, Eggs, Quests, Pets & Index, and Progression tabs. One controller owns scheduling and stops cleanly when the module/window is destroyed.
- Farming, buying, and quest claiming use the normal `Action` remote. Feeding and taking use the owner's incubator prompts. Hatching uses the observed `Hatch` action. Tool use auto-equips the requested tool when enabled.
- Quest objectives requiring treadmill, walkway, farm visits, or a boss are handled as optional movement/event tasks; server-assigned reward type cannot be changed by the module.

## Verification

- Pure policy tests cover egg readiness, index target selection, quest priority, merge eligibility, and rebirth purchase choices.
- Compile all new Luau, build the bundle, validate the manifest, and inspect that only scoped files changed. Live server acceptance must be tested by the user in-game.
