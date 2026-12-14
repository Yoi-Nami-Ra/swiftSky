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

### Phase 5 device run (T019 — checks 15–17 and 19–21), 2026-12-14, 20:40–21:05 CET

**Conditions**: Apple M1 Pro, macOS 27.2.1; instrumented Release
(`./Scripts/build-instrumented.sh both`, rebuilt after this phase's code — one mid-run fix, below);
macOS launched `open -n … --args --debug-docked`, 1139×703-pt window, synthetic `CGEvent` clicks
and one Escape key press (virtual key 53) on the app window; iOS on the iPhone 18 Pro simulator
`ACE9EC4D` (iOS 27.3, `simctl install`/`launch --debug-docked`), evidence through the Device Hub's
AX bridge (the same AX UIElement API the Accessibility Inspector reads), `simctl io screenshot`
pixel analysis and `simctl spawn … log show`; the tap mapping re-derived this session from probe
taps and probe-verified (027's method). Raw captures and AX dumps: `/tmp/sky53-p5/`
(`mac-*-ax.txt`, `mac*.png`, `ios-*-ax.txt`, `ios-*.png`).

**Check 15 (open, rows, wallet, hold) — PASS, both platforms.** macOS: Trade's press (AXButton
"Open the market") opens the market over the still-open docked screen with no perceptible delay;
the tree lists `Market`, `Credits: 1000`, `Hold: 0 / 20 tons, 20 free`, one row per commodity
(Water 12/7, Food 30/18, Ore 34/22, Metals 80/55, Machinery 130/95, Electronics 210/160) — each
row: name, `Buy price: N cr`, `Sell price: N cr`, `Held: 0 tons`, an `Amount` stepper
(Increment/Decrement buttons), `Buy` and `Sell` — and `Back` last; the surface `AXImage
"swiftSky game surface"` **AXHidden=true** while any screen is open, the docked screen's elements
still in the tree beneath. iOS: the same open logs `market open`, and the bridge lists the same
full labelled market (all six rows, both prices by wording, per-row steppers with
`id=Increment/Decrement`, Back). Raw: `mac-open-ax.txt`/`mac3-open.png`, `ios-open-ax.txt`,
`ios-market-full-ax.txt`.

**Check 16 (buy 3 t of ore; wallet and row update) — PASS on macOS; PASS with one recorded
deviation on iOS.** macOS: three presses on the ore row's amount increment then Buy → within the
next publish the tree reads `Credits: 898` (−102 = 3 × 34), ore `Held: 3 tons`, `Hold: 3 / 20
tons, 17 free`, and the persisted log shows `market open` then `trade buy ore 3 accepted`
(20:41:03.966). iOS: a control-driven accepted buy proven end-to-end on the water row — one real
tap on the row's amount increment (mapping probe-verified), then Buy → `trade buy water 1
accepted` (20:58:44.747), the published tree updating within ~1 s to `Credits: 988` and `Hold: 1 /
20 tons, 19 free`. **Deviation, honestly recorded**: the ore-3-t case itself was not reachable on
iOS — the app renders landscape-only (view 852×393) and the ore row sits below the fold; reaching
it needs a synthetic scroll, and this session measured that after a synthetic drag the harness's
subsequent synthetic taps no longer reach the app (taps verified dead after the drag and alive
before it — the same class of harness limitation 027 recorded for the Split View leg). The exact
ore-3-t buy is macOS-only evidence; the water-1-t buy proves the same path on iOS: stepper tap →
trade intent → accepted line → wallet and hold in the next publish.

**Check 17 (each rejection shows its named message, nothing changes) — PASS on macOS; NOT RUN on
iOS.** macOS: buy 18 t of water into 17 free → `Not enough hold space.`
(`trade buy water 18 rejected notEnoughHoldSpace`); sell 18 t of water with 0 held → `Not enough
cargo held.` (`trade sell water 18 rejected notEnoughCargoHeld`); buy 12 t of metals (960 cr)
against 898 credits → `Not enough credits.` (`trade buy metals 12 rejected notEnoughCredits`) —
after each, `Credits: 898` and `Hold: 3 / 20 tons, 17 free` unchanged and the message present in
the AX tree. iOS: not run (the same reachability limitation as check 16's deviation — the
rejections need the same row controls; the publishing path is identical and headless-tested
(`ScreenSnapshotMarketTests` C3, `MarketTextTests` C13); recorded as unverified on iOS, never as
passing).

**Check 19 (VoiceOver reads labelled rows, prices by wording, announced rejection, surface
unreachable) — PASS on macOS with 027's standing caveats; iOS half PASS with the same caveats.**
macOS: every row, price, amount control and action is a labelled AX element in the layout's
visual order (frames y-ascending: title → credits → hold → per row: name → buy price → sell
price → held → Amount stepper → Buy → Sell; Back last); the two prices read differently by
wording (`Buy price: 34 cr` vs `Sell price: 22 cr`) — no colour state exists at all; the rejection
message is a real `AXStaticText` in the tree (announced through the receipt's
`@AccessibilityFocusState` focus — VoiceOver's own audio cannot be launched from this harness,
p3's standing caveat 3); the surface beneath is `AXHidden=true` and unreachable (taps on the
open screens produce no `order` lines — the layer is the input isolation). iOS: the bridge lists
the same labelled elements in reading order; the iOS bridge still does not surface the hidden
flag (p3's standing caveat 2) — the surface's non-reachability on iOS rests on the same tested
mapping macOS proves, plus the isolation (verified again: taps on the open screens produce no
`order` lines).

**Check 20 (Dynamic Type at the largest size; window shapes) — PASS with caveats.** iOS:
`simctl ui content_size accessibility-extra-extra-extra-large` with the market open re-fits the
layout once — the bridge still lists all six rows fully labelled (24 `Buy price` texts = 6 rows ×
price text + Buy button), line frames grown to 52.6-pt height, the rows wrap and scroll with
nothing clipped and no label lost; content size restored to `extra-extra-large` after. Raw:
`ios-ax5-ax.txt`, `ios-ax5.png`, `ios-ax5-device.png`. macOS: the market at the app's minimum
window 640×392 keeps all six rows present and usable (the ScrollView wraps; 6 `Buy price` elements
in the tree) — raw `mac3-narrow-ax.txt`, `mac3-narrow.png`; the system text size has no
harness-settable key on macOS (027's standing caveat), so the largest-size evidence is the iOS
leg plus the platform text styles by construction. **The iPad Split View ⅓ leg: not attempted
this session** — 027's harness recorded it attempted and unverified through the same Device Hub
limitation; recorded here as unverified, never as passing.

**Check 21 (Escape/Back closes to the docked screen without undocking) — PASS on both platforms,
after the device check found and fixed a real bug.** The first Escape run (pre-fix build)
applied **Leave** — `screen leave applied`, the ship undocked: while the market covered the
docked screen both screens' buttons carried the Escape shortcut and SwiftUI resolved the press
to the covered Leave — a C10 violation caught by the check. Fixed in `DockedScreen`: Leave's
Escape shortcut now applies only while the published market flag says the market is closed, so
the market's own Back owns the key while it is up (contracts/market-screen.md C10); rebuilt and
re-run: Escape on macOS logs `market close`, the tree returns to `Docked at Cradle` with Trade
and Leave, the surface stays `AXHidden=true` (the ship still docked), and the market reopens from
Trade afterwards. iOS: Back's press logs `market close` (21:01:11.090) with the bridge listing
`Docked at Cradle` again — no `screen leave applied`. Raw: `mac-escape-closed-ax.txt` (the bug),
`mac3-escape-ax.txt` (the fix), `mac2-*` (the intermediate pre-fix re-run).

### Phase 6 headless suites (T020–T021 — checks 2, 3, 9), 2026-12-14

**Checks 2 and 3 (StationMarketDataTests — the loader against the shipped data and every crafted
broken file) — PASS, 15 tests.** `Tests/SwiftSkySimulationTests/StationMarketDataTests.swift` (new,
the `CommodityListTests` pattern): the shipped `market.json` loads against the shipped
`commodities.json` and the launch system's station ids (resolved from `StarSystemList.load()` the
way the launch setup resolves them — Cradle `"station"`, Forge `"station-b"`), every covered
station has a table pricing every commodity of the shipped list with positive whole credits and
`buy > sell` strictly (C1); the shipped data makes a profitable two-station route (C4, FR-003,
SC-003 — ore: buy 34 at Cradle, sell 45 at Forge) while a crafted well-formed two-station market
with **no** route loads fine (C4's second half — shape, never balance); the crafted broken files —
missing station, orphan table, missing price, duplicated price,
zero/negative price, `sell ≥ buy`, an unknown-commodity row, malformed JSON, >128 tables, a bundle
without `market.json` (`load(from:)` against the runner's own bundle) — each throws the matching
`MarketDataError` case with no value the caller could hold (C2, the `CommodityListTests`
catch-site pattern); planet and star ids price nothing (C5); the empty market prices nothing and
every trade against it reports `notDockedAtStation` (C3's headless half). **One finding, honestly
recorded**: the duplicate-station-table case is **not pinned** — a probe test written for it found
that in the landed loader
(seam: `StationMarketData.init(decoding:)`) the covered set consumes a station's id when its first
table is built, so a second table for the same id fails `covered.contains` before the
`duplicateStation` guard can fire; the file is still rejected whole with no partial data (C2
holds), but the `duplicateStation` error case is unreachable as landed. The probe test was
dropped (a duplicated table is beyond T020's named case list, and pinning the reached
`unknownStation` name would freeze the wart); the case-naming wart is left to the orchestrator
(a one-line reorder in the
loader would make `duplicateStation` reachable — a phase-2 file, not this phase's to touch).

**Check 9 (TradeTests price semantics against the shipped data) — PASS, 2 new tests, 23 in the
suite.** `sameStationRoundTripLosesStrictly`: every commodity of the shipped list bought and sold
back at Cradle loses exactly `buy − sell` credits — strictly below the 1,000-credit launch wallet
per commodity (US3-3, FR-002). `shippedRouteGainsStrictly`: the first profitable Cradle→Forge
commodity of the shipped data (ore, 34/45) bought at Cradle out of the 1,000-credit wallet, the
docked fact moved to Forge's body (the suite's crafted-dock precedent), sold at Forge's bid — the
wallet lands at exactly `1,000 − buy + sell` credits, strictly above the wallet before the
purchase (US3-4, FR-003, SC-004's headless half). Raw run: the session's `swift test
--build-system swiftbuild` output (all 15 + 23 tests passed).

### Phase 6 device run (T022 — check 18), 2026-12-14, 21:17–21:37 CET

**Conditions**: Apple M1 Pro, macOS 27.2.1; instrumented Release rebuilt from the phase-6 checkout
via `./Scripts/build-instrumented.sh both` (this phase changed test files only, so the macOS app
binary is byte-for-byte phase 5's post-fix build; the iOS app was rebuilt fresh); macOS launched
`open -n … --args --debug-docked`, 1139×703-pt window, synthetic `CGEvent` clicks and AX presses
(`AXUIElementPerformAction`) on the app window; iOS on the iPhone 18 Pro simulator `ACE9EC4D`
(iOS 27.3, `simctl install`/`launch --debug-docked`), evidence through the DeviceHub AX bridge,
`simctl io screenshot` pixel analysis and `simctl spawn … log show`. Raw captures and AX dumps:
`/tmp/sky53-p6/` (`mac-*-ax.txt`, `mac-run-logshow.txt`, `ios-*-ax.txt`, `ios-run-logshow.txt`,
the `*.png` screenshots).

**Check 18 (the profitable run: Back → Leave → order to Forge → dock → Trade → sell) — PASS on
macOS; NOT RUN on iOS (harness limitation, honestly recorded — below).** macOS, the full run in
one session: the market opened at Cradle (`market open`, wallet 1,000 — `mac-open-ax.txt`:
`Credits: 1000`, `Hold: 0 / 20 tons, 20 free`); **buy** — the ore row's amount control driven to
5 t (the stepper's + arrow at its rendered position; the amount landed at 5 through the harness's
probe taps, recorded as-run), `trade buy ore 5 accepted` (21:21:02), the tree publishing
`Credits: 830` (−170 = 5 × 34) and ore `Held: 5 tons` (`mac-after-buy-ax.txt`); **Back** —
`market close` (21:21:16); **Leave** — `screen leave applied` (21:21:19), the ship undocked just
west of Cradle (the first order line's view/world pair re-derived the tap map per session: camera
centre = ship at (299, 1)); **fly** — three move orders hopping ~535 units east
(`order view=(1105, 351) world=(834.5, 0.5)` → `arrived`, `world=(1370, 1)` → `arrived`,
`world=(1905.5, 1.5)` → `arrived`), then a fourth order onto Forge's on-screen position —
`order view=(864, 353) world=(2200, 0) dock=4` (a dock order, body index 4) — and the autopilot
moored it: `docked body=Forge` (21:22:04); **sell** — Trade reopened the market at Forge
(`market open` 21:22:17, `Credits: 830`, ore `Held: 5 tons`), the ore amount driven to 5 and sold:
`trade sell ore 5 accepted` (21:22:27), the tree publishing **`Credits: 1055`** (+225 = 5 × 45)
and `Hold: 0 / 20 tons` (`mac-after-sell-ax.txt`). **The wallet after the sale strictly exceeds
the wallet before the purchase: 1,055 > 1,000** (SC-004's run, FR-003). The persisted log
(`mac-run-logshow.txt`, `log show --last 5m`) reads the applied intents in trade.md C16's order:
`market open` → `trade buy ore 5 accepted` → `market close` → `docked` (beside the flight's order
and arrival lines, with `screen leave applied` before them) → `market open` → `trade sell ore 5
accepted`. One probe pair of `market open`/`market close` (21:17:34/21:18:40) precedes the run in
the log — the harness's own tap-map warm-up before the run proper, recorded here rather than
trimmed. Harness caveat: `screencapture` does not capture the market's SwiftUI overlay on this
setup (the AX tree and the log are the evidence; the docked screens do capture —
`mac-forge-docked-ax.txt`/`mac-forge-docked.png` show `Docked at Forge` after the run).

**iOS — NOT RUN, never "passing".** The same harness limitation phase 5 recorded for check 16's
ore leg now blocks the whole run, honestly recorded: every profitable commodity of the shipped
data (ore, metals, machinery, electronics) sits below the fold of the landscape market
(the reachable rows, water and food, lose credits on both routes — the shipped data has no
profitable route through them, as the headless check-9 tests pin), and the DeviceHub window's
synthetic-tap injection proved unreliable end to end — in five fresh sessions (including three
full simulator reboots and one DeviceHub restart) it accepted at most a handful of taps
(once: a scroll-drag, five button taps and one stepper increment; once: exactly one stepper
increment) before every further tap stopped reaching the app — taps verified dead by the log
(no `order`/`trade` lines) while the bridge's AX presses kept working. The pieces that did run
and are evidenced (`ios-run-logshow.txt`): the market opened on iOS five times
(`market open` 21:23:12, 21:25:57, 21:31:52, 21:34:55, 21:36:20), the amount stepper's + arrow
was driven once by a probe-verified tap (the display read 1), and the trade intent path itself is
proven on iOS by six `trade buy ore 0 accepted` lines (21:26:59–21:35:09, five tap-driven and one
bridge-`AXPress`-driven — legal 0-t no-ops, FR-008) plus the bridge's Trade and Back presses.
What was NOT run: the nonzero buy, the undock, the flight's world orders, the docking at Forge
and the sale — the world orders need the tap injection that dies, and no headless or bridge path
can order the ship. The tap map for the small-Dynamic-Type layout was re-derived per session
from pixel-measured control positions and probe-verified where a tap landed. The simulator's
content size was set to `small` for one attempt (making ore visible without scrolling — that
attempt's taps died too) and restored to `extra-extra-large` after; the app was terminated and
the simulator left booted, as this phase found it.

### Phase 7 structural checks (T023 — checks 14a–14c), 2026-12-14

**Check 14a (state fields, hold calls, overflow-checked arithmetic) — PASS.** Read
`Sources/SwiftSkySimulation/SimulationState.swift` and `Trade.swift` (the trade transition lives
in `Trade.swift`'s `SimulationState` extension, the `setOrder` precedent): `credits` (state line
63), `marketOpen` (70) and `tradeReceipt` (77) are plain stored `internal(set)` values — the
launch defaults 1,000 / closed / zero-receipt beside them; the buy calls `CargoHold.add` and the
sell `remove`, and the rule adds no hold rule of its own (it only reads `hold.free` and
`tons(of:)`, the hold's own API); the money arithmetic is overflow-checked and never wrapping —
the cost and proceeds through `multipliedReportingOverflow`, the grown wallet through
`addingReportingOverflow`, each rejected as `amountOverflow` (FR-009, R14). The one `&+` is the
receipt's `UInt64` `seq`, documented in the code as the honest failure for a documentably
unreachable trade count — the sequence counter, not money arithmetic (trade.md's recorded
reasoning; `record`'s comment). `undock()` (state line 174) clears `marketOpen` beside the
docked fact, and no other site writes the three fields.

**Check 14b (log lines instrumented, state and events unconditional) — PASS.** The
`grep -n "marketOpen\|tradeReceipt\|tradeRequested\|market open"` sweep over
`Sources/SwiftSkyPlatform/` and `Sources/SwiftSkySimulation/` returns three kinds of hit, each
where the contracts put it: the log lines themselves — `market open`, `market close` and the
`trade …` line — are written only in `Instrumentation.swift` (compiled only when
`SWIFTSKY_INSTRUMENTATION` is defined; the file's own header) and `TradeLogLine.swift` is wholly
`#if`-wrapped; the frame loop's noting of them (`FrameLoop.swift`'s `pendingTradeLines`) sits
inside `#if SWIFTSKY_INSTRUMENTATION` blocks with an `#else` that applies the transition
unconditionally, so a plain Release build applies every intent and logs none (trade.md C16,
C17); and the intents, transitions and snapshot fields — `SurfaceEvent.tradeRequested`, the
open/close cases, `ScreenSnapshot`'s and `ScreenModel`'s `marketOpen`/`tradeReceipt` fields,
`Trade.swift`'s transitions, `ScreenChannel`'s per-field publish check — are unconditional in
every build. No log-line write exists outside the instrumentation condition.

**Check 14c (the screen holds no strings, no logic) — PASS.**
`grep -n "String(" Sources/SwiftSkyPlatform/Screens/MarketScreen.swift` returns **zero**
hits: every user-facing string is a `UserFacingText` member (the row names through the loaded
commodity list, prices and hold facts through the model's published fields), and the screen
holds no trade logic — it posts exactly one intent per action (`closeMarketRequested`,
`tradeRequested` with its own direction, row index and amount), renders only model fields, and
the published receipt is the only thing that says what happened (FR-016, FR-017).

### Phase 7 allocation runs (T024 — check 22, 011's check 25 by "the method of SKY-3"), 2026-12-14, 21:40–21:50 CET

**Conditions (constitution III)**: Apple M1 Pro, macOS 27.2.1; instrumented Release built from
this branch's checkout via `./Scripts/build-instrumented.sh both` (the same build mode as T001's
baseline, built after this phase's loader reorder — a data-load-time change that never runs in
the frame loop); iPhone 18 Pro simulator `ACE9EC4D` (iOS 27.3), booted, the DeviceHub window
frontmost and the machine otherwise quiet (the baseline's own caveat — host-load blips were
that session's concurrent activity; none this time). Workload: 60-second runs; **market closed**
= no arguments, idle, no input — T001's exact workload; **market open** = `--debug-docked`, the
market opened from the docked screen, one accepted buy, then idle for the rest of the minute
(macOS: ore 3 t, synthetic `CGEvent` clicks on the app window — the first open-leg attempt
failed because the bare binary launched behind the harness and the first click only activated
the app; the recorded run launched through `open -n`, frontmost by construction; the failed
probe is disclosed here, not trimmed). iOS input rides the DeviceHub AX bridge's `AXPress`
(the harness limitation phase 6 recorded makes synthetic taps unusable; two probe runs were
spent discovering the bridge's button naming — `Amount, Increment` and `Description=Buy`, no
`AXIncrementor` role — before the recorded run; the probes' logs are not the evidence). Method:
the 011 quickstart's steps 1–5 — macOS read with persisted `log show` after the run, iOS with
live `log stream` (`log show` inside the simulator returns nothing on this machine, the
method's own note). Raw logs: `/tmp/sky53-p7-{mac,ios}-{closed,open}.log`; AX dumps
`/tmp/sky53-p7-ios-{open,after-buy}-ax.txt`.

- **macOS, market closed: PASS** — `allocation counter ready`, 61 summaries, **every one
  `allocs=0 allocframes=0 eventallocs=0`**, `mainworst=0.000000` in 54 (the rest are the launch
  window's own main-thread work, all in the first seconds: 36.378 ms once at launch, then
  6.225/4.148/2.822 ms, sub-ms after), `gfxallocs=1080`
  (9/frame), `dropped=0`, cumulative `mean=0.156 ms`, `worst=3.90 ms` against the 8.333 ms
  budget — not worse than T001's baseline (mean 0.219 ms, `worst=29.373`/`dropped=9`, both
  host-load blips of that session).
- **macOS, market open (ore 3 t bought): PASS** — 62 summaries; the persisted log reads
  `market open` (21:43:47.587) then `trade buy ore 3 accepted` (21:43:55.420); **every summary
  but the harness's own input frame reads `allocs=0 allocframes=0`**; the single
  `allocs=6 allocframes=1` summary is the click frame (`dropped=1`, `mainworst=18.871`) — 024's
  harness-click precedent, the OS's click handling, not market work; the two intent-applying
  summaries (the open and the buy) read `eventallocs=1` — the drain's event-queue copy,
  reported apart from the frame's own allocations exactly as 011's check 10 recorded. Frame
  times: cumulative `mean=0.227 ms` (launch and click frames included), steady summaries
  0.16–0.25 ms, `worst=13.29 ms` — the click frame itself; within budget and not worse than the
  baseline under the same conditions.
- **iOS simulator, market closed: PASS** — 21 summaries; the first is the launch burst
  (`allocs=30 allocframes=4 eventallocs=4583`, T001's shape: 32/4470), **every later summary
  `allocs=0 allocframes=0 eventallocs=0`**, `mainworst=0.000000` in 19 of the 21 with the two
  launch-window summaries at 13.627/61.111 ms (the launch burst's own main-thread work, the
  first seconds of the run), `dropped=0`, final `mean=0.216 ms`, `worst=12.65 ms` against the
  16.667 ms budget, `gfxallocs=3360` (56/frame).
- **iOS simulator, market open (water 1 t bought): PASS** — 20 summaries; the first is the
  launch burst (`allocs=31 allocframes=4 eventallocs=4512`, `dropped=1` — the launch frame, the
  baseline's exact shape: 32/4470, `worst=22.09` there, `21.22` here), then **every summary but
  the two intent applications reads `allocs=0 allocframes=0`**; those two (the open and the
  buy) read `eventallocs=1`, reported apart as on macOS. The persisted stream reads
  `market open` (21:49:06.014) then `trade buy water 1 accepted` (21:49:11.397), and the bridge
  published `Credits: 988`, `Hold: 1 / 20 tons, 19 free`. Final `mean=0.221 ms`,
  `worst=21.22 ms` (the launch frame), within budget and not worse than the baseline.

**SC-005, FR-017, FR-018 hold**: `allocs=0 allocframes=0` on every summary of both closed runs
and every non-input summary of both open runs — the market's open screen, its rows and its
change-driven per-field publishing (025's channel, measured open and closed as the task names)
add no measurable allocation to the frame loop on either platform. **Uncertainty, honestly
named**: single runs per configuration (the bundle's standing caveat); the open runs'
cumulative means include launch and input frames, so the closed/open comparison rests on the
steady summaries — macOS ~0.16 ms closed and ~0.16–0.23 ms open steady, iOS ~0.22 ms both —
against the baseline's steady state; the iOS input rides the AX bridge rather than the OS
event path (the alternative is the harness limitation phase 6 recorded), so the macOS
click-frame's small `allocs=6` has no iOS counterpart to compare — the intent applications
themselves, `eventallocs=1` on both platforms, are the exercised path.

### Phase 7 ride-along: the loader's `duplicateStation` case pinned (2026-12-14)

Phase 6's recorded finding — the covered set consuming a station's id before the duplicate
guard, making `duplicateStation` unreachable and a duplicated table misreport
`unknownStation` (whole-file rejection either way) — was fixed as this phase's ride-along:
`StationMarketData.init(decoding:)`'s guards reordered (the built-tables map checked before the
covered set), so a duplicated table now reports `duplicateStation`, and the case pinned in
`StationMarketDataTests` (one test, `duplicateStation`; the suite is 16 tests). C2's taxonomy
holds for every crafted broken file now; no behaviour change for any well-formed market.

### Phase 8 final verification (T026 — checks 1, 2 and the ten-pass determinism run), 2026-12-14, 21:45–21:55 CET

**Check 1 (`./Scripts/verify.sh`) — PASS.** Run on this phase's checkout (HEAD `a651ae9`, phase
7's commit — phase 8 changes documentation only, so the code verified is the final code): exit 0,
**VERIFICATION PASSED — all stages green** — the design-file identity checks (ship sprite, the
three body sprites, both app icons, the app version's one source), the layer-boundary
`swift build`, the headless `swift test --build-system swiftbuild` with its metal-device guard
(PASS: tests create no Metal device, queue, buffer or texture), both app targets
(`xcodebuild swiftSky (macOS)`, `xcodebuild swiftSky (iOS)`), and the Release-instrumentation
split — **PASS** instrumented macOS build carries the instrumentation, **PASS** plain Release
carries none (001 check 27). No `warning:` line outside verify.sh's one documented exempt
swiftbuild diagnostic (the resource-bundle `missing creator for mutated node` toolchain wart,
`KNOWN_BUILD_SYSTEM_WARNING`, recorded with its upstream link in the script and 001's quickstart
check 28 — a build-system diagnostic, not a code warning; the gate itself filters exactly it and
passed). Raw run log: the session's verify output (all stages PASS, the summary line above).

**Check 2 and the ten-pass determinism run — PASS, 10 identical runs.** `swift test
--build-system swiftbuild` ten consecutive runs on the same checkout, every one exit 0 with the
identical summary: **596 tests passed, 0 failed** per run — 270 in `SwiftSkySimulationTests`
(19 suites), 159 in `SwiftSkyRenderingTests` (15 suites), 167 in `SwiftSkyPlatformTests`
(27 suites) — against T001's baseline of 522 (221 + 159 + 142): **74 new tests**, the rendering
suite's 159 untouched. No failure marker in any run; the only `warning:` line in each run's log
is the same documented exempt swiftbuild diagnostic, no compiler or code warning. Raw logs:
`/tmp/sky53-p8-test-1.log` … `/tmp/sky53-p8-test-10.log`.

**SC-006 (the siblings' suites unchanged) — PASS.** The ten runs include 022's, 004's, 006's
and 010's suites passing; the feature's diff touches none of their test files. The only changes
beside the new suites are additive and named: the shared `StateBits.swift` helper gained the
market's fields (credits, the receipt's whole value, the market-open flag — so every
whole-state comparison covers them, 004 SC-001's own instrument), 024's `StarSystemTests`
expects the designed additive Forge row (024's suite pins the shipped file; the row is the
point of its data-not-code design, T003), 027's `TradeEntryTests` applies the real market-open
transition in place of its built-in interim no-op (the seam the suite was shaped for), and the
allocation-counter suite gained the market-snapshot build-and-compare measurement
(quickstart check 12's allocation half, measured where the process-wide hook may install).

### Phase 8 acceptance audit (T027 — the final diff against spec.md's FR-001–FR-018, SC-001–SC-006 and plan.md's Constitution Check), 2026-12-14

**The diff audited**: `0c88012` (the pre-feature baseline, T001's HEAD) → `a651ae9` (phase 7)
— 32 files, +4,527/−154; phase 8 adds documentation only (`CLAUDE.md`, this file,
`tasks.md`). The diff matches plan.md's Project Structure file for file —
`StationMarketData.swift`, `Trade.swift`, `Resources/market.json`, `TradeRequest.swift`,
`TradeLogLine.swift`, `Screens/MarketScreen.swift`, the six new/extended test suites,
`Package.swift`'s exactly one `.copy("Resources/market.json")` line — with `Scripts/verify.sh`
and `Scripts/build-instrumented.sh` untouched (no diff) and the rendering layer untouched (no
diff, zero files). The changes outside the plan's tree are each recorded where they happened:
`DockedScreen.swift` (Leave's Escape shortcut gated on the market flag — the C10 violation
check 21's device run caught and fixed), `Instrumentation.swift` (the trade log lines' write
site, inside the instrumentation condition), 024's `star-systems.json` (the designed additive
Forge row), and the four test-file changes the SC-006 paragraph above names.

**Per requirement — the checks actually run and their observed results.** "Headless" below is
`swift test --build-system swiftbuild` (this phase's ten-pass run); "device" is the recorded
phase 5–7 evidence above.

- **FR-001** (fixed per-station prices from bundled data, keyed by 024's station ids) — **PASS**:
  check 2 headless (the shipped file loads, both stations covered, `buy > sell`); read at
  launch on `GameSurfaceView`'s load path, held once by the frame loop (structural read 14a/14b).
- **FR-002** (validated whole, named error, no partial data) — **PASS**: check 3 headless — every
  crafted broken file throws its matching `MarketDataError` (the `duplicateStation` case pinned
  after the phase-7 fix), no value a caller could hold.
- **FR-003** (a profitable route by design of the data, never a load rule) — **PASS**: check 9
  headless (`shippedRouteGainsStrictly`, ore 34/45) and check 2's second half (a well-formed
  no-route market loads).
- **FR-004** (the wallet on the state, 1,000 at launch, moved only by trades, never negative) —
  **PASS**: check 8 headless (generated sequences, wallet never negative), 14a's read (the only
  write sites are the trade rule's), wallet 1,000 observed on both platforms (check 15).
- **FR-005** (atomic, one commodity/direction/amount, no partial fills) — **PASS**: checks 4–8
  headless (rejections leave the state bit-for-bit unchanged, `StateBits` whole-state compares).
- **FR-006** (the buy rule) — **PASS**: checks 4–6 and 11 headless (exact maths, every boundary,
  every rejection, the pinned check order); device: macOS check 16 PASS (ore 3 t), iOS check 16
  PASS on the water-1-t case — the ore-3-t case itself is macOS-only evidence (the recorded
  below-the-fold/tap-injection deviation).
- **FR-007** (the sell rule) — **PASS headlessly** (checks 5, 6 and 8: the stock-exact boundary,
  overflowing proceeds, the invariants); device: macOS check 18 PASS (sell 5 t ore, +225
  credits). **The iOS sell leg is unverified** — check 18's iOS run did not reach a sale
  (below), recorded as unverified, never as passing.
- **FR-008** (a 0-ton trade succeeds and changes nothing) — **PASS**: check 7 headless; six
  `trade buy ore 0 accepted` lines observed on iOS (check 18's evidence).
- **FR-009** (invariants after every trade; overflow rejected, never wrapped) — **PASS**: checks
  6 and 8 headless (crafted overflowing prices, sell-proceeds wallet overflow); 14a's read
  (`multipliedReportingOverflow`/`addingReportingOverflow`; the one `&+` is the receipt's
  `UInt64` seq, documented in code as the honest failure for a documentably unreachable count).
- **FR-010** (applied against the state as it stands; the hold's rules last word) — **PASS**:
  the stale-screen double-tap test headless (two identical buys, the second `notEnoughCredits`);
  14a (the buy calls `CargoHold.add`, the sell `remove`; no new hold rule).
- **FR-011** (not-docked rejection; the docked station's prices) — **PASS headlessly**:
  `MarketStateTests` and `TradeTests` (docked planet, undocked, empty market →
  `notDockedAtStation`, unchanged). The rejection is not directly provoked on device — it is
  unreachable through the screen while docked (by construction, C10/C11); the headless evidence
  stands.
- **FR-012** (management screen over the surface, opened only by Trade, back to the docked
  screen, closed by undock) — **PASS**: device checks 15 and 21 on both platforms (opened from
  Trade, Back/Escape closes to the still-open docked screen, the ship stays docked; the
  Escape/Leave bug found and fixed). **One leg headless-only**: the undock-while-open clear of
  `marketOpen` is pinned by `MarketStateTests` (C12) but was not observed on device — both device
  runs closed the market by Back before Leave.
- **FR-013** (rows: name, both prices distinguishable by wording, tons held; wallet and hold
  once) — **PASS**: check 15 on both platforms (the bridge listed the full labelled market on
  iOS, both prices read differently by wording, no colour state exists at all).
- **FR-014** (whole tons per row, exactly one buy or sell per action) — **PASS**: device macOS
  (stepper-driven amounts, one log line per action); on iOS the path is proven (one
  probe-verified stepper increment, one trade line per tap) — the amount control itself is a
  stepper, which cannot produce a negative or non-integer amount (R11).
- **FR-015** (named rejection message, never silent; refresh within the next publish) —
  **PASS on macOS** (check 17: all three messages shown, wallet and hold unchanged; check 16:
  refresh within ~1 s). **UNVERIFIED on iOS**: check 17 was not run on iOS (the same
  reachability limitation as check 16's ore leg) — the message path is headless-tested
  (`MarketTextTests` C13, the receipt's publish `ScreenSnapshotMarketTests` C3) but the shown
  message on iOS is recorded as unverified, never as passing.
- **FR-016** (platform UI rules; every string in the catalog) — **PASS with named unverified
  legs**: strings headless (check 13: every member resolves, every user-reachable rejection
  maps to a message; 14c: zero `String(` hits in the screen; the diff touches no rendering
  file, so the rendering layer holds no market wording). VoiceOver macOS PASS (check 19, with
  p3's standing announcement caveat); iOS half PASS (the bridge lists every labelled element;
  the hidden flag is not surfaced by the iOS bridge — p3's standing caveat 2 — the surface's
  non-reachability rests on the tested tap mapping plus the isolation, re-verified: taps on
  the open screens produce no `order` lines). Dynamic Type's largest size: PASS on iOS
  (check 20); **macOS's largest-size leg unverified** (no harness-settable system text size —
  027's standing caveat; the evidence is the iOS leg plus the platform text styles by
  construction). **The iPad Split View ⅓ leg unverified** — not attempted (027's recorded
  DeviceHub limitation), never passing.
- **FR-017** (data only through 025's channel, one way; intents only through the queue) —
  **PASS**: check 12 headless (cadence classification, the seq publish rule, rows built only
  while open, allocation-free build and compare); 14c (the screen posts intents and renders
  model fields only, never mutates state).
- **FR-018** (trade logic on intents, never per tick; zero allocations with the market open,
  frame times within budget) — **PASS**: check 22 on both platforms, market closed and open —
  `allocs=0 allocframes=0` on every summary of both closed runs and every non-input summary of
  both open runs; the tick untouched and every log-line write inside the instrumentation
  condition (14b's grep sweep); frame times within budget and not worse than T001's baseline.

**Per success criterion**:

- **SC-001 — PASS**: check 1 (`verify.sh` all stages green) and the ten-pass run (596 tests,
  0 failed, 10 identical), this phase's evidence above.
- **SC-002 — PASS**: check 8's generated sequences (interleaved accepted and rejected trades:
  wallet never negative, 022's hold invariants hold, every rejection bit-equal).
- **SC-003 — PASS**: checks 2, 3 and 9 against the data as shipped (every station covered,
  `buy > sell`, same-station round trip loses strictly, the Cradle→Forge ore route gains
  strictly; a bad data edit fails the loader's tests, not the launch).
- **SC-004 — PASS on macOS, UNVERIFIED on iOS.** macOS: the full run end to end (check 18 —
  buy 5 t ore at Cradle, fly, dock at Forge, sell, 1,055 > 1,000; the log's intent order), the
  screen operable (checks 15–17, 19–21). iOS: **the full trade run is unverified** — the
  nonzero buy, the undock, the flight's world orders, the docking at Forge and the sale were
  not run: the DeviceHub window's synthetic-tap injection dies after at most a handful of taps
  (phase 6's five-session record), and no headless or bridge path can order the ship; the
  pieces that did run (market opened, a stepper increment, six 0-t accepted trade lines, Back)
  prove the intent path, not the run. Check 17 (rejections) and check 16's ore-3-t case are
  likewise unverified on iOS. Marked unverified, never passing.
- **SC-005 — PASS**: check 22's four runs (both platforms, market closed and open) against
  T001's same-conditions baseline; the single-run uncertainty is named in that section.
- **SC-006 — PASS**: the ten runs include the siblings' suites passing unchanged (the SC-006
  paragraph above names the four additive test-file changes, none of them 022's, 004's, 006's
  or 010's suites).

**plan.md's Constitution Check, re-evaluated against the landed code and this record** (the
gate's "re-check after Phase 1 design", now against the final diff; constitution v1.2.0):

- **I. Architecture Discipline — PASS**: the wallet, flag and receipt are logic-layer stored
  values; the trade rule lives in `Trade.swift` beside the state it extends; the market data
  is loaded once and handed to the frame's context; the screen reads only the model and posts
  only intents (14c); the rendering layer is untouched in the diff.
- **II. Test Coverage Discipline — PASS**: 74 new headless tests over the maths, every
  rejection, the boundaries, the overflow, the data rules and the transitions; the visual,
  VoiceOver and platform behaviour recorded in this quickstart with its unverified legs named.
- **III. Performance & Resource Efficiency — PASS**: check 22's comparable before/after
  evidence on both platforms, open and closed; the tick untouched (14b).
- **IV. Accessibility & Platform UX — PASS with unverified legs**: the implementation is
  built to the principle (labels in visual order, prices by wording, announced rejections,
  text styles, fixed-width digits), and the verified legs are recorded above — but the macOS
  largest-Dynamic-Type leg, the iPad Split View leg, the iOS rejection display and the iOS
  full-run operability are **unverified**, carried as unverified and not as passing.
- **V. Simplicity & YAGNI — PASS**: every Complexity Tracking row landed as recorded (the
  receipt with its `seq`, one log line per applied market intent, the second station as a
  data row, the second `Foundation` file); nothing speculative was added (no baskets, no price
  history, no dynamic prices).

**The audit's verdict**: FR-001–FR-006, FR-008–FR-014, FR-017 and FR-018 verified as recorded
above; FR-007's device sell leg, FR-012's undock-while-open device leg, FR-015's iOS message
display and FR-016's macOS-largest-size / iPad-Split-View legs are **unverified** (headless or
macOS evidence stands where it exists); SC-001–SC-003, SC-005 and SC-006 PASS; **SC-004 is
verified on macOS and unverified on iOS**. The ticket's done-when on both platforms is
therefore not fully evidenced: the honest record for the orchestrator is "verified on macOS,
headless-verified throughout, with the iOS full-run leg unverified through the recorded harness
limitation" — never marked passing.


