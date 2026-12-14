# Implementation Plan: Station Market

**Branch**: `sky-53-station-market` (spec number 028; the bundle's shared branch is
`sky-49/model-a-star-system-with-planets-and` — every SKY-48 ticket rides it; nothing is created or
switched here) | **Date**: 2026-12-14 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `/specs/028-station-market/spec.md`

## Summary

The game gains its money loop. Each station quotes two fixed prices per commodity — a buy price
(what the player pays the station per ton) and a sell price (what the station pays the player) —
loaded once from a new bundled `market.json` into a validated `StationMarketData` value, strictly
`buy > sell` per commodity per station so no same-station round trip can profit, and tuned so at
least one profitable route exists between the launch system's two stations (the data file gains
its second station, an additive row in specs/024's settled format). The player gains a wallet —
one whole-credit value on `SimulationState`, 1,000 at launch — and the logic layer gains the
atomic trade rule: docked at a station, whole tons, overflow-checked `tons × price` against the
wallet and the hold, applied whole through the hold's existing add/remove or rejected with a
named reason that changes nothing but a receipt. The docked screen's Trade entry (027's
open-market intent) opens the market screen — a SwiftUI management screen over the surface — one
row per commodity with both prices, tons held, an amount control and Buy/Sell actions; data
reaches it through 025's snapshot channel (market fields additive, allocation-free, published
change-driven at the open-state/data split) and the trade intents travel back through the same
one-way event queue, each applied at the drain in posted order and logging one line in
instrumented builds.

**Technical approach** (decision record in [research.md](./research.md)):
- **The wallet and state** (R1, R5, R6): `credits: Int`, `marketOpen: Bool` and a
  `tradeReceipt` (with a per-trade `seq`) on `SimulationState` — plain values, ~56 new bytes, no
  heap; `marketOpen` is opened only by 027's intent while docked at a station, closed by the
  back intent and cleared inside 026's undock transition.
- **The market data** (R2, R3, R14): `StationMarketData` from
  `Resources/market.json` (declared in `Package.swift` beside `commodities.json`), validated
  whole against the shipped commodity list and the systems data's station ids — every station
  covered, every commodity priced once, positive, `buy > sell` — with `MarketDataError` naming
  the broken rule; a launch-time failure logs once and runs without a market (022's precedent).
- **The trade rule** (R4): `SimulationState.trade(_:commodity:tons:market:)` — one fixed check
  order (station → negative → unknown → overflow → space/stock → credits), overflow-checked
  arithmetic, applied through `CargoHold.add`/`remove` so 022's rules stay the last word;
  rejections leave wallet and hold bit-for-bit unchanged.
- **The intents** (R7, R8): `openMarketRequested` (027's hand-off case), `closeMarketRequested`
  and `tradeRequested(TradeRequest)` on `SurfaceEvent`, applied at the drain like move orders;
  each applied intent logs one line in Debug/instrumented builds (025 FR-010's settled rule —
  the one evidence-based correction this planning pass makes to the spec's clarify assumptions).
- **The screen and channel** (R9–R11): market fields added to 025's snapshot and model
  (`InlineArray` rows, no strings, built only while open), the receipt a data field whose `seq`
  makes repeated rejections publishable; `MarketScreen` in `Screens/`, 027's full-scene pattern,
  all wording through `UserFacingText` + the catalog, reasons crossing as values.

## Technical Context

**Language/Version**: Swift 6.4, Swift 6 language mode, strict concurrency (`Package.swift`,
`layerSettings`); SwiftUI for the market screen (001 FR-007a); `InlineArray` is the standard
library's fixed-capacity array (nothing in the repo declares it; the simulation target
typechecks with no dependency but the stdlib — research R9).

**Primary Dependencies**: none new. The logic layer's only `Foundation` file stays `Commodity.swift`
plus the new market loader's file (the 022 precedent, one `Bundle.module`/`JSONDecoder` site);
`Package.swift:70` gains `.copy("Resources/market.json")`. No third-party package.

**Storage**: bundled data files — 022's `commodities.json`, 024's systems data, and the new
`market.json`; no save/load (SKY-57).

**Testing**: Swift Testing, headless, in `SwiftSkySimulationTests` (three new suites) and
`SwiftSkyPlatformTests` (request, snapshot fields, log format, strings), run by
`./Scripts/verify.sh` — the single checked-in command, a required CI check on every pull request
(the remote exists; the v1.2.0 CI clause is satisfied and recorded in Complexity Tracking).

**Target Platform**: iOS 26+ and macOS 26+. Unchanged.

**Project Type**: cross-platform game: three layer targets plus two Xcode app targets. The market
screen's source lives only in `Sources/SwiftSkyPlatform/Screens/` (001 FR-007a's audit
boundary, 001 check 41).

**Performance Goals**: 001's frame budget; 011's check 25 — `allocs=0` on frames without input
with the market open and closed (SC-005). The market's only per-frame work is the candidate
snapshot's integer fields and their comparison, allocation-free; the publish hop stays outside
the counted stretch (025 FR-006's stated pick); trade application runs at the drain on event
frames (under `eventallocs=`, 011 FR-004). The simulation tick does not touch the market at all
(FR-018).

**Constraints**:
- **Atomicity**: a trade applies whole or not at all; a rejection leaves wallet and hold
  bit-for-bit unchanged — only the receipt moves (SC-002's exact scope, research R6).
- **Exactness**: credits and tons move by exactly `tons × price`, whole numbers, overflow
  rejected never wrapped (FR-009); prices validated positive with `buy > sell` at load (FR-002).
- **One-way flow**: the screen never mutates state; intents through the queue, data through the
  snapshot (FR-017, Principle I).
- **Bounds**: ≤16 commodities per table (`CommodityList.maxCommodities`), ≤128 station tables,
  16 snapshot rows — the hot path keeps a worst case (025 FR-002).

**Scale/Scope**: 2 new logic-layer source files (`StationMarketData.swift`, the trade types and
transitions beside `SimulationState`), 1 new data file; 1 new platform screen
(`Screens/MarketScreen.swift`), `TradeRequest` + the three `SurfaceEvent` cases + the log value;
snapshot/model fields added to 025's channel; 1 additive data row in 024's systems file (the
second station, research R3); 3 new simulation test suites and 3 extended platform ones;
`CLAUDE.md` gains the market's entry. The 022/004/006/010 tests must pass unchanged (SC-006).

## Constitution Check
*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

Evaluated against `.specify/memory/constitution.md` v1.2.0.

### Initial evaluation (pre-design)

| Principle | Gate | Status |
|-----------|------|--------|
| I. Architecture Discipline | Layers separate; unidirectional flow; one shared immutable frame context | **PASS**. The wallet, the market-open flag, the receipt and the trade rule are logic-layer values and transitions (the `setOrder` precedent, `SimulationState.swift:54`) with no rendering or platform import; the market data is loaded once on the launch path and handed to the frame's context like the commodity list (024's clarification), so the drain's apply and the snapshot build read one immutable value; the screen reads only the model and posts only intents (025's channel); the rendering layer gains nothing. |
| II. Test Coverage Discipline | Tests for non-trivial logic and boundaries; headless; single command; CI | **PASS**. The trade maths, every rejection, the exact boundaries (wallet-exact, space-exact, stock-exact), overflow, the data validation rules and the state transitions are all headless logic with no GPU need (quickstart checks 3–13). The numeric contract is bounded and defensible: validated prices, overflow-checked operations, tests at the documented limits (research R14). The screen's visual and accessibility behaviour is exempt-only with recorded quickstart scenarios (checks 15–21). `./Scripts/verify.sh` is the single command, a required CI check. |
| III. Performance & Resource Efficiency | Frame budget; no hot-path allocation; comparable before/after evidence | **PASS**. The tick never touches the market (FR-018); the per-frame additions are integer snapshot fields compared without allocating (025 FR-002), built only while the market is open; the publish hop stays outside the counted stretch (025 FR-006's pick — this feature adds fields, not a second hop). Before/after: 011's check 25 and frame times, market open and closed, same instrumented build, workload and method (quickstart check 22, SC-005). |
| IV. Accessibility & Platform UX | Dynamic Type, VoiceOver, contrast, HIG, reduced motion | **PASS**. The market screen is non-gameplay UI under Principle IV: labelled rows and actions in visual order, prices told apart by wording never colour, announced rejection messages, Dynamic Type to the largest size, Split View widths, macOS keyboard focus and Escape-for-Back (contracts/market-screen.md C6–C10). No animation, so reduced motion has nothing to reduce (027's precedent). |
| V. Simplicity & YAGNI | Simplest solution; no speculative abstraction | **PASS**. No dynamic pricing, stock levels, baskets or price history (SKY-69's); one trade event case with a direction field rather than two; one more `Bool` beside 026's docked flag rather than a screen-state enum; no second channel or screen framework — fields added to 025's existing one. The one structural addition, the trade receipt, is justified in Complexity Tracking. |

**Gate result: PASS.** Proceed to Phase 0.

### Post-design re-evaluation (after Phase 1)

| Principle | Status after design | Change from initial |
|-----------|--------------------|---------------------|
| I | **PASS** | Strengthened. The receipt keeps even rejection feedback inside the logic layer's single owner of truth (R6): the loop keeps no UI-facing state beyond 025's last published snapshot, and the screen never decides a trade outcome. The market data crosses the drain as the same immutable value the snapshot build uses — one context, both consumers (constitution I's constructed-once rule). |
| II | **PASS** | Strengthened. The check order is pinned (trade.md C10) so every rejection is deterministic and testable; the receipt's `seq` makes repeated rejections a testable publish change, not a swallowed one (market-screen.md C3); the shipped-data tests pin the profitable route against the file as shipped, so a bad data edit fails `verify.sh` (quickstart check 9). |
| III | **PASS** | Unchanged. R12 names the only per-frame work and its measurement; the state grows ~56 bytes, copied once per frame as before, still nothing on the heap. |
| IV | **PASS** | Unchanged. R11 keeps 027's full-scene pattern and its a11y guarantees; Escape activates Back, never Leave, so dismissing the market cannot undock the ship (market-screen.md C10). |
| V | **PASS** | R4 rejects a platform-owned rule and a separate wallet entity; R9 rejects a second channel and strings-in-rows; R10 rejects widening 025's on-frame publishing for the receipt (a contract change for no need). The second station is a data row, not code (R3). |

**Gate result: PASS.**

## Project Structure

### Documentation (this feature)

```text
specs/028-station-market/
├── plan.md              # This file
├── research.md          # Phase 0 output: decision record R1–R14
├── data-model.md        # Phase 1 output: the market data, wallet, trades, snapshot, screen
├── quickstart.md        # Phase 1 output: validation guide, checks 1–22
├── seams.md             # Implementation-time working note: the reconciled sibling seams
│                        #   (created by tasks.md's T002 — names what 024–027 landed)
├── contracts/
│   ├── market-data.md   # StationMarketData, MarketPrices, loading and validation C1–C6
│   ├── trade.md         # SimulationState extensions, TradeRequest, events, log lines C1–C17
│   └── market-screen.md # Snapshot fields, model, MarketScreen, strings C1–C13
├── checklists/
│   └── requirements.md  # Spec quality checklist (from /speckit-specify, re-validated)
└── tasks.md             # Phase 2 output (/speckit-tasks, NOT created here)
```

### Source Code (repository root)

```text
Sources/
├── SwiftSkySimulation/
│   ├── StationMarketData.swift      # NEW: MarketPrices, MarketDataError, the loader
│   │                                #   (the logic layer's second Foundation file, 022's pattern)
│   ├── Trade.swift                  # NEW: TradeDirection, TradeOutcome, TradeRejection,
│   │                                #   TradeReceipt, SimulationState.trade/openMarket/closeMarket
│   ├── SimulationState.swift        # CHANGED: + credits, marketOpen, tradeReceipt (stored values)
│   └── Resources/
│       └── market.json              # NEW: the two stations' price tables (data-model.md)
├── SwiftSkyRendering/               # unchanged — the market draws nothing in the world
└── SwiftSkyPlatform/
    ├── TradeRequest.swift           # NEW: the posted value + apply(to:market:) (MoveOrderRequest's
    │                               #   pattern)
    ├── SurfaceEvent.swift           # CHANGED: + openMarketRequested, closeMarketRequested,
    │                               #   tradeRequested(TradeRequest) (027 FR-006's hand-off case)
    ├── TradeLogLine.swift           # NEW (instrumented bodies): the noted value, written after
    │                               #   the counted stretch (OrderLogLine's pattern)
    ├── FrameLoop.swift              # CHANGED: apply the three cases at the drain; build the
    │                               #   market's snapshot fields in the change check
    ├── ScreenSnapshot.swift etc.    # CHANGED: 025's snapshot and model gain the market fields
    │                               #   (whichever files 025's implementation lands)
    ├── UserFacingText.swift         # CHANGED: + the market's members (title, labels, actions,
    │                               #   rejection messages)
    ├── Resources/Localizable.xcstrings  # CHANGED: + the market's keys, English only
    └── Screens/
        └── MarketScreen.swift       # NEW: the market management screen (001 FR-007a)

024's systems data file         # CHANGED (one additive row; the path comes from tasks.md's
                                    #   T002(a) reconciliation): the launch system's second
                                    #   fixed dockable station (research R3 — 024's settled
                                    #   format, its contracts untouched)

Package.swift                        # CHANGED: + .copy("Resources/market.json")

Tests/
├── SwiftSkySimulationTests/
│   ├── StationMarketDataTests.swift # NEW: load, validation rejections, shipped-data coverage
│   ├── TradeTests.swift             # NEW: the maths, boundaries, rejections, overflow,
│   │                                #   invariants, receipt, same-station loss, shipped route
│   └── MarketStateTests.swift       # NEW: open/close transitions, planet case, undock clears
└── SwiftSkyPlatformTests/
    ├── TradeRequestTests.swift      # NEW: the pure mapping (MoveOrderRequestTests' pattern)
    ├── ScreenSnapshot+MarketTests.swift # NEW/EXTENDED: the market fields' cadence rules,
    │                                #   the seq publish rule, allocation-free build/compare
    └── MarketTextTests.swift        # NEW: catalog keys resolve; rejection reasons map to
                                     #   messages

CLAUDE.md                            # CHANGED: the market's entry in the layer map
```

**Structure Decision**: the existing one-file-per-concept layout is kept. The market's *rules* go
in the logic layer beside the state they extend (`Trade.swift`, the `setOrder` precedent), its
*data* beside the commodity list (`StationMarketData.swift`, the `CommodityList` precedent), its
*posted value* beside the move order request (`TradeRequest.swift`), its *screen* under `Screens/`
(001 FR-007a's audit boundary), and its *fields* inside 025's existing snapshot and model — no
second channel, no screen framework, no new directory. The second station is a row in 024's data
file, exactly what "data, not code" (024 FR-006) exists to allow.

## Complexity Tracking

> The Constitution Check passes; the rows below record what the check and the constitution ask to
> be recorded, none of which is an unjustified violation.

| Item | Why Needed | Simpler Alternative Rejected Because |
|------|------------|-------------------------------------|
| The trade receipt (with `seq`) as `SimulationState` state (Principle V: UI-facing state beyond the wallet and hold) | FR-015 requires every rejection shown by name, and the channel is the only path to the screen (025 FR-011); change-driven publishing would swallow a repeated identical rejection, so the `seq` is what makes the second "not enough credits" visible. The receipt is the minimum state that satisfies both, and it keeps the screen owning nothing (R6). | The loop keeping the last outcome beside the last published snapshot: 025 FR-001 forbids UI-facing loop state beyond the published snapshot, and FR-008 puts screen-affecting state in the logic layer — the alternative creates a second owner of truth. |
| One log line per applied market intent (correcting the spec's clarify assumption of "no log lines") | 025 FR-010 is a settled MUST over *every* applied screen intent; the market's open, close, buy and sell cases are screen intents, so they inherit it — and the quickstart's device checks read trades from the log. Recorded in the spec's Clarifications (corrected 2026-12-14) and the checklist notes (research R8). | Logging only rejections, or nothing: both break a settled sibling contract, and the accepted trade's line is the evidence that an intent reached the state. Not a violation — a correction of an assumption the sibling's final text contradicts. |
| A second station row in 024's launch-system data (a sibling spec's shipped file edited by this feature) | FR-003 requires ≥2 stations with a profitable route and SC-004 requires the run flyable — without jumping (SKY-55), both stations must live in the launch system. 024 FR-006 is a must-contain minimum, its bounds hold (5 bodies of ≤16), and adding the row needs no code — the edit is the point of 024's data-not-code design (R3). | Two stations in different systems of the file (satisfies FR-003's letter, unflyable until jumping) — the ticket's done-when is a run on device, not a data-shape test. |
| `SwiftSkySimulation` gains a second `Foundation` file (the market loader) | 022's rule is "one file that imports Foundation" as a fact of `Commodity.swift`, not a principle; the bundled-data pattern needs `Bundle.module` + `JSONDecoder` in the loader too, and keeping it in one file preserves the spirit (all JSON I/O in two named files, no other Foundation import anywhere in the layer). | Routing the market through `CommodityList`'s file: 024's systems data already forces a second bundled resource regardless, and conflating three files' validation in one type couples the market to the commodity list's error surface for no saving. |
| **CI status, recorded per Principle II v1.2.0**: the repository HAS a remote and CI IS wired | `./Scripts/verify.sh` runs as the required `verify` check on every pull request (spec 018, the SKY-102 ruleset), so it gates merges; this plan's tests join it. The absence-of-CI record the v1.1.0 era required is obsolete. | Not a violation — the clause is satisfied; recorded because the constitution asks the plan to state it, and CodeQL/dependency-review also run (they do not scan the JSON data files, which is where this feature's content risk lives — caught by the loader's tested validation instead). |
