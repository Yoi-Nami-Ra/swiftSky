# Research: Station Market

**Feature**: `028-station-market` | **Date**: 2026-12-14 | **Spec**: [spec.md](./spec.md)

The decision record for the plan. Every citation is a file and line read on this checkout, a
sibling spec's clause, or a command run in Phase 0. The sibling specs (024, 025, 026, 027) are
final and are treated as settled contracts; their plans are still unfilled templates, so where a
sibling's concrete API is not yet written, this record works from its spec's clauses and names the
integration boundary rather than inventing the sibling's internals.

## R1 — The wallet: a `credits` field on `SimulationState`, not on the ship

**Decision**: `SimulationState` gains `public private(set) var credits: Int` with a launch value
of 1,000, changed only by the trade transitions, never negative.

**Rationale**: The spec's FR-004 (user-settled 2026-12-14) puts a plain whole-credit value in the
logic layer beside the ship. `SimulationState` is the logic layer's one value
(`Sources/SwiftSkySimulation/SimulationState.swift:15`); its fields are exactly the pattern —
`tickCount`, `ship`, `autopilot`, `plannedPath` (lines 22–27) — and a wallet field joins them as
one stored `Int`, 8 bytes, no heap, copied with the state every frame. The hold stays on the ship
because cargo physically rides in it (`Sources/SwiftSkySimulation/Ship.swift:90`); credits are the
player's, and a wallet on the state changes no ship rule or lookup (022 FR-013's spirit), which a
wallet on `Ship` would risk if a keyed ship lookup (022 D5, SKY-99) ever lands.

**Alternatives considered**: `Ship.credits` — rejected: credits are the player's, not the ship's,
and SKY-48 names fleets as later work, which a player-level wallet survives unchanged. A separate
`Wallet` entity — rejected: one `Int` needs no entity (Principle V).

## R2 — The market data: one bundled `market.json`, one loaded value, validated whole

**Decision**: A new checked-in file `Sources/SwiftSkySimulation/Resources/market.json`, declared
in `Package.swift` beside `commodities.json` (which today is the logic target's one resource,
`Package.swift:70`), loaded once on the launch path into a `StationMarketData` value: a table per
station keyed by the station's stable body id (024 FR-001's ids), each table two price arrays
indexed by commodity index (buy and sell, whole credits). Loading validates against the shipped
commodity list **and** the station ids of the launch system — the one system the game draws until
jumping exists (024's Clarifications), so other systems' stations need no market yet — and fails
whole with an error
naming the broken rule (`MarketDataError`, the `CommodityListError` pattern at
`Sources/SwiftSkySimulation/Commodity.swift:36–48`, whose loader already shows the shape:
`init(decoding:)` testable, `load(from:)` for `fileMissing`, `String(describing:)` for malformed).

**Rationale**: The spec's Clarifications left the file split to the plan. A file of its own keeps
the two sibling data files' contracts untouched (024's systems file is final and has no price
columns), and it follows the pattern the spec pins (022's `commodities.json`, the loading and
validation precedent at `Commodity.swift:60–86` — decode, then validate per rule, throw with a
reason, never return partial data). Passing the station ids in (rather than reading the systems
file inside the market loader) keeps the validation headless and testable with crafted id lists,
and lets the launch setup wire whatever loader 024 ships: the boundary is "the setup hands the
market loader the launch (drawn) system's station ids", not a dependency on 024's loader type.

**Alternatives considered**: Price columns inside 024's systems file — rejected: 024 is final
without them, and editing a final sibling's file format for this feature would widen the seam.
A market file validated only against the commodity list, with station coverage checked in the
platform setup — rejected: a station without prices must fail as *data* (spec edge case), and a
launch-time log in setup is a weaker contract than a tested loader rule.

## R3 — The second station: an additive data row in 024's launch system

**Decision**: The launch system's data gains a second fixed dockable station (a body of kind
station with a docking radius, 026 FR-002/FR-008's rules) with its own stable id, and a market
table for each of the two stations. The starter tuning places it well off the first's position
(a fixed point roughly 2,000–2,500 world units from the star; the exact point is data, retunable
without code).

**Rationale**: The spec's FR-003 requires the bundled data to contain at least two stations with
a profitable route, and SC-004's on-device run (dock, buy, undock, *fly*, dock, sell) must be
flyable without jumping (SKY-55, out of scope) — so both stations must sit in the launch system,
the only system the game draws (024's Clarifications). 024 FR-006's "a star, two planets and a
station" is a *must-contain* minimum, not a ceiling; its bounds (at most 16 bodies per system,
024 FR-005) leave room — the launch system goes from four bodies to five — and "adding a body …
MUST require no code change" (024 FR-006) is precisely this edit. This is a **named integration
boundary**: 024's data file gains one row, in 024's settled format; none of 024's contracts move.

**Alternatives considered**: Two stations in different systems of the file — rejected: only the
launch system is drawn until jumping exists, so a route the player cannot fly satisfies FR-003's
letter but not the ticket's done-when. A fixed price difference with only one station — rejected:
no second price to sell into.

## R4 — The trade transition: one logic-layer function, checked in a fixed order

**Decision**: `SimulationState` gains `mutating func trade(_ kind: TradeDirection, commodity:
Int, tons: Int, market: StationMarketData) -> TradeOutcome` — pure, given the state and the market
data, headless-testable. Checks in one fixed order, so the reason a rejection reports is
deterministic: docked at a station (the docked body is a station kind with a table in the loaded
market — 026's docked state says which body; a docked planet or no docking reports
`notDockedAtStation`), negative tons, unknown commodity index, cost/proceeds overflow
(`multipliedReportingOverflow` — reject, never wrap, spec FR-009), then per direction: buy — hold
space, credits; sell — stock. On success the wallet and hold move by exactly `tons × price`, and
the receipt (R6) is recorded; on rejection both are left bit-for-bit unchanged.

**Rationale**: The hold's own rules stay the last word (spec FR-010): the buy calls
`CargoHold.add(_:of:)`, the sell `remove(_:of:)` (`Sources/SwiftSkySimulation/CargoHold.swift:62–82`),
which already enforce capacity, stock, negative and unknown with the state-unchanged guarantee —
the market layers the money checks around them and adds no hold rule. The fixed check order is
022's precedent (`CargoHold.swift`: "Checks run in the order negative, unknown, capacity" at line
60), extended with the money-side checks the hold cannot know. Hold space before credits: the
amount-only constraint is reported before the money constraint, so the order a test pins is
stable whichever side a crafted case violates.

**Alternatives considered**: Trade rules in the platform layer's request value — rejected: the
rules are simulation logic and must be headless (Principle I, II); `MoveOrderRequest.apply` maps
input to a *logic* transition (`state.setOrder`, `Sources/SwiftSkySimulation/SimulationState.swift:54`),
it does not own the rule. Overflow by pre-clamping prices at load — rejected: validation already
bounds prices to positive `Int`s, but the spec's FR-009 asks for rejection at the operation, and a
crafted large price must be *rejected*, not silently loadable.

## R5 — The market-open flag: logic-layer state, opened by 027's intent, cleared by undock

**Decision**: `SimulationState` gains `marketOpen: Bool` (false at launch). The open transition
applies 027's open-market intent (027 FR-006: the docked screen's Trade entry posts it): it opens
only while the ship is docked at a station whose table is in the loaded market data; any other
state leaves it unchanged. The close transition applies the market's own back control. The undock
transition (026 FR-009) also clears it — an additive rule in the logic layer's shared undock,
this feature's one edit inside a sibling's transition. Both flag changes are open-state changes:
published on the applying frame, ahead of the data cadence (025 FR-005).

**Rationale**: Screen state lives in the logic layer, never in `FrameLoop` or SwiftUI (025 FR-008;
026's docked-state entity says the same). 027 FR-006 already defines the open-market intent as the
Trade entry's hand-off and demands the entry work before this feature lands, so the flag and its
intent are the market's opening handshake, not a new seam. Clearing on undock is the spec's
settled clarification (screen closes with the docked screen), and since undock is a logic-layer
transition, the clear belongs inside it — the alternative (the loop clearing UI state at the
drain) is exactly the second copy of truth 025 FR-008 forbids.

**Alternatives considered**: A three-value screen state (closed / docked / market) replacing two
flags — rejected: the docked flag is 026/027's contract and the market composes with it; one more
`Bool` is the smaller change (Principle V).

## R6 — The trade receipt: how a rejection reaches the screen

**Decision**: `SimulationState` gains `tradeReceipt: TradeReceipt` — the last applied trade's
direction, commodity, tons, outcome and, on rejection, the reason, plus a `seq: UInt64` that
increments on every applied trade. The receipt is logic-layer state, published to the screen as a
snapshot field (R10); the market screen shows it as the named rejection message (FR-015). A
rejected trade changes **only** the receipt: wallet and hold stay bit-for-bit unchanged, which is
exactly SC-002's scope.

**Rationale**: FR-015 requires every rejection to be *shown*, and the channel is the only path to
the screen (025 FR-011: nothing reflects optimistically). Change-driven publishing (025 FR-003)
would swallow a repeated identical rejection — buy 5 t twice, be told "not enough credits" twice —
because the second rejection's snapshot is equal; the `seq` makes every applied trade a field
change, so every rejection publishes. Without it the UI would need to detect taps itself, which
is state outside the logic layer.

**Alternatives considered**: The loop keeps the last outcome beside the last published snapshot —
rejected: 025 FR-001's "the loop MUST NOT keep any UI-facing state beyond the last published
snapshot" and FR-008's single-owner rule make that a second copy of truth. The screen mirrors the
rejection check locally — rejected: the screen must never decide trade outcomes (FR-017); a stale
snapshot could reject a trade the state would accept.

## R7 — The intents: two bare cases and one payload case on `SurfaceEvent`

**Decision**: `SurfaceEvent` gains `openMarketRequested` (the case 027 FR-006's Trade entry
posts), `closeMarketRequested` (the market's back control) and `tradeRequested(TradeRequest)`,
where `TradeRequest` is a small platform-owned value — direction (buy or sell), commodity index,
whole tons — posted from the main thread through the loop's one queue, applied at the drain in
queue order, exactly as move orders are (`Sources/SwiftSkyPlatform/SurfaceEvent.swift:14–19`,
`Sources/SwiftSkyPlatform/FrameLoop.swift:265–314`). One case with the direction in the payload
rather than `buyRequested`/`sellRequested`: the two differ by one field, and the drain, the log
line and the tests would otherwise exist twice. The request's `apply(to:market:)` maps to the
logic transition (R4), the way `MoveOrderRequest.apply(to:camera:)` maps to `setOrder`
(`Sources/SwiftSkyPlatform/FrameLoop.swift:292–294`).

**Rationale**: 025 FR-010 is the settled contract for screen intents: payloads only when the
intent has data, posting allocates on the posting thread, application at a frame boundary in
queue order. Commodity index rather than id: the snapshot's rows are indexed
(R10), the screen posts the row it has, and the apply validates the index (a stale index is
`unknownCommodity`, never a crash) — the same trust boundary the hold's index API has
(`CargoHold.swift:62`).

**Alternatives considered**: A per-row "trade at the docked station" request that also carries the
station id — rejected: the state already knows the docked station (026); carrying it in the
request invites disagreeing with the state, which FR-011 exists to prevent. Two direction cases —
rejected above.

## R8 — The log lines: every applied market intent writes one

**Decision**: In Debug and instrumented Release builds, each applied `openMarketRequested`,
`closeMarketRequested` and `tradeRequested` writes one line — subsystem `com.swiftsky.app`,
category `frame`, outside the counted stretch — in the order applied, formatted like
`trade buy water 5 accepted` / `trade sell ore 3 rejected notEnoughCredits`. The drain notes a
small value and writes it after the stretch, the `pendingOrderLines` pattern
(`Sources/SwiftSkyPlatform/FrameLoop.swift:88–95`, 323–330).

**Rationale**: 025 FR-010 is a MUST over *every* applied screen intent: "every applied screen
intent MUST write one log line in the same subsystem and category as the order lines … so
'intents reach the simulation' is read directly from the log". The market's cases are screen
intents; they inherit it. This **corrects** the spec's clarify-pass assumption ("no log lines"),
which was made from the tickets alone; the correction is recorded in the spec's Clarifications
(2026-12-14) and the checklist notes. Without the line, the quickstart's device checks could not
read a rejected trade from the log at all.

**Alternatives considered**: Log only rejections — rejected: the contract says every applied
intent, and an accepted trade's line is what proves the intent reached the state.

## R9 — The snapshot fields: additive, allocation-free, open-state split from data

**Decision**: 025's screen snapshot gains, additively: `marketOpen` (published as an open-state
change, 025 FR-005), `credits`, `marketPrices` (16 rows of `{buy, sell}` per commodity index —
built only while the market is open; constants while it is closed), and `tradeReceipt` (R6). The
hold's rows, capacity, used and free already exist in the snapshot (025 FR-001's fields), so the
market screen reads them rather than duplicating them. All new fields are `Int`/`Bool`/small
fixed values in `InlineArray` storage — the standard library's fixed-capacity array, the same
type `CargoHold` and `FrameTimeWindow` already use (`Sources/SwiftSkySimulation/CargoHold.swift:36`,
`Sources/SwiftSkyPlatform/FrameTimeWindow.swift:35`); nothing in the repo declares it and the
simulation target typechecks with no dependency but the stdlib (`swift build --build-system
swiftbuild --target SwiftSkySimulation` passes, and `git grep "struct InlineArray"` over every
revision is empty), so the platform layer may use it directly. Numbers on the screen render with
fixed-width digits (025 FR-004).

**Rationale**: 025 FR-002 requires the per-frame change check to allocate nothing and to bound
its lists at 16 rows; integer rows in stdlib `InlineArray` satisfy both without new storage
machinery. Names are *not* in the rows: strings would allocate in the per-frame check; the screen
model holds the loaded commodity list once (the launch path already loads it for the overlay,
`Sources/SwiftSkyPlatform/GameSurfaceView.swift:172–176`) and resolves names by index — the same
split the hold's rows imply. Building market rows only while the market is open keeps the closed
frame's check as cheap as before the feature.

**Alternatives considered**: A second, market-specific snapshot value and model — rejected: 025
FR-007's model and the channel are per-surface, one value; a second channel doubles the publish
machinery for one screen (Principle V). Strings in rows — rejected above.

## R10 — The publish decision: the receipt is a data field, the flags are open-state

**Decision**: `marketOpen` changes publish on the applying frame (025 FR-005). `credits`,
`marketPrices` and `tradeReceipt` are data fields under the 1 Hz cadence (025 FR-004): an accepted
trade becomes visible within one cadence period plus the hop — inside 025 SC-001's 1.5 s bound
and the spec's FR-015 "within the channel's next publish". A rejected trade changes only the
receipt, whose `seq` guarantees the publish.

**Rationale**: 025's change-and-cadence rule is a settled, tested contract; the market adds fields
to it rather than a second rule. Trade intents are player-caused, never idle, so their publishes
cannot be the idle stall SKY-91 measured.

**Alternatives considered**: Publishing trade outcomes on the applying frame — rejected: the
outcome is data, not screen state; 025 FR-005 reserves on-frame publishing for open-state
changes, and widening it for one field is a contract change, not a market need.

## R11 — The screen: 027's pattern, one row per commodity, one receipt message

**Decision**: `MarketScreen.swift` in `Sources/SwiftSkyPlatform/Screens/` (001 FR-007a's audit
boundary), an opaque full-scene management screen over the surface — the docked screen's own
pattern (027 FR-001) — whose visibility is a pure function of the model's `marketOpen` property,
closing to the docked screen beneath it (still open, still docked). Content: a title; the wallet;
the hold's used/free tons; one row per commodity — name (resolved from the model's commodity
list), the station's buy price, the station's sell price, tons held (from the hold rows), a
whole-ton amount control and Buy and Sell actions posting `tradeRequested`. A receipt whose outcome
is rejected renders as a message naming the reason, as text with a VoiceOver announcement; the two
prices are told apart by wording ("you pay" / "you get" style labels), never by colour. Back
posts `closeMarketRequested`; on macOS Escape activates Back. All user-facing strings are
`UserFacingText` members with `Localizable.xcstrings` keys (the pattern at
`Sources/SwiftSkyPlatform/UserFacingText.swift:11–38`); rejection reasons cross the layer boundary
as values (the receipt), never as display strings (spec FR-016).

**Rationale**: 027 FR-001/FR-002's pattern is the settled contract for management screens; the
market is the second one, so it repeats the pattern rather than inventing a screen framework
(Principle V). Escape-for-Back mirrors 027 FR-005's Escape-for-Leave; the market's Back must not
post Leave (undock), or a player dismissing the market would undock the ship.

**Alternatives considered**: The market as a panel beside the docked screen — rejected: 027's
screens are full-scene and the market must cover the game at iPad Split View widths too
(FR-016); a panel layout is a design decision no design has asked for. An amount field per row
with free text — rejected: whole tons only (FR-014), and a stepper cannot produce a negative or
non-integer amount.

## R12 — Performance: what runs per frame, and what does not

**Decision**: The market's only per-frame work is the candidate snapshot's new fields (integer
rows, built only while open — R9) and the change comparison; the publish hop stays outside the
counted stretch (025 FR-006's stated pick); trade application runs at the drain on event frames
(its allocations — the noted log value's array growth — report under `eventallocs=`, 011 FR-004).
`SimulationState` grows by the wallet, the flag and the receipt (about 56 bytes, still ~4.3 KB,
nothing on the heap). Before/after evidence: 011's check 25 and frame times on both platforms,
market closed versus open, same instrumented build, workload and method (SC-005).

**Rationale**: The tick does not touch the market (FR-018): no trade check runs per tick, and the
state's growth is copied once per frame as before. The measurement plan follows Principle III's
comparable-conditions rule, and 025 FR-015 already fixes the vehicle: the instrumented build
(`Scripts/build-instrumented.sh`, spec 019).

**Alternatives considered**: Pre-computing the market rows once per open (they are fixed prices
— only `tons` changes) — considered and kept as the trivial form: rows are rebuilt per frame
only while open, which is integer copies; caching them adds state and invalidation for nothing
(Principle V).

## R13 — Tests: three new logic suites, extended platform suites

**Decision**: `Tests/SwiftSkySimulationTests/StationMarketDataTests.swift` (loading and every
FR-002 rejection against crafted data; the shipped file loads against the shipped commodity list
and the launch system's station ids; `load(from:)` for `fileMissing` — the
`CommodityListTests` precedent, `Tests/SwiftSkySimulationTests/CommodityListTests.swift`),
`TradeTests.swift` (the maths, the boundary cases, every rejection including planet-docked and
overflow, zero-ton trades, invariants over generated sequences, the receipt, the same-station
round trip, the shipped profitable route), and `MarketStateTests.swift` (open/close transitions,
open while not docked, undock clears the flag). The platform tests gain `TradeRequestTests.swift`
(the pure mapping, the `MoveOrderRequestTests` precedent), the log-line format, the new snapshot
fields' cadence classification (extending 025's suite), and the market's `UserFacingText` members.

**Rationale**: Principle II: contract boundaries and numeric extremes are explicit targets —
the overflow case (a crafted price near `Int.max`), the exactly-enough boundaries, and the
state-unchanged guarantee per rejection. The shipped-data tests pin FR-003 against the file as
shipped so a data edit that loses the profitable route fails `verify.sh`, not the player.

**Alternatives considered**: Testing rejection messages as strings in the logic layer — rejected:
reasons are values; wording is the platform layer's catalog (FR-016), tested where 022 tests
`UserFacingText` members.

## R14 — Numeric ranges and tolerances (the constitution's defensible-limits clause)

**Decision**: Prices: positive whole credits, validated `> 0`, and at every station
`buy > sell` (spec FR-002) — both bounded by `Int` at load, and the *operation* still checks
overflow, because `tons ≤ free ≤ capacity` does not bound a crafted product until the price is
huge; the overflow rejection is tested with a crafted price table, per the spec's own edge case.
Tons: whole, `0 ≤ tons`, unbounded above (rejected by space, stock or credits before any
arithmetic harm). Credits: whole, `0 ≤ credits ≤ Int.max`, grown only by sells; a sell whose
proceeds overflow is rejected (spec FR-007). The wallet starts at 1,000 (user-settled). Rows: at
most 16, the commodity list's own cap (`Commodity.maxCommodities`, `Commodity.swift:42`).

**Rationale**: Constitution II forbids unbounded "any finite" promises without a defensible
strategy; the strategy here is validation at load plus reporting-overflow arithmetic at the
operation, both tested at the documented limits.

**Alternatives considered**: A `Decimal`/`Double` wallet — rejected: whole credits are the spec's
settled semantics (022's assumption carried in); integer arithmetic with overflow checks is exact
and allocation-free.
