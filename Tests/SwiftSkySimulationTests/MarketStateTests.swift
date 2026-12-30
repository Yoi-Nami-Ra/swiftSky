import Foundation
import Testing

@testable import SwiftSkySimulation

/// The market's state transitions (028 US4, spec FR-012, FR-011, contracts/trade.md C11–C13,
/// quickstart check 10): `openMarket` opens only while the ship is docked at a station whose
/// table is loaded — the planet edge case and the undocked case answer `false` and change
/// nothing — `closeMarket` closes idempotently, open-while-open and close-while-closed are
/// no-ops, and 026's undock transition clears the flag (C12), so no screen outlives its
/// docking. Every "no change" is bit-for-bit through `StateBits`, the whole state compared.
///
/// The fixtures are the landed siblings' shapes (T002): the shipped launch system (the station
/// Cradle, body index 3; the planet Thistle, index 1; the second station Forge, index 4) and a
/// crafted market whose one table prices the first station — so the same docking answers "open"
/// through the crafted table and "no market" through the empty value, the load-failure
/// degradation the launch path logs and the drain answers (market-data.md C3).
@Suite("Market state")
struct MarketStateTests {
    // MARK: - Fixtures (the landed siblings' shapes, T002)

    /// The shipped launch system (024 FR-008), loaded the way the frame loop loads it: the
    /// station Cradle at body index 3, the planet Thistle at index 1, the second station Forge
    /// at index 4.
    private func launchSystem() throws -> StarSystem {
        try StarSystemList.load().systems[0]
    }

    /// The crafted commodity list the crafted market validates against: two commodities.
    private static let listJSON = """
    { "commodities": [
        { "id": "water", "name": "Water", "basePrice": 10 },
        { "id": "ore", "name": "Ore", "basePrice": 40 }
    ] }
    """

    /// The crafted market, one table for the shipped station `"station"` only — the second
    /// station Forge has no table, the crafted twin of a launch whose data covers one station.
    private static let marketJSON = """
    { "stations": [
        { "id": "station", "prices": [
            { "commodity": "water", "buy": 10, "sell": 8 },
            { "commodity": "ore", "buy": 200, "sell": 120 }
        ] }
    ] }
    """

    /// The crafted market, built through the loader itself so the fixture is a value the launch
    /// path could really have loaded (validated whole, market-data.md C2).
    private func market() throws -> StationMarketData {
        let list = try CommodityList(decoding: Data(Self.listJSON.utf8))
        return try StationMarketData(decoding: Data(Self.marketJSON.utf8), stationIDs: ["station"], list: list)
    }

    /// A state docked at the shipped system's body `index`, at rest like a real docking leaves
    /// it (026 FR-007) — the placement rules being the state's whatever got it there.
    private func dockedState(bodyIndex: Int) throws -> SimulationState {
        var state = SimulationState(tickCount: 11, ship: Ship(), screenOpen: false)
        let body = try launchSystem().bodies[bodyIndex]
        state.docked = DockTarget(
            bodyIndex: bodyIndex,
            centre: body.position(atTick: 0),
            dockingRadius: body.dockingRadius ?? 1
        )
        return state
    }

    // MARK: - openMarket (trade.md C11)

    @Test("Open while docked at a station with a table opens the market and nothing else changes")
    func opensAtAStation() throws {
        let state = try dockedState(bodyIndex: 3)
        var applied = state
        #expect(applied.openMarket(markets: try market(), system: try launchSystem()))
        #expect(applied.marketOpen)
        // The one change is the flag — the expected value is the same state with the flag set,
        // compared bit-for-bit (wallet, receipt, hold, ship, order, path, docking all included).
        var expected = state
        expected.marketOpen = true
        #expect(bits(applied) == bits(expected))
    }

    @Test("Open while docked at a planet answers false and changes nothing (C11's edge case)")
    func planetDockingOpensNothing() throws {
        var state = try dockedState(bodyIndex: 1)
        let before = bits(state)
        #expect(!state.openMarket(markets: try market(), system: try launchSystem()))
        #expect(!state.marketOpen)
        #expect(bits(state) == before)
    }

    @Test("Open while docked at a station without a table answers false and changes nothing")
    func stationWithoutATableOpensNothing() throws {
        // Forge, the second station — a real station the crafted market does not cover: the
        // same answer a load failure gives every station (market-data.md C3's degradation).
        var state = try dockedState(bodyIndex: 4)
        let before = bits(state)
        #expect(!state.openMarket(markets: try market(), system: try launchSystem()))
        #expect(bits(state) == before)

        // And the empty market data itself — the drain's `nil`-load value — answers the same
        // even at the covered station.
        var covered = try dockedState(bodyIndex: 3)
        let coveredBefore = bits(covered)
        #expect(!covered.openMarket(markets: .empty, system: try launchSystem()))
        #expect(bits(covered) == coveredBefore)
    }

    @Test("Open while undocked answers false and changes nothing")
    func undockedOpensNothing() throws {
        var state = SimulationState(tickCount: 3, ship: Ship(), screenOpen: false)
        let before = bits(state)
        #expect(!state.openMarket(markets: try market(), system: try launchSystem()))
        #expect(bits(state) == before)

        // A system that did not load (the launch path's nil) opens nothing either.
        var noSystem = try dockedState(bodyIndex: 3)
        let noSystemBefore = bits(noSystem)
        #expect(!noSystem.openMarket(markets: try market(), system: nil))
        #expect(bits(noSystem) == noSystemBefore)
    }

    @Test("Open while already open is a no-op (C13)")
    func openWhileOpenIsANoOp() throws {
        var state = try dockedState(bodyIndex: 3)
        #expect(state.openMarket(markets: try market(), system: try launchSystem()))
        let before = bits(state)
        #expect(state.openMarket(markets: try market(), system: try launchSystem()))
        #expect(state.marketOpen)
        #expect(bits(state) == before)
    }

    @Test("Reopening drops an earlier visit's rejection and keeps the sequence; open-while-open keeps it")
    func reopeningDropsAStaleRejection() throws {
        var state = try dockedState(bodyIndex: 3)
        #expect(state.openMarket(markets: try market(), system: try launchSystem()))
        let outcome = state.trade(.sell, commodity: 0, amount: 1, market: try market(), system: try launchSystem())
        #expect(outcome == .rejected(.notEnoughCargoHeld))

        // A second open intent while the market is up must not wipe the message being shown.
        #expect(state.openMarket(markets: try market(), system: try launchSystem()))
        #expect(state.tradeReceipt.rejection == .notEnoughCargoHeld)

        state.closeMarket()
        #expect(state.openMarket(markets: try market(), system: try launchSystem()))
        #expect(state.tradeReceipt.rejection == nil)
        #expect(state.tradeReceipt.seq == 1)
    }

    // MARK: - closeMarket (trade.md C12)

    @Test("Close closes an open market, touching nothing else")
    func closesAnOpenMarket() throws {
        var state = try dockedState(bodyIndex: 3)
        #expect(state.openMarket(markets: try market(), system: try launchSystem()))
        let open = state
        state.closeMarket()
        #expect(!state.marketOpen)
        // The close touches only the flag: the expected value is the open state with the flag
        // cleared, compared bit-for-bit (wallet, receipt, hold and docking included, C12).
        var expected = open
        expected.marketOpen = false
        #expect(bits(state) == bits(expected))
    }

    @Test("Close while closed changes nothing — idempotent, closeScreen()'s precedent")
    func closeWhileClosedIsANoOp() throws {
        var state = try dockedState(bodyIndex: 3)
        let before = bits(state)
        state.closeMarket()
        #expect(!state.marketOpen)
        #expect(bits(state) == before)
    }

    // MARK: - The undock clear (trade.md C12, 026 FR-009)

    @Test("Undocking clears the open flag — no screen outlives its docking (C12)")
    func undockClearsTheFlag() throws {
        var state = try dockedState(bodyIndex: 3)
        #expect(state.openMarket(markets: try market(), system: try launchSystem()))
        #expect(state.marketOpen)
        state.undock()
        #expect(!state.marketOpen)
        #expect(state.docked == nil)
    }

    @Test("An order undocks first, so the market closes with it (026 FR-004's path)")
    func orderClearsTheFlag() throws {
        var state = try dockedState(bodyIndex: 3)
        #expect(state.openMarket(markets: try market(), system: try launchSystem()))
        #expect(state.setOrder(to: Vector2(x: 100, y: 100), system: try launchSystem()) != nil)
        #expect(!state.marketOpen)
        #expect(state.docked == nil)
    }

    @Test("Undock while the market is closed is 026's own transition, nothing more")
    func undockWhileClosedIsUnchanged() throws {
        var state = try dockedState(bodyIndex: 3)
        let before = state
        state.undock()
        #expect(!state.marketOpen)
        #expect(state.docked == nil)
        // The expected value is the before-state run through 026's transition alone: the market's
        // fields ride along untouched (the expected copy is undocked with the flag already
        // false, which it was).
        var expected = before
        expected.undock()
        #expect(bits(state) == bits(expected))
    }
}
