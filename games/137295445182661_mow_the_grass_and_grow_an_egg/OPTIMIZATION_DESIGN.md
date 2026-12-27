# Grass & Egg Optimization Design

## Intent

Keep farming, egg/index progression, and skip-reward quests running together while removing the serial reveal scenes and unnecessary character movement. All game actions remain client requests to the observed game endpoints; a changed replicated state is the success signal.

## Approaches

- **Targeted/reversible only:** skip the three known reveal handlers, route tools remotely first, and reassert AFK. This is executor-friendly but active input can still turn AFK off and server range checks may still force movement.
- **Aggressive but scoped (chosen):** additionally filter the game's `Action("Afk", false)` namecall only while Force AFK is enabled, extend locally controlled reach/prompt bounds, and fall back to a temporary owner-plot hop only when replicated progress does not follow. Hook installation is executor-dependent, so every path has an explicit supported/unsupported status.
- **Unrestricted global interception:** block all input/remotes or scale every hitbox. Rejected: it would disrupt unrelated UI and cannot make server-side range validation disappear.

## Observable client facts

- `Interface.Reveal` handles `Fx` key `Hatch`, including a `merged` payload. `Interface.Ascend` handles `Fx` key `Rebirth`. Both use `showScene`, which queues scenes, disables controls, moves the camera, and sets `Hatching`. Hiding `HatchUI` alone would not skip the queue.
- Standard pets contribute cash via `Config.IncomeOf`; buddies provide `luck`, `hatch`, `grow`, `reach`, `food`, `swing`, `cash`, and other buffs. `BuddyEquip` toggles a buddy; `state.team` and `state.buddies` describe the team and ownership.
- Game input listeners send `Action("Afk", false)` on activity. The current once-per-second `Afk true` request therefore oscillates when the player is active.
- The saved place has no server handlers. Client-side hitbox changes and prompt-distance changes must be treated as attempts, not proof of server acceptance.

## Behavior

1. Add persistent, independently switchable Hatch, Merge, and Rebirth reveal-skip controls, defaulting on. Find the live game UI handler table by its `HatchUI` overlay and known handler shape. Wrap `Hatch` and branch on `payload.merged`; wrap `Rebirth` and close its open page before skipping. Preserve and restore original functions on unload. If the executor cannot expose the table, report unsupported; never merely hide an active scene and strand its controls.
2. Add a low-movement mode as the default. Mow, sow, water, and egg-care `Use` actions run from the current position first. A local tool-reach/owner-prompt expansion is optional and reversible. Only if the observed tile/egg attribute fails to advance after three seconds may the runtime make one brief owner-plot hop for that state signature, then restore the original position. Placement and genuinely distance-gated prompts may still need one hop; no repeated tile-to-tile hops. Keep Remote Only and Plot Hop as user choices.
3. Keep the existing egg, field, quest, pet, and progression steps independently scheduled, with skip-reward quests preferred. An egg or index cycle must not suspend quest claiming/farming. Do not issue duplicate buy/feed/take/place requests while the same state signature is in flight.
4. Add objective-based buddy selection. Farm mode scores growth/reach/swing/food/cash; hatch mode scores hatch speed/luck; low-rarity index mode excludes luck and prioritizes throughput. Change the team only when the objective or ownership changes, removing old members before equipping replacements and waiting for state acknowledgement. Use `EquipBest` by default for cash-only standard pets.
5. For early missing index slots, use 100% growth, select the lowest-luck owned grass (normally Lawn), and remove equipped luck buddies before hatching. Higher slots retain the configured growth target. Permanent pass, event, and stored charm luck cannot be removed client-side; show this limit in status rather than claiming guaranteed common/uncommon results.
6. Force AFK uses a single guarded namecall hook scoped to the game's Action remote and the `Afk false` request. The guard is enabled only with the persistent Force AFK toggle; disabling/unloading leaves the hook inert. The runtime confirms the replicated Afk attribute and retries `Afk true` when needed. If hook APIs are missing, report that active input can still cancel AFK.

## Verification

- Unit tests first for reveal classification/restore, index growth/grass policy, buddy team selection, movement fallback/no-hop, AFK request filtering, and lifecycle cleanup.
- Full Luau suite, parse every module, rebuild and parse `dist/loader.lua`, and check manifest resolution. Studio remains read-only. Live server acceptance of reach and AFK is a separate manual validation point.
