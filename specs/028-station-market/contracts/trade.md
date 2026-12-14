# Contract: Trades, the Wallet and the Market Intents

**Feature**: `028-station-market` | **Modules**: `SwiftSkySimulation` (rules, state) and
`SwiftSkyPlatform` (request value, event queue, log lines)

The trade rules — the money and cargo arithmetic — and the intents that reach them. Shapes in
[data-model.md](../data-model.md), reasons in [research.md](../research.md) (R1, R4–R8, R14). The
data the rules read is [market-data.md](./market-data.md); the screen that posts the intents is
[market-screen.md](./market-screen.md).

## `SimulationState` extensions (logic layer; the `setOrder` precedent, `SimulationState.swift:54`)

```swift
public private(set) var credits: Int        // 1,000 at launch; never negative; trades only
public private(set) var marketOpen: Bool     // false at launch; opened only docked-at-a-station
public private(set) var tradeReceipt: TradeReceipt

@discardableResult
public mutating func trade(_ direction: TradeDirection, commodity: Int, tons: Int,
                           market: StationMarketData) -> TradeOutcome
public mutating func openMarket(markets: StationMarketData) -> Bool   // true iff it opened
public mutating func closeMarket()                                    // closing while closed: no change
// 026 FR-009's undock transition also sets marketOpen = false (this feature's one edit
// inside a sibling's transition — research R5)
```

### Guarantees — the wallet

| # | Given | Then |
|---|-------|------|
| C1 | a state at launch | `credits == 1_000`, `marketOpen == false`, the receipt's `seq == 0` (spec FR-004) |
| C2 | any sequence of accepted and rejected trades | `credits >= 0` always; credits change only through `trade`; nothing else in the state's public surface writes them (spec FR-004, SC-002) |

### Guarantees — a buy

| # | Given | Then |
|---|-------|------|
| C3 | docked at a station, N ≥ 0 tons of a listed commodity, N ≤ the hold's free tons, and N × buy price ≤ credits, all without overflow | accepted: credits decrease by exactly N × buy price, the hold gains exactly N tons, the receipt records the acceptance with `seq + 1` (spec FR-006) |
| C4 | a buy costing exactly the wallet | accepted; credits are 0 — a zero wallet is valid (spec FR-006, US1-2) |
| C5 | credits one short, free tons one short, a negative amount, an unlisted commodity index, a docked planet or no docking at all, or a crafted price whose N × price overflows whole-credit arithmetic | rejected with the matching `TradeRejection` (`notEnoughCredits`, `notEnoughHoldSpace`, `negativeAmount`, `unknownCommodity`, `notDockedAtStation`, `amountOverflow`); wallet and hold are bit-for-bit unchanged; only the receipt changed (spec FR-006, FR-009, FR-011; SC-002's exact scope) |
| C6 | a buy of 0 tons | accepted, nothing changes but the receipt (spec FR-008; 022 FR-006's precedent) |

### Guarantees — a sell

| # | Given | Then |
|---|-------|------|
| C7 | docked at a station, N ≥ 0 tons of a listed commodity, the hold holding at least N, without overflow | accepted: credits increase by exactly N × sell price, the hold loses exactly N tons (spec FR-007) |
| C8 | one ton more than held, a negative amount, an unlisted index, a docked planet or no docking, or overflowing proceeds | rejected with the matching reason, wallet and hold bit-for-bit unchanged (spec FR-007, FR-011) |
| C9 | selling exactly the amount held | accepted; the commodity is at 0 tons (spec FR-007, US2-3) |

### Guarantees — the check order (what a test may pin)

| # | Given | Then |
|---|-------|------|
| C10 | a trade violating more than one rule | the reason is deterministic: docked-at-station → negative → unknown → overflow → hold space (buy) / stock (sell) → credits (buy); the logic suites pin the order (research R4) |

### Guarantees — the market-open flag

| # | Given | Then |
|---|-------|------|
| C11 | the open-market intent applied while docked at a station with a loaded table | `marketOpen == true`; while docked at a planet, at a station without a table, or undocked, it changes nothing and returns false (spec FR-012, the planet edge case). Opening a closed market drops an earlier visit's rejection from the receipt and keeps its `seq` |
| C12 | the close intent, or 026's undock transition | `marketOpen == false` — undock clears it even if the close intent never came (spec FR-012's close-on-undock) |
| C13 | intents applied in queue order | several trades posted together apply first-posted-first, each against the state the previous left — a stale-screen double-tap cannot overdraw the wallet or overload the hold (spec FR-010, the stale-screen edge case) |

## `TradeRequest` and the `SurfaceEvent` cases (platform layer)

```swift
public struct TradeRequest: Sendable, Equatable {     // platform-owned, as MoveOrderRequest is
    public let direction: TradeDirection               // .buy or .sell
    public let commodityIndex: Int                      // the snapshot row's index
    public let tons: Int                                // whole tons; validated at apply
    public func apply(to state: inout SimulationState, market: StationMarketData) -> TradeOutcome
}

// SurfaceEvent gains:
case openMarketRequested        // posted by 027 FR-006's Trade entry — one definition, one seam
case closeMarketRequested       // posted by the market screen's Back
case tradeRequested(TradeRequest)
```

Applied at the drain, in queue order, at a frame boundary — the move orders' contract
(`SurfaceEvent.swift:14–19`, `FrameLoop.swift:265–314`, 001 FR-031). Posting allocates on the
posting thread, never the loop's (025 FR-010). The market data value the apply needs is the one
loaded at launch and owned by the surface host's setup — the same one-frame-context discipline as
`lastDrawnCamera` (constitution I).

### Guarantees

| # | Given | Then |
|---|-------|------|
| C14 | a request applied through the loop or headlessly against the same state and market | the same outcome and the same state — the request is a pure mapping onto the logic transition (research R7) |
| C15 | a request naming a commodity index the state's list does not know | rejected `unknownCommodity`, never a crash (the hold's index-API trust boundary, `CargoHold.swift:62`) |
| C16 | Debug and instrumented Release builds | every applied `openMarketRequested`, `closeMarketRequested` and `tradeRequested` writes one log line — subsystem `com.swiftsky.app`, category `frame`, outside the counted stretch, in the order applied — `trade buy water 5 accepted`, `trade sell ore 3 rejected notEnoughCredits`, `market open`, `market close` (025 FR-010's rule for every applied screen intent; the `pendingOrderLines` pattern, `FrameLoop.swift:88–95`; research R8) |
| C17 | a plain Release build | no market log line, no intent case's parsing, no trade formatting — only the values the state carries (025 FR-010's build rule, 019's build is the one that logs) |
