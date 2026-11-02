# Duplication investigation — 2026-11-02

Target: My Little Pony TCG, published place 72815407800353, saved client snapshot version 187.

## Studio preflight result

`BLOCKED_MISSING_BACKEND`: the connected Edit DataModel has PlaceId 0, no children in ServerScriptService, and no script source implementing OnServerEvent, OnServerInvoke, DataStoreService, or MessagingService. The remote instances exist, but their server transaction implementations were not saved.

No real purchase/sale/trade/reward request was submitted during this preflight. Starting this copy cannot recreate the absent live backend.

## Findings and testability

| Suspected path | Evidence | Result |
| --- | --- | --- |
| Collection refresh duplication | Multiple cached collection views; counts are fetched separately through GetCollection | UI staleness is plausible; persistent duplication is unverified |
| Sale versus trade reservation | Both interfaces use per-card quantities; reservation/commit code is server-only | Not runnable in this copy |
| Repeated trade completion | Request tokens, offer changes, ready state, and countdown messages are visible | Server idempotency is unverified |
| Marketplace duplication | Client explicitly describes advertisements and temporary claims without transfers | No finalization endpoint was found in the client |
| Grading versus inventory | Grading uses server-issued UIDs and finishAt timestamps | Server removal/reservation behavior is unverified |

## Tests this package can actually run

The pure transaction ledger verifies operation-object identity: it rejects duplicate/stale resolutions and retains timed-out writes. That is not a claim that the original remote protocol identifies requests. Its events have no request IDs, so native and hub requests for the same card/pack cannot always be distinguished.

Controlled Studio integration verified successful purchases/sales, fresh keep-count/favorite/desk protection, cancellation, reward claims, grading collect/submit/sell, mismatched pack receipts, sale receipts without matching inventory decrements, fair scheduling with a slow sale pass, unresolved-write preservation across reload, persisted UI keys, and cleanup. Actual saved remote paths resolve without invoking their server endpoints. Inconsistent receipts hold further writes; reloading an unresolved event write requires rejoining. Do not run native economy actions concurrently with automation.

Observed verification commands/results:

- Luau CLI: `tests/policy.spec.luau` and `tests/transactions.spec.luau` passed.
- Studio Edit: production source injected with `tests/runtime.spec.luau` and `tests/workflows.spec.luau`; both passed against controlled transports.
- Official Luau compiler: all package Lua/Luau files and the generated bundle compiled.
- `node tools/build.js --check`: generated bundle matches source.

These results test the hub, not persistent duplication in the original game. Validating a live duplication claim requires the real server handlers and a controlled environment with two server sessions and disposable test inventories. Before/after counts must be read from both servers, then rechecked after reconnecting. A local UI card or transient cached count is not proof.
