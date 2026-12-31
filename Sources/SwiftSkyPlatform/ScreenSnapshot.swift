import SwiftSkySimulation

/// Both of one commodity's station prices, the market snapshot's row value (028
/// contracts/market-screen.md C1–C5, data-model §"The snapshot's market fields"): whole credits
/// per item — `buy` what the player pays the station, `sell` what the station pays the player.
/// `InlineArray` is not `Equatable`, so the row and the whole snapshot's rows compare through
/// `ScreenSnapshot`'s own `==`. A plain value, no strings, no heap.
public struct MarketPriceRow: Sendable, Equatable {
    /// Credits the player pays the station per item of the commodity at this row's index.
    public var buy: Int
    /// Credits the station pays the player per item of the commodity at this row's index.
    public var sell: Int

    public init(buy: Int, sell: Int) {
        self.buy = buy
        self.sell = sell
    }
}

/// What one publish carries from the frame loop to the main thread (025 FR-001, contracts C1–C3,
/// data-model §1): the docked screen's open state and the open screen's data — the docked flag
/// (026's docked state as one bit), the docked body's display name and the docked body's kind
/// (027, contracts/snapshot-and-model.md S1–S3) — and since 028 the market screen's own state and
/// data (contracts/market-screen.md C1–C5): `marketOpen` beside the docked flag, the wallet, the
/// last trade's receipt, the docked station's price rows and the hold facts the market screen
/// shows — 025's hold fields, which 027 retired with its proof screen, return here for the
/// market, the one screen that shows the hold (the market-screen contract's "the hold's rows,
/// capacity, used and free … read as they are" reconciled to the landed code: the fields were
/// retired, so this feature re-adds them for the market alone).
///
/// ## Sources, read-only
///
/// Built from the frame's **final** simulation state — the latest tick after step 4's advance, the
/// state the debug overlay reads (015 FR-005) — never the drawn, interpolated pose (FR-001). The
/// flag is `state.docked != nil` (026 FR-007): the screen state and the docked state are one fact
/// in the logic layer, so the screen is visible exactly while the state names a body. The name and
/// kind are the docked body's facts from 024's validated data, resolved through the launch system —
/// the platform layer's only holder of it, the same resolution the docked log line makes (026
/// FR-013, contract C13). The market's fields come from the state's own wallet, receipt, hold and
/// market-open fact, with the docked station's table handed in by the caller — the frame loop,
/// which holds the loaded market beside the loaded system (028 contracts/market-data.md C1). A
/// copy, never an alias: no reference into the loop's state crosses, and the loop keeps no
/// UI-facing state beyond the channel's `lastPublished` (FR-001).
///
/// ## Built only while the market is open (C4, FR-017)
///
/// The market's data fields — the wallet, the receipt, the price rows, the hold facts — are built
/// only while `state.marketOpen` is true, and are zeroed constants while it is closed: a closed
/// market has no consumer, so no station table is resolved and no row is filled on any frame of
/// the docked (or flying) game, keeping the closed frame's change check as cheap as before this
/// feature (research R9, R12). The open and close transitions themselves carry the flag on the
/// applying frame (C1, 025 FR-005).
///
/// ## Heap-free
///
/// The whole snapshot is a stack value: the name is a shared string value (a copy-on-write retain,
/// not a malloc), the kind a case value, the flags `Bool`s, and the market's fields plain integers
/// and fixed-capacity `InlineArray`s — 16 rows of two `Int`s, 16 hold slots — so building and
/// comparing a snapshot allocates nothing (FR-002, contract C3, S3) — the per-frame change check
/// costs nothing wherever it runs. No strings anywhere in the market's fields: row names resolve
/// on the main thread from the commodity list the screen model holds once (C12, research R9).
///
/// Equality is exact, field by field — no tolerances (FR-003, data-model §1): a one-letter name
/// difference is a change, and the channel's cadence alone bounds the publish rate. `String.==`'s
/// fast path is the identity check, so comparing the shared name costs nothing in steady state.
/// The receipt's `seq` makes every applied trade — a repeated identical rejection included — an
/// unequal value, so the change-driven rule never swallows one (C3, research R6).
///
/// Compiler-checked `Sendable` (001 FR-030): every field is a value, so the hop across to the main
/// actor is safe by construction. Compiled in every build — it is the mechanism, not a debug aid.
public struct ScreenSnapshot: Sendable, Equatable {
    /// The most market rows a snapshot carries, equal to `CommodityList.maxCommodities`.
    public static let maxMarketRows = 16

    /// Whether the ship is docked — the docked screen's open state, 026's docked state as one bit
    /// (contracts S1, S2): set exactly when the docked state names a body.
    public var isDocked: Bool

    /// The docked body's display name (024's validated data), or `nil` when not docked — carried
    /// as a shared string value, so the build's copy is a retain, not an allocation (S3).
    public var dockedBodyName: String?

    /// The docked body's kind — planet or station, never a star (a star is not dockable, 026
    /// FR-002) — or `nil` when not docked.
    public var dockedBodyKind: BodyKind?

    /// Whether the market screen is open (028 contracts/market-screen.md C1, trade.md C11): an
    /// open-state field — a change publishes on the applying frame, ahead of the data cadence
    /// (025 FR-005), which is what makes the screen appear and disappear without waiting.
    public var marketOpen: Bool

    /// The wallet, in whole credits (C2): a data field under the 1.0 s cadence, built only while
    /// the market is open and `0` while closed.
    public var credits: Int

    /// The last applied trade (C3): a data field whose `seq` advances on every applied trade, so a
    /// repeated identical rejection still publishes. The zero receipt while closed — and the
    /// launch receipt (`seq == 0`, no rejection) any open carries until a trade applies.
    public var tradeReceipt: TradeReceipt

    /// The docked station's prices, per commodity index (C4): `buy` then `sell` per row, built
    /// only while the market is open — zeroed rows while closed. Slots outside
    /// `0..<marketPriceCount` are not the table's to answer for.
    public var marketPrices: InlineArray<16, MarketPriceRow>

    /// How many market rows are priced — the validated table's own count, `1...16` while open,
    /// `0` while closed.
    public var marketPriceCount: Int

    /// Items of each commodity the hold carries, per commodity index (FR-013): the market screen's
    /// per-row "held" figure, built only while the market is open — zeroed while closed.
    public var holdAmounts: InlineArray<16, Int>

    /// The hold's used cargo units (FR-013): built only while the market is open, `0` while closed.
    public var holdUsed: Int

    /// The hold's capacity in cargo units (FR-013): built only while the market is open, `0` while
    /// closed. The free space is the capacity less the used — a pure display derivation.
    public var holdCapacity: Int

    /// Whether the galaxy map is open (SKY-56): an open-state field, published on the applying frame.
    public var mapOpen: Bool

    /// The map's selection; a change publishes at once. This and the two below are built only while the map
    /// is open, and are `nil`, the new game's chart and `0` while it is closed. Copies share the route's and
    /// the chart's storage, so building them allocates nothing.
    public var mapPlot: MapPlot?
    public var chart: GalaxyChart
    public var currentSystemIndex: Int

    /// The receipt of no trade (research R6): the launch value — `seq == 0`, naming no trade —
    /// which is also the zeroed closed-market field, so a closed snapshot's receipt never shows.
    public static let noTrade = TradeReceipt(
        seq: 0, direction: .buy, commodityIndex: 0, amount: 0, accepted: false, rejection: nil
    )

    /// Creates a snapshot from explicit fields. The market fields default to the closed-market
    /// constants, so the pre-market shape — the docked flag, name and kind alone — reads exactly
    /// as 027's screen left it (every existing publish and test unchanged).
    public init(
        isDocked: Bool,
        dockedBodyName: String?,
        dockedBodyKind: BodyKind?,
        marketOpen: Bool = false,
        credits: Int = 0,
        tradeReceipt: TradeReceipt = ScreenSnapshot.noTrade,
        marketPrices: InlineArray<16, MarketPriceRow> = InlineArray(
            repeating: MarketPriceRow(buy: 0, sell: 0)
        ),
        marketPriceCount: Int = 0,
        holdAmounts: InlineArray<16, Int> = InlineArray(repeating: 0),
        holdUsed: Int = 0,
        holdCapacity: Int = 0,
        mapOpen: Bool = false,
        mapPlot: MapPlot? = nil,
        chart: GalaxyChart = .newGame,
        currentSystemIndex: Int = 0
    ) {
        self.isDocked = isDocked
        self.dockedBodyName = dockedBodyName
        self.dockedBodyKind = dockedBodyKind
        self.marketOpen = marketOpen
        self.credits = credits
        self.tradeReceipt = tradeReceipt
        self.marketPrices = marketPrices
        self.marketPriceCount = marketPriceCount
        self.holdAmounts = holdAmounts
        self.holdUsed = holdUsed
        self.holdCapacity = holdCapacity
        self.mapOpen = mapOpen
        self.mapPlot = mapPlot
        self.chart = chart
        self.currentSystemIndex = currentSystemIndex
    }

    /// Creates a snapshot from the frame's final simulation state (FR-001): the latest tick, never
    /// the drawn pose. The name and kind are resolved through the loaded system, which the caller
    /// holds (the platform layer's only holder of it, C13); `nil` — no system, or a stale index
    /// the docked state cannot produce — degrades to a nameless, kindless docked flag, which the
    /// screen's title fallback answers (FR-004). The market's fields are resolved through the
    /// same system plus the loaded `market` (the docked station's table, keyed by the body's id —
    /// the same resolution the trade rule's first check makes) and **only while
    /// `state.marketOpen`**: a closed market carries the zeroed constants and no table lookup at
    /// all (C4).
    public init(state: SimulationState, system: StarSystem?, market: StationMarketData = .empty) {
        self.isDocked = state.docked != nil
        let dockedBody: StarSystemBody?
        if let docked = state.docked, let system, system.bodies.indices.contains(docked.bodyIndex) {
            // One value copy of the body — the name's copy is a retain and the kind a case value, so
            // the whole build allocates nothing (S3).
            dockedBody = system.bodies[docked.bodyIndex]
        } else {
            dockedBody = nil
        }
        self.dockedBodyName = dockedBody?.name
        self.dockedBodyKind = dockedBody?.kind

        self.mapOpen = state.mapOpen
        self.mapPlot = state.mapOpen ? state.mapPlot : nil
        self.chart = state.mapOpen ? state.chart : .newGame
        self.currentSystemIndex = state.mapOpen ? state.currentSystemIndex : 0

        // The market's open-state field, whatever the data's state (C1): the open/close transition
        // publishes through this flag on the applying frame.
        self.marketOpen = state.marketOpen
        // A closed market builds no rows and carries no data (C4, FR-017): the constants keep the
        // closed frame's candidate equal to the last published one without touching the market.
        guard state.marketOpen,
              let body = dockedBody,
              body.kind == .station,
              let prices = market.prices(ofStation: body.id)
        else {
            self.credits = 0
            self.tradeReceipt = Self.noTrade
            self.marketPrices = InlineArray(repeating: MarketPriceRow(buy: 0, sell: 0))
            self.marketPriceCount = 0
            self.holdAmounts = InlineArray(repeating: 0)
            self.holdUsed = 0
            self.holdCapacity = 0
            return
        }
        // An open market carries the screen's whole data (C2): the wallet, the last applied
        // trade's receipt, the docked station's price rows and the hold's facts — plain integer
        // copies, allocation-free.
        self.credits = state.credits
        self.tradeReceipt = state.tradeReceipt
        var rows = InlineArray<16, MarketPriceRow>(repeating: MarketPriceRow(buy: 0, sell: 0))
        var amounts = InlineArray<16, Int>(repeating: 0)
        // The player ship's hold, copied once (030): `playerShip` is a value copy out of
        // the table, so the loop reads the hold, not the ship, per commodity.
        let hold = state.playerShip.hold
        var index = 0
        while index < prices.count {
            rows[index] = MarketPriceRow(buy: prices[index].buy, sell: prices[index].sell)
            amounts[index] = hold.amount(of: index)
            index += 1
        }
        self.marketPrices = rows
        self.marketPriceCount = prices.count
        self.holdAmounts = amounts
        self.holdUsed = hold.used
        self.holdCapacity = hold.capacity
    }

    /// Equal when every field is — exact, no tolerances (FR-003), the market's rows and hold
    /// slots compared value by value (`InlineArray` is not `Equatable`, the `CargoHold.==`
    /// precedent), every slot so a change anywhere is a change.
    public static func == (lhs: ScreenSnapshot, rhs: ScreenSnapshot) -> Bool {
        lhs.isDocked == rhs.isDocked
            && lhs.dockedBodyName == rhs.dockedBodyName
            && lhs.dockedBodyKind == rhs.dockedBodyKind
            && lhs.marketOpen == rhs.marketOpen
            && lhs.credits == rhs.credits
            && lhs.tradeReceipt == rhs.tradeReceipt
            && lhs.marketPriceCount == rhs.marketPriceCount
            && lhs.holdUsed == rhs.holdUsed
            && lhs.holdCapacity == rhs.holdCapacity
            && lhs.mapOpen == rhs.mapOpen
            && lhs.mapPlot == rhs.mapPlot
            && lhs.chart == rhs.chart
            && lhs.currentSystemIndex == rhs.currentSystemIndex
            && rowsEqual(lhs.marketPrices, rhs.marketPrices)
            && amountsEqual(lhs.holdAmounts, rhs.holdAmounts)
    }

    /// Row-by-row price equality, every slot: the `==`'s market half, shared with the model's
    /// per-field comparison (025 FR-007) so both compare the same way.
    static func rowsEqual(_ lhs: InlineArray<16, MarketPriceRow>, _ rhs: InlineArray<16, MarketPriceRow>) -> Bool {
        var index = 0
        while index < Self.maxMarketRows {
            if lhs[index] != rhs[index] { return false }
            index += 1
        }
        return true
    }

    /// Slot-by-slot hold equality, every slot: the `==`'s hold half, shared with the model's
    /// per-field comparison.
    static func amountsEqual(_ lhs: InlineArray<16, Int>, _ rhs: InlineArray<16, Int>) -> Bool {
        var index = 0
        while index < Self.maxMarketRows {
            if lhs[index] != rhs[index] { return false }
            index += 1
        }
        return true
    }
}
