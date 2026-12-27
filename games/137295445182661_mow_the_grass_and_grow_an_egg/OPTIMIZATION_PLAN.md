# Grass & Egg Optimization Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Skip queued hatch/merge/rebirth reveals, minimize plot movement, maintain forced AFK, and optimize buddy/index progression while existing quests run.

**Architecture:** Add isolated client controllers for reveal and AFK hooks. Keep goal selection in pure policy, game actions in `remotes.lua`, and scheduling/state confirmation in `runtime.lua`. Existing feature files declare only UI controls.

**Tech Stack:** Luau, Roblox client APIs, executor capability detection, 5AM UI.Flags, Node bundler.

**Spec:** `games/137295445182661_mow_the_grass_and_grow_an_egg/OPTIMIZATION_DESIGN.md`

## Global Constraints

- Studio is read-only. Add/modify code only in this game directory, update the generated `dist/loader.lua` bundle, and do not modify `loader/` or `ui/`.
- All game RemoteEvent requests pass through `remotes.lua`; all new toggles persist through `UI.Flags`.
- Reveal skipping must not suppress rewards or other `Fx` handlers. Hooks must be inert/restored when disabled or unloaded.
- Local hitbox changes do not prove server acceptance; use replicated tile/egg progress before choosing a fallback hop.
- No automatic Robux purchases or speculative reward remotes.

## Review Focus

- Executor without `getgc`/hook APIs: automation continues and reports the unsupported capability; no hidden scene can trap controls.
- Multiple module initializations: old reveal functions and AFK guards cannot remain active or form an accumulating hook chain.
- Hatch payload with `merged = true`: only the Merge toggle controls it, not the Hatch toggle.
- Low-rarity index with passive pass/event/charm luck: only removable buddy and grass luck are reduced, and the UI does not promise guaranteed drops.
- Remote-only action rejected by server distance: unchanged replicated state leads to at most one owner-scoped fallback hop, with position restored on stop.

---

### Task 1: Reveal skipping

**Files:** Create `animations.lua`, `tests/animations.spec.luau`; modify `init.lua`, `features/eggs.lua`, `features/pets.lua`, `features/progression.lua`.

**Interfaces:** `Animations.new(context)`, `Animations:Start()`, `Animations:Destroy()`, `Animations.Classify(key, payload)`; consumes `context.Flags`, `context.Environment`, `context.LocalPlayer`, `context.Notify`.

- [x] Write tests: normal Hatch skips only with Hatch flag; `merged` Hatch skips only with Merge flag; Rebirth closes the game page then skips; disabled flags call the exact original handler; Destroy and re-init restore/replace handlers without stacking; missing `getgc` reports unsupported.
- [x] Run `luau tests/animations.spec.luau`; expect failures for missing module/behavior.
- [x] Implement scoped handler-table discovery and reversible wrappers, then persistent UI toggles (default on).
- [x] Run the new test and existing UI tests; expect PASS.
- [x] Commit this task's scoped files.

### Task 2: Index and objective-based buddy team

**Files:** Modify `policy.lua`, `runtime.lua`, `remotes.lua`, `features/pets.lua`, `tests/policy.spec.luau`, `tests/runtime.spec.luau`.

**Interfaces:** `Policy.IndexGrowth(slot, configuredGrowth)`, `Policy.SelectIndexGrass(grasses, owned)`, `Policy.SelectBuddyTeam(state, buddyConfig, objective, playerAttributes)`; `Runtime:BuddyStep(snapshot)` consumes these; `Remotes:FireAction("BuddyEquip", buddyId)`.

- [x] Write tests: first two index slots use 100% growth, later slots retain slider; low-rarity index chooses lowest-luck owned grass; buddy team for low index excludes luck, hatch favors hatch/luck, farm favors grow/reach/swing/food/cash; ownership and max-three slots enforced; runtime removes obsolete member before adding one and waits for state change; quest claiming still runs when index farming is enabled.
- [x] Run policy/runtime specs; expect the new assertions to fail.
- [x] Implement policy and state-confirmed buddy/grass actions. Use cash-only `EquipBest` for ordinary pets by default and skip `BuddyBest` while optimizer is active.
- [x] Run policy/runtime/UI specs; expect PASS.
- [x] Commit this task's scoped files.

### Task 3: Low-movement action routing and reversible reach

**Files:** Create `reach.lua`, `tests/reach.spec.luau`; modify `runtime.lua`, `features/farm.lua`, `tests/runtime.spec.luau`.

**Interfaces:** `Reach.new(context)`, `Reach:Apply(ownerModel, tool)`, `Reach:Destroy()`; `Runtime:UseTool(kind, key, signature, target)` decides remote-first vs one fallback; `Runtime:IncubatorPrompt` and `Runtime:PlaceEgg` remain owner-scoped.

- [x] Write tests: field and care use from current location on first attempt; no per-tile hop after accepted progress; unchanged state permits at most one fallback hop after three seconds; prompt/handle local bounds restore on unload; stop during a hop restores position and sends no later action.
- [x] Run runtime/reach specs; expect failures.
- [x] Implement optional local reach expansion and state-aware routing; default to low movement, preserve Remote Only and Plot Hop.
- [x] Run runtime/reach specs; expect PASS.
- [x] Commit this task's scoped files.

### Task 4: Forced AFK, integration, and bundle

**Files:** Create `afk.lua`, `tests/afk.spec.luau`; modify `init.lua`, `runtime.lua`, `remotes.lua`, `features/progression.lua`, `tests/runtime.spec.luau` and build `dist/loader.lua`.

**Interfaces:** `Afk.new(context)`, `Afk:Start()`, `Afk:SetEnabled(boolean)`, `Afk:Destroy()`; the hook forwards every namecall except this game's `Action:FireServer("Afk", false)` while enabled.

- [x] Write tests: only this Action remote's Afk-false call is filtered; all other remote calls and disabled/unloaded state forward; repeated initialization reuses one guarded hook; unsupported hook API reports fallback; runtime reasserts Afk true after replicated false.
- [x] Run AFK/runtime specs; expect failures.
- [x] Implement guarded hook and lifecycle; wire persistent Force AFK toggle and runtime status. Keep all explicit Afk-true requests in `remotes.lua`.
- [x] Run all Luau specs, parse every new Luau file, run `node tools/build.js`, `node tools/build.js --check`, parse `dist/loader.lua`, and verify only scoped source plus the generated bundle changed.
- [x] Commit this task's scoped files and complete one fresh whole-branch review.
