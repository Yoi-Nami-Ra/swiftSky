# Contract: Station Market Data

**Feature**: `028-station-market` | **Module**: `SwiftSkySimulation`

The market's data half: per-station prices, loaded and validated once. Shapes in
[data-model.md](../data-model.md), reasons in [research.md](./../research.md) (R2, R3, R14). The
trade rules that *use* the data are in [trade.md](./trade.md).

## `public struct StationMarketData: Sendable` (loaded once, immutable)

```swift
public struct MarketPrices: Sendable, Equatable {
    public subscript(commodityIndex: Int) -> (buy: Int, sell: Int) { get }
}

public enum MarketDataError: Error, Equatable, Sendable { /* data-model.md's ten cases */ }

public init(decoding data: Data, stationIDs: [String], list: CommodityList) throws(MarketDataError)
public static func load() throws(MarketDataError)                      // market.json, Bundle.module
public static func load(from bundle: Bundle) throws(MarketDataError)   // the testable fileMissing path
public func prices(ofStation id: String) -> MarketPrices?
```

`stationIDs` are the station body ids of the **launch system** — the one system the game draws
until jumping exists (specs/024's Clarifications) — handed in by the launch setup, which keeps
this the one integration point with 024's loader; this contract does not name its type.

### Guarantees

| # | Given | Then |
|---|-------|------|
| C1 | the shipped `market.json`, the shipped `commodities.json` and the launch system's station ids | loading succeeds; every covered station has a table, every table prices every commodity of the list exactly once, every price is a positive whole number of credits, and per commodity per station `buy > sell` strictly (spec FR-001, FR-002) |
| C2 | a covered station with no table, a table for an id not covered, a table missing or duplicating a commodity, a zero or negative price, a station whose `sell ≥ buy` for any commodity, a malformed file, more than 128 tables | loading throws the `MarketDataError` case naming the broken rule; no partial data is returned (spec FR-002; the `CommodityListError` pattern, `Commodity.swift:36–48`) |
| C3 | a launch whose market file fails to load | the failure is logged once on the launch path and the game runs without a market — Trade opens nothing; no crash, no partial prices (024 FR-008's precedent, 022 research R5) |
| C4 | the data as shipped | at least two stations exist whose prices make a profitable route possible — one commodity whose sell at one station strictly exceeds its buy at another (spec FR-003); **not** a load rule: a well-formed table set with no route loads fine (spec FR-003's second half; tested against the shipped file, SC-003) |
| C5 | a body id that is not a station in the data (a planet, a star) | `prices(ofStation:)` returns `nil`; no table exists for it (the no-market-at-planets decision, spec Clarifications) |
| C6 | any loaded value | it is immutable and `Sendable`, handed to the frame's context once and never reloaded or mutated while the game runs (fixed prices for the whole session, spec FR-001; SKY-69 owns changing them) |

## The shipped data file

`Sources/SwiftSkySimulation/Resources/market.json`, declared in `Package.swift` beside
`commodities.json` (`.copy`, byte-identical shipping). Shape and starter tuning in
[data-model.md](../data-model.md); the second station row it needs in the launch system's data
file is specs/024's additive boundary (research R3): a fixed dockable station body, kind station,
docking radius per 026 FR-008, positioned within a short flight of the first — 024's format and
contracts unchanged.
