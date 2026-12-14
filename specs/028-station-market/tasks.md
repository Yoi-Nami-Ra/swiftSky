# Tasks: Station Market

**Input**: Design documents from `/specs/028-station-market/`

**Prerequisites**: plan.md, spec.md, research.md, data-model.md, contracts/market-data.md,
contracts/trade.md, contracts/market-screen.md, quickstart.md

**Tests**: Required (Principle II, v1.2.0). The trade maths, every rejection, the exact
boundaries, the overflow rule, the data validation rules and the state transitions are
non-trivial logic — each gets headless tests covering nominal behaviour, the changed contract's
boundaries and failure cases, and the documented numeric limits (research R13, R14). Test-first is
recommended, not mandated. The screen's visual, accessibility and platform behaviour is what unit
tests cannot prove — those get quickstart validation tasks that record the platform, scenario and
observed outcome (quickstart checks 15–22).

**Organization**: tasks are grouped by user story, so that each story can be implemented and
validated on its own. One ordering note: US4 (the screen, P2) precedes US3 (the route, P2) — the
same priority, but the route's on-device validation exercises the market screen, so the screen
lands first and both stories stay independently testable (US3's headless part does not need it).

## Format: `[ID] [P?] [Story] Description`

- **[P]**: can run in parallel (different files, no dependency on an incomplete task)
- **[Story]**: which user story the task belongs to (US1–US5)
- Paths are relative to the repository root. `R<n>` refers to research.md, `C<n>` to the
  contracts file that defines it, `check <n>` to quickstart.md.

## Path Conventions

- The market's rules live in `Sources/SwiftSkySimulation/Trade.swift` (new) and its data in
  `Sources/SwiftSkySimulation/StationMarketData.swift` (new) plus
  `Sources/SwiftSkySimulation/Resources/market.json` (new, declared in `Package.swift` beside
  `commodities.json`); the wallet, the market-open flag and the receipt extend
  `Sources/SwiftSkySimulation/SimulationState.swift`.
- The posted value is `Sources/SwiftSkyPlatform/TradeRequest.swift` (new, the `MoveOrderRequest`
  precedent); the event cases extend `Sources/SwiftSkyPlatform/SurfaceEvent.swift`; the drain and
  the launch loading are in `Sources/SwiftSkyPlatform/FrameLoop.swift` and
  `Sources/SwiftSkyPlatform/GameSurfaceView.swift`; the log value is
  `Sources/SwiftSkyPlatform/TradeLogLine.swift` (new, the `OrderLogLine` precedent); the strings
  are `Sources/SwiftSkyPlatform/UserFacingText.swift` + `Resources/Localizable.xcstrings`; the
  screen is `Sources/SwiftSkyPlatform/Screens/MarketScreen.swift` (new).
- 025's snapshot and screen-model types, 026's docked state and undock transition, and 024's
  systems data file are wherever those landed siblings put them — **T002 pins the exact paths and
  names**, and the tasks below name them by role until then.
- Tests live where the suites they extend live: `Tests/SwiftSkySimulationTests/` (three new
  suites) and `Tests/SwiftSkyPlatformTests/` (new request, snapshot-field, string suites).
- `Scripts/verify.sh` and `Scripts/build-instrumented.sh` do NOT change (plan, Scale/Scope);
  `Package.swift` gains exactly one resource line.

---

## Phase 1: Setup

- [x] T001 Run `./Scripts/verify.sh` on the bundle's branch before any change and note the
  baseline: the full suite passes, no `warning:` lines, the Release-instrumentation check passes
  — and record the before-figures for quickstart check 22 (011's check 25 with the 025-era build,
  market not existing yet) so the after-measurement has its comparable baseline (SC-005,
  Principle III's same-conditions rule)
- [x] T002 Reconcile the landed siblings' concrete shapes and record them in
  `specs/028-station-market/seams.md` (new — this feature's implementation-time working note,
  one short section per seam, (a)–(e)):
  read the landed code of specs/024–027 and pin — (a) 024's systems data file path, its file
  format and the launch system's station body ids (the market loader's `stationIDs` input, and
  where the second station row goes); (b) 025's snapshot and screen-model type names and files
  (the market fields' home); (c) 026's docked state shape — what it records about the docked body
  (identity and kind are what `trade` and `openMarket` need; contracts/trade.md C5, C11) — and
  the undock transition's site (where the `marketOpen` clear goes); (d) 027's open-market
  `SurfaceEvent` case — its exact name, or the fact it does not exist yet (T008 adds it if so);
  (e) where the launch path loads the systems data (the market loads beside it, market-data.md
  C3). Where a landed shape differs from a contract's assumption, reconcile the *task's* naming
  to the code and note the difference — the contracts' guarantees are unchanged

**Checkpoint**: the branch is green and the baseline recorded; the seams are named. Every later
task names its files from T002's note.

---

## Phase 2: Foundational (blocking prerequisites)

**Purpose**: the whole logic core in one pass — the state fields, the trade rule, the market
data and its loader, the posted value, the event cases, the drain wiring and the launch loading —
so every user story's tests name shapes that exist (contracts/trade.md, contracts/market-data.md,
R1–R9).

**⚠️ CRITICAL**: no user story work can begin until this phase is complete.

- [x] T003 [P] Add the second station to 024's systems data file (research R3): a fixed body of
  kind station, a unique stable id, a size, a fixed world position a short flight from the first
  station (data tuning; roughly 2,000–2,500 world units from the star), and a docking radius per
  026 FR-008 (finite, ≥ 2 world units, ≥ the body's own radius) — one additive row in 024's
  settled format, no code change (024 FR-006's own design). Uses T002(a)'s file path and format
- [x] T004 [P] Create `Sources/SwiftSkySimulation/Trade.swift` (research R1, R4–R6): the types
  `TradeDirection` (buy/sell), `TradeOutcome` (accepted / rejected(TradeRejection)),
  `TradeRejection` (notDockedAtStation, negativeAmount, unknownCommodity, amountOverflow,
  notEnoughHoldSpace, notEnoughCredits, notEnoughCargoHeld) and `TradeReceipt` (seq: UInt64,
  direction, commodityIndex, tons, accepted, rejection); and extend
  `Sources/SwiftSkySimulation/SimulationState.swift` with `credits: Int` (launch 1,000),
  `marketOpen: Bool` (launch false) and `tradeReceipt: TradeReceipt` (seq 0) — plain stored
  values, private(set), keeping the state Equatable, Sendable and heap-free (~56 new bytes). The
  transitions (the `setOrder` precedent, `SimulationState.swift:54`): `trade(_:commodity:tons:
  market:)` with the fixed check order — docked at a station with a table (docked body identity +
  kind from T002(c)) → negative → unknown → overflow (`multipliedReportingOverflow`, never wrap,
  FR-009) → buy: hold space then credits / sell: stock — applying through `CargoHold.add`/`remove`
  so 022's rules stay the last word, recording the receipt with seq+1 on every applied trade,
  leaving wallet and hold bit-for-bit unchanged on rejection; `openMarket(markets:) -> Bool`
  (true only while docked at a station with a table) and `closeMarket()`; and the one edit inside
  026's landed undock transition: it also sets `marketOpen = false` (trade.md C12). No rendering,
  platform or Foundation import
- [x] T005 [P] Create `Sources/SwiftSkySimulation/StationMarketData.swift` (research R2, R14;
  the `Commodity.swift` pattern): `MarketPrices` (buy/sell `InlineArray<16, Int>`, subscript by
  commodity index), `MarketDataError` (data-model.md's ten cases) and the loader
  `init(decoding:stationIDs:list:) throws(MarketDataError)`, `load()`, `load(from:)` — validating
  every covered station has a table, no orphans, every commodity priced exactly once, positive
  prices, `buy > sell` strictly per commodity per station, at most 128 tables, failing whole
  with the rule-naming error and never returning partial data (market-data.md C1–C3, C6). This is
  the logic layer's second Foundation file (plan, Complexity Tracking)
- [x] T006 Create `Sources/SwiftSkySimulation/Resources/market.json` with the two stations' tables
  (data-model.md's starter tuning: sol-gateway and the new station from T003, both covering all
  six shipped commodities, `buy > sell` everywhere, the ore and electronics routes profitable)
  and declare it in `Package.swift` beside `commodities.json` as
  `.copy("Resources/market.json")`. Depends on T003 (ids) and T005 (shape)
- [x] T007 Create `Sources/SwiftSkyPlatform/TradeRequest.swift` (research R7; the
  `MoveOrderRequest` pattern): `TradeRequest { direction, commodityIndex, tons }`, Sendable,
  Equatable, pure, with `apply(to:market:) -> TradeOutcome` mapping onto T004's logic transition —
  `nil`-free, allocation-free, no state reads beyond its arguments. Depends on T004, T005
- [x] T008 In `Sources/SwiftSkyPlatform/SurfaceEvent.swift` (trade.md C16; research R7): add
  `case openMarketRequested` — **reconcile with T002(d)**: if 027's Trade entry already posts a
  case of this meaning, use its exact name and add nothing; otherwise add it here (027 FR-006's
  hand-off, one definition) — plus `case closeMarketRequested` and
  `case tradeRequested(TradeRequest)`. Doc comments: posted from the main thread through the one
  queue, applied at a frame boundary in queue order (001 FR-031); posting allocates on the
  posting thread, never the loop's (025 FR-010). Depends on T007
- [x] T009 In `Sources/SwiftSkyPlatform/FrameLoop.swift` (research R8) and
  `Sources/SwiftSkyPlatform/GameSurfaceView.swift` (research R2): on the launch path, load
  `market.json` once beside the systems data (T002(e)), passing the launch — drawn — system's
  station ids (market-data.md C1; other systems' stations need no market until jumping exists);
  a failure logs once and the game runs without a market (C3) — the loaded
  value is handed to the frame's context like the commodity list. In the drain's
  `applyPendingEvents`, apply the three new cases in queue order: `openMarketRequested` /
  `closeMarketRequested` call the state's transitions with the loaded market data;
  `tradeRequested` calls `request.apply(to:market:)`. Under `#if SWIFTSKY_INSTRUMENTATION`, note
  one `TradeLogLine` per applied case — `market open`, `market close`,
  `trade buy water 5 accepted` / `trade sell ore 3 rejected notEnoughCredits` — in a pending array
  and write the lines after the counted stretch, the `pendingOrderLines` pattern
  (`FrameLoop.swift:88–95`); create `Sources/SwiftSkyPlatform/TradeLogLine.swift` for the value.
  Nothing log-shaped exists outside the conditional (trade.md C16, C17). Depends on T004–T008

**Checkpoint**: `swift build --build-system swiftbuild` succeeds; `swift test` compiles (the new
state fields default, so 022's and 004's existing suites are untouched and must still pass);
both apps launch with the wallet at 1,000 and the market closed. The logic is reachable only
headlessly until US4's screen exists.

---

## Phase 3: User Story 1 — Buy cargo at a station (Priority: P1) 🎯 MVP

**Goal**: the buy rule pinned in the headless suite — exact wallet and hold deltas, the exact
boundaries, every rejection reason, the deterministic check order (FR-006, FR-008, FR-009,
SC-001, SC-002).

**Independent Test**: `swift test --build-system swiftbuild` — the buy cases of the trade and
request suites cover quickstart checks 4–8 (buy side) and 11. The on-device buy runs with the
screen, in Phase 5 (checks 15–17).

### Tests for User Story 1

- [x] T010 [P] [US1] Create `Tests/SwiftSkySimulationTests/TradeTests.swift` — the buy half
  (trade.md C1–C6, C10; quickstart checks 4–7): 5 t at 10 cr/t from a 1,000-credit docked wallet →
  credits 950, hold 5 t, seq advances (C3); a buy costing exactly the wallet → accepted, credits 0
  (C4); one credit short → `notEnoughCredits`, one ton short → `notEnoughHoldSpace`, each leaving
  wallet and hold bit-for-bit unchanged (C5); a negative amount, an unknown index, a docked
  planet and an undocked ship → the matching reasons, unchanged (C5); a crafted price whose
  `tons × price` overflows → `amountOverflow`, unchanged (C5, FR-009 — the numeric-extremes
  case, research R14); 0 t → accepted, only the receipt changes (C6); a case violating two rules
  pins the check order (C10). Build the docked and market fixtures from the landed siblings'
  shapes (T002)
- [x] T011 [P] [US1] Create `Tests/SwiftSkyPlatformTests/TradeRequestTests.swift` — the buy half
  (trade.md C14, C15; the `MoveOrderRequestTests` pattern): `apply` headlessly produces the same
  outcome and state as the logic transition for the same inputs; an unknown commodity index →
  `unknownCommodity`, never a crash (C15); two requests applied in sequence see the state the
  first left (C13's order, pure form)

**Checkpoint**: the buy is provably exact, atomic and fully rejected — headlessly, before any UI.

---

## Phase 4: User Story 2 — Sell cargo at a station (Priority: P1)

**Goal**: the sell mirror and the sequence invariants (FR-007, FR-008, FR-009, SC-002).

**Independent Test**: `swift test --build-system swiftbuild` — the sell cases and the generated
invariant sequences cover quickstart checks 5 (sell side), 7, 8.

### Tests for User Story 2

- [x] T012 [P] [US2] Extend `Tests/SwiftSkySimulationTests/TradeTests.swift` — the sell half and
  the invariants (trade.md C7–C9; quickstart checks 5, 8): 2 t at 8 cr/t → +16 credits, −2 t
  (C7); exactly the amount held → accepted, the commodity at 0 (C9); one ton more than held →
  `notEnoughCargoHeld`, unchanged (C8); overflowing proceeds → `amountOverflow`, unchanged (C8);
  0 t → accepted (C6); and the generated-sequence property (SC-002): interleaved accepted and
  rejected trades never leave credits negative, never break the hold's 022 invariants, and every
  rejection leaves wallet and hold bit-equal — loop with `while`, not `for`, inside any counted
  stretch (CLAUDE.md's counter rule)
- [x] T013 [P] [US2] Extend `Tests/SwiftSkyPlatformTests/TradeRequestTests.swift` — the sell half:
  the request's sell mapping matches the transition; a stale-screen double-tap simulated headlessly
  (two identical buys against a wallet that fits only one) → the second is
  `notEnoughCredits` (trade.md C13; spec's stale-screen edge case)

**Checkpoint**: buy and sell are both pinned; SC-002's invariants hold over generated sequences.

---

## Phase 5: User Story 4 — The Trade screen over the docked screen (Priority: P2)

**Goal**: the market's player-facing surface — snapshot fields through 025's channel, the
SwiftUI screen with its accessibility and strings, reachable from 027's Trade entry (FR-012–FR-016,
SC-004's screen half).

**Independent Test**: `swift test --build-system swiftbuild` for the field, transition and string
tests (quickstart checks 10–13); on device, quickstart checks 15–17 and 19–21 prove the visual,
VoiceOver and platform behaviour, recorded in quickstart.md.

### Tests for User Story 4

- [x] T014 [P] [US4] Add the market fields to 025's landed snapshot and screen model (research
  R9; market-screen.md C1–C5; **use T002(b)'s types and files**): `marketOpen` (open-state field,
  publishes on the applying frame, 025 FR-005), `credits`, `tradeReceipt` and
  `marketPrices` (`InlineArray<16, {buy, sell}>`, data fields under the 1 Hz cadence, 025 FR-004),
  built only while `marketOpen` and zeroed while closed; the model holds the loaded
  `CommodityList` once for row names — no strings in the snapshot. Create
  `Tests/SwiftSkyPlatformTests/ScreenSnapshot+MarketTests.swift` (the file plan.md's source tree
  names, or the suite 025 shipped instead — whichever T002(b) found): the cadence classification
  of each new field (quickstart check 12); a repeated identical rejection still publishes — the seq
  rule (market-screen.md C3); rows built only while open (C4); building and comparing the
  snapshot allocates nothing (025 FR-002)
- [x] T015 [P] [US4] Create `Tests/SwiftSkySimulationTests/MarketStateTests.swift` (trade.md
  C11–C13; quickstart check 10): `openMarket` while docked at a station → true and open; while
  docked at a planet, at a station without a table, or undocked → false, no change (C11 — the
  spec's planet edge case); `closeMarket` closes, and closing while closed changes nothing;
  026's undock clears the flag (C12); open-while-open and close-while-closed are no-ops
- [x] T016 [P] [US4] Add the market's strings to
  `Sources/SwiftSkyPlatform/UserFacingText.swift` and
  `Sources/SwiftSkyPlatform/Resources/Localizable.xcstrings` (market-screen.md C12, C13; the
  existing member pattern, no `defaultValue`, English only): `market.title`, `market.credits`,
  `market.hold`, `market.buyPrice`, `market.sellPrice`, `market.tonsHeld`, `market.amount`,
  `market.buy`, `market.sell`, `market.back`, and `market.rejection.notEnoughCredits`,
  `market.rejection.notEnoughHoldSpace`, `market.rejection.notEnoughCargoHeld`,
  `market.rejection.notDocked`, `market.rejection.generic`. Create
  `Tests/SwiftSkyPlatformTests/MarketTextTests.swift`: every member resolves to a catalog key;
  every user-reachable `TradeRejection` maps to a message; no raw string literals in the screen

### Implementation for User Story 4

- [x] T017 [US4] Create `Sources/SwiftSkyPlatform/Screens/MarketScreen.swift` (research R11;
  market-screen.md C6–C11; 027's landed screen as the pattern): an opaque full-scene management
  screen whose visibility is a pure function of the model's `marketOpen` property; a title, the
  wallet, the hold's used and free tons, and one row per commodity — name (from the model's
  commodity list), the station's buy price, the station's sell price, tons held, a whole-ton
  amount control, and Buy and Sell actions each posting exactly one
  `tradeRequested(TradeRequest)` for that row (FR-013, FR-014); the receipt, when rejected,
  rendered as the reason's catalog message with a VoiceOver announcement — never a silent no-op
  (FR-015, C7); the two prices told apart by wording, never colour (FR-013); a Back control
  posting `closeMarketRequested`, with Escape activating Back on macOS and never Leave (C10);
  fixed-width digits on every numeric text (C9, 025 FR-004). Depends on T014, T016
- [x] T018 [US4] Wire the screen into the platform's surface host beside 027's docked screen
  (T002's seam): shown only from the model's `marketOpen`, covering the docked screen beneath it
  (still open — Back returns to it); the surface hidden from VoiceOver while any screen is open
  stays 025's existing rule, driven by the same open-state fields. Depends on T017
- [x] T019 [US4] On device, on both platforms, run quickstart checks 15–17 and 19–21 and record
  the evidence in `specs/028-station-market/quickstart.md`: launch the instrumented build with
  `--debug-docked` (027 FR-011's argument), open Trade — the market shows every commodity with
  both prices and tons held, wallet 1,000, hold 0 / 20 t; buy 3 t of ore — wallet and row update
  within ~1 s, the log shows `trade buy ore 3 accepted`; provoke each rejection — the named
  message shows, nothing changes; VoiceOver (macOS: Accessibility Inspector; iOS: VoiceOver)
  reads labelled rows, prices by wording, announced rejections, the surface unreachable beneath;
  Dynamic Type at the largest size and iPad Split View at one-third width stay usable; Escape /
  Back closes to the docked screen without undocking. Depends on T018

**Checkpoint**: the market is fully playable by hand on both platforms; the rejections are
visible, named and accessible.

---

## Phase 6: User Story 3 — A profitable run between two stations (Priority: P2)

**Goal**: the data's designed trade route, pinned against the shipped files and proven on device
(FR-001–FR-003, SC-003, SC-004's run).

**Independent Test**: `swift test --build-system swiftbuild` — the loader validation suite and
the price-semantics tests cover quickstart checks 2, 3, 9; the on-device run is quickstart
check 18.

### Tests for User Story 3

- [x] T020 [P] [US3] Create `Tests/SwiftSkySimulationTests/StationMarketDataTests.swift`
  (market-data.md C1–C6; quickstart checks 2, 3; the `CommodityListTests` pattern): the shipped
  `market.json` loads against the shipped commodity list and the launch system's station
  ids — every station covered, every commodity priced once, positive, `buy > sell` (C1); at least
  one profitable two-station route exists (C4, FR-003 — asserted against the file as shipped);
  crafted bad files — a missing station, an orphan table, a missing or duplicated price, a
  zero/negative price, `sell ≥ buy`, malformed, > 128 tables, a missing bundle resource — throw
  the matching `MarketDataError` with no partial data (C2)
- [x] T021 [P] [US3] Extend `Tests/SwiftSkySimulationTests/TradeTests.swift` with the price
  semantics against the shipped data (quickstart check 9): buy 1 t and sell it back at the same
  station → credits strictly decrease (FR-002, US3-3); buy at one station, sell at the other
  (headlessly, moving the docked state between them) → credits strictly increase (US3-4)

### Implementation for User Story 3

- [x] T022 [US3] On device, on both platforms, run quickstart check 18 and record the evidence:
  Back → Leave (undock), order the ship to the second station, dock, open Trade, sell — the
  wallet after the sale strictly exceeds the wallet before the purchase; read the applied intents
  back with `/usr/bin/log show --predicate 'subsystem == "com.swiftsky.app" AND category ==
  "frame"' --last 5m` — `market open`, `trade buy … accepted`, `market close`, `docked`,
  `trade sell … accepted` in order (trade.md C16). Depends on T019 (the screen) and T003 (the
  second station)

**Checkpoint**: the trade route exists by design of the data, is tested against it, and the full
buy-fly-sell run works on both platforms.

---

## Phase 7: User Story 5 — The frame loop does not pay for the market (Priority: P3)

**Goal**: the market costs the frame loop nothing — structural proof and the before/after
allocation measurement (FR-017, FR-018, SC-005; research R12).

**Independent Test**: quickstart checks 14a–c (structural) and 22 (011's check 25, before and
after, market open and closed).

- [x] T023 [P] [US5] Structural evidence (quickstart checks 14a–14c), recorded in
  `specs/028-station-market/quickstart.md`: read `Sources/SwiftSkySimulation/Trade.swift` and
  `SimulationState.swift` — credits, `marketOpen` and the receipt are plain stored values, the
  buy calls `CargoHold.add` and the sell `remove`, the arithmetic is overflow-checked, never
  wrapping (FR-009); `grep -n "marketOpen\|tradeReceipt\|tradeRequested\|market open" Sources/`
  — every log-line hit inside `#if SWIFTSKY_INSTRUMENTATION`, the intents, transitions and
  snapshot fields unconditional (trade.md C16, C17); `grep -n "String("
  Sources/SwiftSkyPlatform/Screens/MarketScreen.swift` — every user-facing string routes through
  `UserFacingText`, the screen holds no trade logic (FR-016, FR-017). Can run after Phase 5
- [x] T024 [US5] Run 011's check 25 by "the method" in
  `specs/011-draw-allocation-counter/quickstart.md` (quickstart check 22; Principle III's
  comparable conditions): 60-second runs on macOS and the iOS simulator with the market closed and
  with it open (buying and idle), on the bundle's branch after this feature, against T001's
  baseline figures; record every summary's `allocs=` and the frame times in
  `specs/028-station-market/quickstart.md` — `allocs=0` on frames without input in both
  configurations, frame times within budget and not worse than the baseline (SC-005). Depends on
  Phase 5 (the screen must open to measure it)

**Checkpoint**: the market's cost is measured and proven zero-allocation on both platforms.

---

## Phase 8: Polish & Cross-Cutting Concerns

- [x] T025 [P] Update `CLAUDE.md`: add spec 028 to the "Built so far" paragraph (per-station
  fixed buy/sell prices from bundled `market.json`, the player wallet on the simulation state, the
  atomic trade rule, the market screen over the docked screen, trade intents through the event
  queue) and the market's entries in Key locations (`StationMarketData.swift`, `Trade.swift`,
  `TradeRequest.swift`, `Screens/MarketScreen.swift`, `market.json` beside `commodities.json`)
- [x] T026 Run `./Scripts/verify.sh`, then `swift test --build-system swiftbuild` 10 times in a
  row (quickstart checks 1, 2): all existing and new tests pass — 022's, 004's, 006's and 010's
  suites unchanged (SC-006) — 10 identical passes, no `warning:` lines, the
  Release-instrumentation check passes; complete the Evidence section in
  `specs/028-station-market/quickstart.md` with only observed results. Depends on T010–T024
- [x] T027 Compare the final diff against the specification's acceptance criteria
  (spec.md's FR-001–FR-018 and SC-001–SC-006) and the plan's Constitution Check: name the checks
  actually run and their observed results; identify anything unverified as unverified, never as
  passing (constitution, Development Workflow & Quality Gates). Depends on T026
- [x] T028 Mark `.tickets/53.yaml` `status: done`. Depends on T027

---

## Dependencies & Execution Order

### Phase dependencies

- **Setup (T001–T002)** → **Foundational (T003–T009)** → stories.
- Within Foundational: T003, T004 and T005 are independent (different files) and can run in
  parallel; T006 needs T003 (station ids) and T005 (file shape); T007 needs T004 and T005;
  T008 needs T007 (and T002(d)'s reconciliation of 027's case); T009 needs T004–T008.
- **US1 (T010–T011)** and **US2 (T012–T013)** need the foundation only; their four test files are
  independent of each other, so the two stories can proceed in parallel or in order.
- **US4 (T014–T019)** needs the foundation; T014, T015 and T016 are independent; T017 needs
  T014 and T016; T018 needs T017; T019 needs T018.
- **US3 (T020–T022)**: T020 and T021 need the foundation only (T020 also wants T006's shipped
  file; T021 wants T003's second station) — they can run alongside US4; T022 needs US4's screen
  (T019) and T003.
- **US5 (T023–T024)**: T023 can run any time after Phase 5; T024 needs the screen (T019) and
  T001's baseline.
- **Polish (T025–T028)** last; T025 is independent and may run at any point.

### Within each story

- Tests are written against the contracts (trade.md, market-data.md, market-screen.md) and pass
  once the implementation lands; if a test fails, fix the implementation, not the test (023's
  precedent).
- The logic core (T003–T009) lands before any story test, so every story's tests name existing
  shapes — the one stroke the foundation needs.

### Parallel opportunities

- T003 (024's data file) | T004 (`Trade.swift`) | T005 (`StationMarketData.swift`) in parallel.
- T010 | T011 | T012 | T013 (four independent test additions) once Phase 2 is done — US1 and
  US2 together.
- T014 | T015 | T016 (snapshot fields, market-state tests, strings) in parallel.
- T020 | T021 alongside US4's implementation.
- T023 and T025 alongside any late phase.

## Parallel Example

```text
After T002:  T003 (024 data row) | T004 (Trade.swift) | T005 (StationMarketData.swift)
After T009:  T010 (TradeTests buy) | T011 (TradeRequestTests buy) |
             T012 (TradeTests sell) | T013 (TradeRequestTests sell) |
             T020 (StationMarketDataTests) | T021 (price-semantics tests)
After T013:  T014 (snapshot fields + tests) | T015 (MarketStateTests) | T016 (strings + tests)
After T018:  T019 (device checks) | T023 (structural read)
Any time:    T025 (CLAUDE.md)
```

## Implementation Strategy

### MVP first (User Story 1)

1. T001–T002 → T003–T009 (the logic core: wallet, trade rule, market data, intents, drain).
2. T010–T011 (the buy pinned headlessly).
3. **Stop and validate**: `swift test --build-system swiftbuild` passes with the buy suites
   (quickstart checks 4–7, 11) — the money loop's core is provably exact and atomic, though
   nothing player-facing exists yet.

### Incremental delivery

1. + US2 (T012–T013): the sell and the sequence invariants (SC-002).
2. + US4 (T014–T019): the screen makes the whole thing playable on device.
3. + US3 (T020–T022): the designed trade route, tested against the shipped data and proven by
   the on-device run (SC-003, SC-004).
4. + US5 (T023–T024): the frame loop proven unburdened (SC-005).
5. + Polish (T025–T028): docs, final verification, the acceptance audit, the ticket.

## Notes

- [P] tasks touch different files with no dependency on an incomplete task.
- The rendering layer (`Sources/SwiftSkyRendering/`) is untouched — the market draws nothing in
  the world; its screen is SwiftUI over the surface (001 FR-007a).
- `Scripts/verify.sh` and `Scripts/build-instrumented.sh` do not change; `Package.swift` gains
  exactly one `.copy("Resources/market.json")` line.
- The bundle lands 024 → 025 → 026 → 027 → this feature; every task is written against the repo
  state after those land, and T002 is the one place the landed siblings' concrete names are
  reconciled — where a later task names a sibling's type by role, T002's note supplies the path.
- Commit after each phase; stop at any checkpoint to validate a story independently.

> Orchestrator note (2026-12-14): T028 completed by moving SKY-53 to `in-review`
> (implemented, not merged — the bundle's shared PR is not pushed yet), matching SKY-49,
> SKY-92, SKY-50 and SKY-51; `done` arrives with the PR's merge. SC-004's iOS full-run
> leg stays honestly unverified (no working synthetic-tap harness) — see quickstart
> check 18; it needs a human hand during review.
