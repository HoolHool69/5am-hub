# My Little Pony TCG

Place: `72815407800353`. Window: **5AM Hub**, subtitle **My Little Pony TCG**.

## Features

- Auto-buy Moon02/Moon03; select a pack or prioritize the least-complete recovered series.
- Coin reserve, configurable budget price, purchase interval, and stop-on-rarity/card-ID.
- Fast opening through the original Done callback, including its camera/input cleanup.
- Auto-sell selected rarities without per-copy confirmation dialogs. Configurable retained copies, sale batch, coin target, favorites, desk display, and protected IDs.
- Budget-aware livestream start, native-controller stop, and donation statistics.
- Claim daily rewards, completed daily quests, and completed achievements.
- Collect finished grading jobs, optionally submit eligible duplicates, and optionally sell selected low grades. Fees, reserve, favorites, and desk protection are checked.
- Refresh collection, missing-card counts, session statistics, server-count comparisons, recent transaction log, and Stop All Automation.

All settings use `UI.Flags` with the `MLPTCG` prefix. Automation is opt-in; Fast Opening defaults on. Keep Copies defaults to one and favorites are protected by default. The recovered catalog has 451 identifiable entries; unknown metadata never qualifies for automatic sale. Valid card metadata in pack results updates the session catalog.

## Build and use

From the repository root:

```powershell
node tools/build.js
node tools/build.js --check
```

The manifest automatically selects this package in the published place. Execute the usual hub entrypoint after publishing the updated bundle; executing an older remote bundle will not include this package. No deployment is performed by this change.

## Transaction limitations

Writes are serialized. Each sale uses freshly read inventory/desk protection; successful sale and pack receipts must agree with inventory changes. A timeout or ambiguous result holds further writes instead of retrying. Stop All, turning an automation toggle off, and unloading cancel unsent work, not requests already sent to the server. Reloading with an unresolved event write reports **REJOIN_REQUIRED**; re-executing is not a reset for an unknown transaction.

The native event protocols have no request IDs. Pack IDs and inventory postconditions catch some unrelated/stale responses, but cannot uniquely attribute concurrent native actions on the same card/pack. Do not use native buying, selling, trading, or another economy script concurrently with hub automation. Detected active trades suspend hub writes; this is not a server-side reservation guarantee.

Fast opening and native stream cleanup require `firesignal` or `getconnections`. If unavailable, finish the reveal or press the game's END LIVE button manually. The module does not claim to alter server pull odds, mint coins, or duplicate cards.

## Verification

Official Luau compiler: package and complete generated bundle compile. Pure policy/ledger tests run with the Luau CLI. Studio integration tests inject the production modules and use a controlled transport; they cover successful purchases/sales, protection updates, reward claims, grading actions, cancellation, receipt mismatches, unresolved reloads, scheduler fairness, persisted control keys, cleanup, and actual saved remote paths.

These are not live-executor end-to-end tests. Persistent duplication testing is blocked by missing server code in the supplied Studio copy; see [DUPLICATION-TESTS.md](DUPLICATION-TESTS.md).
