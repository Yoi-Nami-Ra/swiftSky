# Data Model: Station Market

**Feature**: `028-station-market` | **Date**: 2026-12-14 | **Spec**: [spec.md](./spec.md)

Shapes and rules; reasons in [research.md](./research.md), public guarantees in
[contracts/](./contracts/). Whole tons and whole credits everywhere (spec's settled semantics);
`InlineArray` is the standard library's fixed-capacity array, the same type the hold and the frame
time window already use.

## StationMarketData (logic layer, loaded once, immutable)

A price table for every station the shipped data covers, keyed by the station's stable body id
(024 FR-001's ids). Loaded once on the launch path (the `CommodityList.load()` precedent,
`Commodity.swift:89–99`), handed to the frame's context, never reloaded or mutated.

- `prices(ofStation id: String) -> MarketPrices?` — the table, or `nil` for a body that is not a
  station in the data (a planet, an id typo — which cannot happen post-validation).
- `load()` / `load(from: Bundle)` / `init(decoding: Data, stationIDs: [String], list: CommodityList)`
  — the 022 loader pattern. `stationIDs` are the station body ids of the **launch system** — the
  one system the game draws until jumping exists (024's Clarifications) — passed by the launch
  setup; other systems' stations need no market yet (jumping is SKY-55, and SKY-69's era can widen
  the coverage set then). Validation:
  - every `stationIDs` entry has exactly one table, and every table's id is one of them (no
    orphans, no missing stations — spec edge case: a station without prices is a data error);
  - every table prices every commodity of the list exactly once (no missing, no duplicates);
  - every price a positive whole number of credits; per commodity per station, `buy > sell`
    strictly (spec FR-002 — no same-station round trip can profit);
  - at most 128 station tables (024's bounds: 8 systems × 16 bodies);
  - failures throw `MarketDataError` naming the broken rule; no partial data is ever returned.
- File shape (`Sources/SwiftSkySimulation/Resources/market.json`, declared in `Package.swift` beside
  `commodities.json`):
  `{ "stations": [ { "id": "sol-gateway", "prices": [ { "commodity": "water", "buy": 12, "sell": 7 }, … ] } ] }`

## MarketPrices (logic layer, value)

One station's table, indexed by commodity index (022's list order):

- `buy: InlineArray<16, Int>` — credits the player pays the station per ton (its asking price);
- `sell: InlineArray<16, Int>` — credits the station pays the player per ton (its bid);
- `subscript(commodityIndex) -> (buy: Int, sell: Int)` — both prices for one commodity.

## MarketDataError (logic layer)

`fileMissing`, `malformed(reason)`, `tooMany(max)`, `duplicateStation(String)`,
`unknownStation(String)` (a table whose id is not a covered station), `missingStation(String)`
(a covered station without a table), `missingPrice(station: String, commodity: String)`,
`duplicatePrice(station: String, commodity: String)`, `nonPositivePrice(station: String,
commodity: String)`, `noSpread(station: String, commodity: String)` (`sell ≥ buy`).
The `CommodityListError` naming pattern (`Commodity.swift:36–48`).

## TradeDirection / TradeRequest (platform layer, pure values)

- `TradeDirection`: `buy` or `sell` — the two ways money flows at a station.
- `TradeRequest`: `direction`, `commodityIndex: Int` (the snapshot row's index), `tons: Int`
  (whole, may be invalid — validated at apply). Sendable, Equatable, platform-owned as
  `MoveOrderRequest` is. `apply(to state: inout SimulationState, market: StationMarketData) ->
  TradeOutcome` maps to the logic transition (R7).

## SimulationState (logic layer, extended)

Adds three fields beside `tickCount`, `ship`, `autopilot`, `plannedPath` (`SimulationState.swift:22–27`),
keeping the value plain and heap-free (about 56 bytes more, ~4.3 KB total):

- `credits: Int` — the wallet. 1,000 at launch (`SimulationState.init`). Changed only by the trade
  transition; never negative (R1).
- `marketOpen: Bool` — false at launch. Opened only by the applied open-market intent while docked
  at a station whose table is loaded; closed by the applied close intent and by undock (026 FR-009's
  transition clears it — R5).
- `tradeReceipt: TradeReceipt` — the last applied trade (R6).

New transitions (the `setOrder` precedent, `SimulationState.swift:54` — pure, headless-testable):

- `openMarket(markets: StationMarketData) -> Bool` — true and `marketOpen = true` only while
  docked at a station with a table; otherwise no change (spec FR-012's not-dockable-planet case
  included: a docked planet is not a station).
- `closeMarket()` — `marketOpen = false`; closing while closed changes nothing.
- `trade(_ direction: TradeDirection, commodity: Int, tons: Int, market: StationMarketData) ->
  TradeOutcome` — the whole buy/sell rule (R4). Check order: docked at a station with a table →
  negative tons → unknown commodity → overflow → then buy: hold space, credits; sell: stock.
  Accept: wallet ± `tons × price` (exact, overflow-checked), hold ± `tons` through the hold's own
  `add`/`remove` (`CargoHold.swift:62–82`, whose rules stay the last word), receipt recorded with
  `seq + 1`. Reject: the reason recorded in the receipt, wallet and hold bit-for-bit unchanged.

## TradeOutcome / TradeRejection / TradeReceipt (logic layer)

- `TradeOutcome`: `accepted` or `rejected(TradeRejection)` — one per applied trade.
- `TradeRejection`: `notDockedAtStation`, `negativeAmount`, `unknownCommodity`, `amountOverflow`,
  `notEnoughHoldSpace`, `notEnoughCredits`, `notEnoughCargoHeld`. The first six map to spec
  FR-006/FR-007/FR-011; `amountOverflow` is FR-009's "rejected, never wrapped" reason.
- `TradeReceipt`: `seq: UInt64` (increments per applied trade — makes every rejection a publishable
  change, R6), `direction`, `commodityIndex`, `tons`, `accepted: Bool`, `rejection:
  TradeRejection?`. Equatable, Sendable, no display strings (FR-016: wording is the catalog's).

## The snapshot's market fields (platform layer, additive to 025's snapshot)

- `marketOpen: Bool` — an open-state field (publishes on the applying frame, 025 FR-005).
- `credits: Int`, `tradeReceipt: TradeReceipt` — data fields (1 Hz cadence, 025 FR-004).
- `marketPrices: InlineArray<16, MarketPriceRow>` with `count` — data fields; `MarketPriceRow` is
  `{buy: Int, sell: Int}` per commodity index. Built only while `marketOpen`; zeroed constants
  while closed, so the closed frame's change check is as cheap as before the feature (R9).
  The hold's rows, capacity, used and free are 025's existing fields, read as they are.
- No strings anywhere in the snapshot: names resolve on the main thread from the commodity list
  the screen model holds once (the launch path loads it already, `GameSurfaceView.swift:172–176`).

## The market screen model (platform layer, additive to 025's model)

One stored property per new field (025 FR-007's per-field rule): `marketOpen`, `credits`,
`receipt`, `marketPrices`. The model also holds the loaded `CommodityList` once (immutable,
main-thread) for row names. Screens read only the model; only a published snapshot sets these.

## The screen (platform layer)

`Sources/SwiftSkyPlatform/Screens/MarketScreen.swift` (001 FR-007a) — opaque, full-scene, over the
surface (027 FR-001's pattern); visibility a pure function of `model.marketOpen`. Per commodity
row: name, buy price, sell price, tons held, a whole-ton amount control, Buy and Sell actions
posting `tradeRequested`. The receipt, when rejected, renders as the named message (text +
VoiceOver announcement). Back posts `closeMarketRequested`; Escape activates Back on macOS. All
wording through `UserFacingText` + `Localizable.xcstrings` keys (R11): `market.title`,
`market.credits`, `market.hold`, `market.buyPrice`, `market.sellPrice`, `market.tonsHeld`,
`market.amount`, `market.buy`, `market.sell`, `market.back`, `market.rejection.*` (one per
user-reachable reason).

## Shipped data tuning (content, retunable without code)

Two stations in the launch system (024's data file gains the second, R3) with tables that leave
`buy > sell` everywhere and make at least two routes profitable (spec FR-003). Starter numbers —
water 10, food 25, ore 40, metals 75, machinery 120, electronics 200 base (022's shipped list):

| Station | water | food | ore | metals | machinery | electronics |
|---------|-------|------|-----|--------|-----------|-------------|
| sol-gateway (024's station) | 12 / 7 | 30 / 18 | 34 / 22 | 80 / 55 | 130 / 95 | 210 / 160 |
| sol-refinery (new, fixed) | 15 / 9 | 35 / 22 | 58 / 45 | 92 / 66 | 150 / 110 | 260 / 230 |

(buy / sell per ton.) Profitable: ore (buy 34 at Gateway, sell 45 at Refinery — 11 cr/t), electronics
(buy 210 at Gateway, sell 230 at Refinery — needs more than the 1,000-credit launch wallet for a
full load, so partial loads). The tests assert the *existence* of a route against the shipped file,
not these margins.
