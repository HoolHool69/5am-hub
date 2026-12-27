# Mow the Grass and Grow an Egg Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build a configurable 5AM game module for farming, eggs, quests, pets, index, medals, and rebirth.

**Architecture:** A shared runtime reads replicated game state and schedules idempotent actions. Pure policy chooses the next action. A single remote wrapper and owner-plot prompt wrapper perform actions; feature files only declare UI.

**Tech Stack:** Luau, Roblox client APIs, 5AM Fluent-style UI, Node bundle tooling.

**Spec:** `games/137295445182661_mow_the_grass_and_grow_an_egg/DESIGN.md`

## Global Constraints

- New game code only in `games/137295445182661_mow_the_grass_and_grow_an_egg/`; update `games/manifest.json`.
- No changes to `loader/`, `ui/`, or the Studio place.
- All remotes pass through `remotes.lua`; all toggles persist via `UI.Flags`.
- No automatic Robux purchases.

## Review Focus

- Missing/late `State` event: farm and egg operations continue from replicated attributes; index-specific actions wait for a valid snapshot.
- Another player's plot: never use its incubator, pen, or grass tiles.
- Full pen or occupied incubator: no further buy/take/place request until capacity changes.
- Stale quest/egg data: wait for replicated confirmation before retrying an action.
- Module re-init: old loops, subscriptions, and movement routines stop cleanly.

---

### Task 1: Policy and tests

**Files:** Create `policy.lua` and `tests/policy.spec.luau`.

**Interfaces:** `Policy.SelectQuest(quests, config, petIncome)`, `Policy.SelectIndexEgg(state, config, preferredId)`, `Policy.EggStep(snapshot, config, flags)`, `Policy.MergeKeys(pets, config)`, `Policy.ShouldRebirth(state, config, flags)`.

- [x] Write failing tests for the five interfaces and Review Focus conditions.
- [x] Run the local Luau test runner and confirm failures.
- [x] Implement pure selectors, using observed game data shapes.
- [x] Run tests and confirm passes.

### Task 2: Remote adapter and runtime

**Files:** Create `remotes.lua`, `runtime.lua`, and `tests/runtime.spec.luau`.

**Interfaces:** `Remotes.new(player)`, `Remotes:FireAction(action, payload?)`, `Remotes:TriggerPrompt(prompt, environment)`, `Runtime.new(context)`, `Runtime:Start()`, `Runtime:Destroy()`.

- [x] Write failing runtime tests for owner plot, acknowledgment, and teardown.
- [x] Implement state observation, tool selection, farm/egg/pet/quest/progression steps, and range-aware prompt routing.
- [x] Run tests and compile the runtime.

### Task 3: 5AM feature UI and manifest

**Files:** Create `init.lua`, `features/farm.lua`, `features/eggs.lua`, `features/quests.lua`, `features/pets.lua`, `features/progression.lua`; modify `games/manifest.json`.

**Interfaces:** `module.Meta`, `module.Init(UI, Loader)`, `module.Destroy()`; feature `Init(context)` functions return cleanup callbacks.

- [x] Add persistent controls with observed egg, grass, quest, and medal choices.
- [x] Wire runtime lifecycle and notification/status actions; add the place ID to the manifest.
- [x] Compile all Luau, build the bundle, and validate manifest resolution.
- [x] Confirm the changes are limited to the scoped game directory, manifest, and generated bundle.
