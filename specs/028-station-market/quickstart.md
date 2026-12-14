# Quickstart & Validation Guide: Station Market

**Feature**: `028-station-market` | **Date**: 2026-12-14 | **Spec**: [spec.md](./spec.md)

How to verify every success criterion. The guarantees are in [contracts/market-data.md](./contracts/market-data.md),
[contracts/trade.md](./contracts/trade.md) and [contracts/market-screen.md](./contracts/market-screen.md),
shapes in [data-model.md](./data-model.md), design reasons in [research.md](./research.md). The
earlier features' checks still apply, unchanged. This feature lands last in the SKY-48 bundle it
belongs to: the checks below assume 024's systems data, 025's channel, 026's docking and 027's
docked screen are already in the build.

---

## Prerequisites

- Xcode 27 with the iOS 26 / macOS 26 SDKs and the Metal toolchain component.
- For the allocation checks: the method in `specs/011-draw-allocation-counter/quickstart.md`, and
  a `main` checkout to measure the "before" figures on.
- 027's `--debug-docked` argument (FR-011 there) to reach the market without flying a docking
  approach each time.

## One-command verification

```sh
./Scripts/verify.sh
```

Unchanged in usage: it builds every destination, runs the whole headless suite (now covering the
market data's loading and validation, the trade maths and every rejection, the market state
transitions, the request mapping, the snapshot fields and the market's strings), and re-checks
that the instrumented macOS build carries the instrumentation and plain Release does not. It is
also the CI job body — the required `verify` check runs it on every pull request.

## Try it

```sh
./Scripts/build-instrumented.sh            # both platforms; prints each app's path
open -n .build/instrumented/Build/Products/Release/swiftSky.app --args --debug-docked
```

`--debug-docked` places the ship docked at the dockable body nearest it — the station at world
(400, 0) at launch. The docked screen names the station; choose **Trade**: the market opens — one
row per commodity, both prices and the tons held, the wallet at 1,000 and the hold 0 / 20 t.
Buy a few tons of ore (the row's amount control, then Buy): the wallet drops by tons × the buy
price within the next publish. Try to buy more than 20 t: the message names the space reason and
nothing changes.

Then the profitable run (SC-004): choose **Back**, then **Leave** (the ship undocks just outside
the station's radius), order the ship to the second station (visible as a body in the world), let
the autopilot dock it, open Trade there and sell the ore — the wallet grows by more than the
cargo cost. Read the applied intents back with the log:

```sh
/usr/bin/log show --predicate 'subsystem == "com.swiftsky.app" AND category == "frame"' --last 5m
```

— `market open`, `trade buy ore 3 accepted`, `market close`, `docked`, `trade sell ore 3 accepted`
lines in order (trade.md C16).

## Validation matrix

### Automated (headless)

| # | Check | Expected | Covers |
|---|-------|----------|--------|
| 1 | `./Scripts/verify.sh` | Exits 0; every existing and new test passes; no `warning:` lines; the Release-instrumentation check still passes | SC-001 |
| 2 | `StationMarketDataTests`: the shipped `market.json` loaded against the shipped commodity list and the launch system's station ids | Loads; every launch-system station covered, every commodity priced, `buy > sell` everywhere; a profitable route exists between the two stations | SC-003, FR-001–FR-003 |
| 3 | `StationMarketDataTests`: crafted bad files — a missing station, an orphan table, a missing or duplicated commodity price, a zero/negative price, `sell ≥ buy`, malformed, >128 tables, a missing bundle resource | The matching `MarketDataError` each time; no partial data (contracts/market-data.md C2) | SC-001, FR-002 |
| 4 | `TradeTests` buy maths: 5 t at 10 cr/t from a 1,000-credit wallet | Credits 950, hold 5 t; the receipt's seq advances | SC-001, FR-006, US1-1 |
| 5 | `TradeTests` boundaries: a buy costing exactly the wallet (leaves 0); a buy of exactly the free tons (fills the hold); a sell of exactly the tons held (leaves 0) | Each accepted, exact amounts | SC-001, US1-2, US2-3 |
| 6 | `TradeTests` rejections: one credit short, one ton short, a negative amount, an unknown index, docked at a planet, undocked, and a crafted price whose `tons × price` overflows | The matching reason each; wallet and hold bit-for-bit unchanged; the check order is pinned (contracts/trade.md C5, C8, C10) | SC-001, SC-002, FR-006, FR-007, FR-009, FR-011 |
| 7 | `TradeTests` zero-ton buy and sell | Accepted, nothing but the receipt changes | SC-001, FR-008 |
| 8 | `TradeTests` invariants over generated sequences (accepted and rejected trades interleaved) | Credits never negative, hold rules hold, every rejection left wallet and hold bit-equal | SC-002, FR-009 |
| 9 | `TradeTests` price semantics: buy 1 t and sell it back at the same station (loses credits, strictly); the shipped route (buy at station A, sell at B) strictly gains | Same-station loss, cross-station gain, against the shipped data | SC-003, FR-002, FR-003, US3-3, US3-4 |
| 10 | `MarketStateTests`: open while docked at a station; open while docked at a planet; open while undocked; close; undock clearing the flag; open/close while already so | Opened only docked-at-a-station; everything else a no-change; undock closes (contracts/trade.md C11–C13) | SC-001, FR-011, FR-012 |
| 11 | `TradeRequestTests`: the pure mapping headlessly, plus the unknown-index case | The same outcomes as the logic transition; `unknownCommodity`, never a crash (contracts/trade.md C14, C15) | SC-001 |
| 12 | Snapshot field tests (extending 025's suite): `marketOpen` publishes on the applying frame; `credits`/rows/receipt at the cadence; a repeated identical rejection still publishes (seq); rows built only while open; building and comparing allocates nothing | The change-and-cadence decision holds for every new field (contracts/market-screen.md C1–C4) | SC-001, FR-015, FR-017 |
| 13 | Platform string tests: every market `UserFacingText` member resolves in the catalog; each user-reachable `TradeRejection` maps to a message | No raw literals, no missing keys (contracts/market-screen.md C12, C13) | SC-001, FR-016 |

### Structural

| # | Check | Expected | Covers |
|---|-------|----------|--------|
| 14a | Read `SimulationState.swift`, `trade`'s site, the hold calls | Credits, `marketOpen` and the receipt are plain stored values; the buy calls `CargoHold.add`, the sell `remove`; no new hold rule; arithmetic overflow-checked, never wrapping | FR-004, FR-006–FR-010, research R4, R14 |
| 14b | `grep -n "marketOpen\|tradeReceipt\|tradeRequested\|market open" Sources/SwiftSkyPlatform/ Sources/SwiftSkySimulation/` | Every log-line hit is inside `#if SWIFTSKY_INSTRUMENTATION`; the intent cases, transitions and snapshot fields are unconditional (state and events exist in every build; only logging is instrumented) | trade.md C16, C17 |
| 14c | `grep -rn "String(" Sources/SwiftSkyPlatform/Screens/MarketScreen.swift` | Every user-facing string routes through `UserFacingText`; the screen holds no trade logic — it posts intents and renders model fields only | FR-016, FR-017 |

### Manual (running app, instrumented build)

| # | Check | Expected | Covers |
|---|-------|----------|--------|
| 15 | macOS instrumented build, `--debug-docked`: docked screen → Trade | The market opens without perceptible delay; rows show both prices and tons held; the wallet 1,000, hold 0 / 20 t | SC-004, FR-013, US4-1 |
| 16 | Buy 3 t of ore; watch the wallet and the row | Both update within ~1 s; the log shows `trade buy ore 3 accepted` | SC-004, FR-015, US4-2 |
| 17 | Provoke each rejection: buy more than 20 t; spend past the wallet; sell what is not held | Each shows its named message, nothing changes, no silent no-op | SC-004, FR-015, US4-3 |
| 18 | The profitable run: Back → Leave → order the ship to the second station → dock → Trade → sell | The wallet after the sale strictly exceeds the wallet before the purchase; the log shows the full sequence in order | SC-004, US3-4 |
| 19 | VoiceOver (macOS: Accessibility Inspector; iOS: VoiceOver) with the market open | Rows, prices, amount controls and actions are labelled; the two prices read differently by wording; the rejection is announced; the surface beneath is unreachable | SC-004, FR-013, FR-016, US4-5 |
| 20 | Dynamic Type at the largest accessibility size; iPad Split View at one-third width | Text wraps, controls fit, rows stay usable | SC-004, FR-016 |
| 21 | Escape (macOS) / Back | The market closes to the docked screen; the ship stays docked | SC-004, FR-012, US4-4 |
| 22 | 011's check 25 with the market open and closed, both platforms, same instrumented build and workload; frame times recorded before/after | `allocs=0` on frames without input in both configurations; frame times within budget (SC-005) | SC-005, FR-018 |

## Evidence

Record the results of checks 15–22 here as they are run, with the platform, build and date, and
the before/after allocation figures for check 22 (Principle III: same platform, build mode,
workload and method, uncertainty named). The quickstart is the record: an unrun check is
"unverified", never "passing".

### Baseline (T001 — green branch and check 22's before-figures)

**Check 1's baseline** — `./Scripts/verify.sh` run on the branch before any change (HEAD `0c88012`,
2026-12-14): **VERIFICATION PASSED**, every stage green (design-file identity checks, layer-boundary
`swift build`, the headless `swift test` with its metal-device guard, both app targets, the
instrumented/plain Release split), **zero `warning:` lines**, and the Release-instrumentation check
passed (the instrumented macOS build carries the frame summaries, plain Release carries none — 001
check 27). The headless suite: **522 tests passed, 0 failed** (221 + 159 + 142 across the three test
targets), including the siblings' 024–027 suites. Raw run log: the session's verify output (all
stages PASS, summary "VERIFICATION PASSED — all stages green").

**Check 22's before-figures** — 011's check 25, "the method of SKY-3", run on the same branch before
any change (market not existing yet, so this is the market-closed side of the after-measurement's
comparison; the market-open side has no before-counterpart and is compared against this same
baseline's closed figures, the only comparable condition that exists). Same machine and build mode
as T024's after-figures must be: Apple M1 Pro, macOS 27.2.1, instrumented Release built from HEAD
`0c88012` via `./Scripts/build-instrumented.sh both`; iPhone 18 Pro simulator `ACE9EC4D`
(iOS 27.3), booted. Idle 60-second runs, no arguments, no input, `log stream` with 008's predicate
reading the summaries live (raw logs: `/tmp/sky53-t001-mac.log`, `/tmp/sky53-t001-ios.log`).

- **macOS**: `allocation counter ready` appears; 58 summaries over the 60 s — **every summary,
  first and steady alike, reads `allocs=0 allocframes=0 eventallocs=0`** and steady
  `mainworst=0.000000ms mainover=0`; `gfxallocs=1080` steady (9 per frame at the 120 Hz budget
  8.333 ms). Frame times: cumulative `mean=0.219 ms` at the run's end (steady per-summary means
  0.058–0.06 ms early), `worst=29.373 ms` once with `dropped=9` in total — both mid-run (~30 s in),
  host-load blips from this session's own concurrent file activity, not app work: their own
  summaries still read `allocs=0` and `mainworst=0.000000` (027's baseline recorded `dropped=0`;
  the caveat is named here rather than hidden). The PASS rule's `allocs=0 allocframes=0` holds on
  every summary of the run.
- **iOS (simulator)**: `allocation counter ready` appears; 19 summaries (~2.7 s apart at the
  60 Hz budget 16.667 ms) — the launch burst in the **first summary alone** (`allocs=32
  allocframes=4 eventallocs=4470 mainworst=144.364 mainover=7`, `worst=22.092 ms`,
  `gfxallocs=3609`), then **every later summary reads `allocs=0 allocframes=0 eventallocs=0`**,
  one sub-ms `mainworst=0.203` blip in the second summary, then `mainworst=0.000000` steady;
  cumulative `mean` settles at 0.225 ms, `dropped=1` (the launch frame, first summary only),
  `gfxallocs=3360` steady (56 per frame). The PASS rule holds on every summary but the first.

Uncertainty: single runs per platform; the macOS mid-run `dropped=9`/`worst=29.373 ms` and the iOS
launch burst are host/sim load, not app allocations (027's and 011's standing caveats — the iOS
launch bursts vary widely run to run), so the comparison rests on the steady `allocs=0` state,
which held on all 58 + 18 summaries.
