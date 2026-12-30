import SwiftSkySimulation

/// "Trade this many items of that commodity at the docked station" (028 spec FR-014,
/// contracts/trade.md, research R7).
///
/// Posted by the market screen's Buy and Sell actions, carried into the frame loop inside
/// `SurfaceEvent.tradeRequested`, and applied there at a frame boundary, in queue order with
/// every other event. It lives in the platform layer because it is the surface's posted value —
/// the `MoveOrderRequest` precedent — and maps onto the logic layer's trade transition, exactly
/// as `MoveOrderRequest.apply(to:camera:system:)` maps onto `setOrder`: the rule is the logic
/// layer's, on its own data, and this value owns none of it (the screen must never decide a
/// trade outcome, FR-017).
///
/// The commodity is an index — the snapshot row's — and `amount` is whole and may be invalid:
/// both are validated at apply, never by the screen. A stale index is `unknownCommodity`, never
/// a crash (the hold's index-API trust boundary, `CargoHold.swift:62`). One case with the
/// direction in the payload rather than `buyRequested`/`sellRequested`: the two differ by one
/// field, and the drain, the log line and the tests would otherwise exist twice.
public struct TradeRequest: Sendable, Equatable {
    /// Which way money flows: `.buy` or `.sell`.
    public let direction: TradeDirection

    /// The snapshot row's commodity index; validated at apply.
    public let commodityIndex: Int

    /// Whole items; may be invalid — validated at apply.
    public let amount: Int

    public init(direction: TradeDirection, commodityIndex: Int, amount: Int) {
        self.direction = direction
        self.commodityIndex = commodityIndex
        self.amount = amount
    }

    /// Applies the request through the logic transition `SimulationState.trade(
    /// _:commodity:amount:market:system:)` — a pure mapping that adds no rule of its own
    /// (contracts/trade.md C14): the same state and the same inputs give the same outcome and
    /// the same state, applied headlessly or through the loop. `market` is the loaded station
    /// market and `system` the loaded launch system, both handed in by the frame loop like the
    /// move order's camera and system — the docked station the trade prices at is the state's
    /// own fact, and the request carries no station of its own to disagree with it (FR-011).
    ///
    /// Pure and allocation-free: one call into the logic transition, no state reads beyond its
    /// arguments, nothing built here (research R7).
    public func apply(
        to state: inout SimulationState,
        market: StationMarketData,
        system: StarSystem?
    ) -> TradeOutcome {
        state.trade(direction, commodity: commodityIndex, amount: amount, market: market, system: system)
    }
}
