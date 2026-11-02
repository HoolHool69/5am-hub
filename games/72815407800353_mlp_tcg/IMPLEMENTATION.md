# My Little Pony TCG implementation plan

Goal: implement the approved economy module for place 72815407800353 using the observed client contracts.

Architecture: `init.lua` owns the existing-window lifecycle; `remotes.lua` owns all networking; `policy.lua` and `transactions.lua` provide testable inventory and acknowledgement rules; `runtime.lua` coordinates automation; `features/` exposes persisted Fluent controls. `catalog.lua` contains recovered card metadata and prefers valid live metadata when available.

Constraints: no changes in loader/ or ui/. Brand: 5AM Hub / My Little Pony TCG. All toggles use UI.Flags. No guessed admin, trade, or purchase-finalization payloads. No automatic retry after uncertain writes. Studio evidence must distinguish client-only tests from real persistent duplication.

## Tasks

- [x] Test-first inventory policy: normalize counts, protect favorites/IDs, retain copies, choose incomplete series, and budget streaming.
- [x] Test-first transaction ledger: serialize writes, reject stale/replayed operation-object resolutions, retain uncertain writes.
- [x] Implement observed remote contracts, synchronized selling/purchasing, reward/stream/grading workflows, fast native opening cleanup, and diagnostic snapshots.
- [x] Implement persisted feature controls; register manifest and rebuild bundle.
- [x] Run Luau tests/compiler, controlled integration in the real Studio instance, and duplication-test preflight. Missing backend explicitly documented; persistent duplication remains unverified.

## Review focus

- Timeout followed by late success cannot cause a duplicate purchase or sale.
- A stale inventory cannot sell the last retained or favorited copy.
- Validate available pack IDs and inventory changes; document the unavoidable lack of request IDs and prohibit concurrent native economy actions in usage guidance.
- Unknown/decompiled metadata cannot silently qualify a card for auto-sell.
- Reinitialization/unload disconnects listeners, cancels unsent work, and preserves unresolved-write isolation. Native reveal/stream callbacks own presentation cleanup; unload does not falsely claim to stop server streaming.

## Execution decisions

Use the shared repository workspace as requested; leave changes uncommitted for review. All test artifacts and this plan stay inside the new game package. Tests of the hub ledger are not evidence of a vulnerability in the game server.
