import Foundation
import SwiftSkySimulation
import Testing

@testable import SwiftSkyPlatform

/// The buy half of `TradeRequest`'s contract (028 US1, contracts/trade.md C14, C15, C13's pure
/// form, research R7, quickstart check 11): the posted value is a pure mapping onto the logic
/// transition — `apply(to:market:system:)` headlessly produces the same outcome and the same
/// state as `SimulationState.trade(_:commodity:amount:market:system:)` for the same inputs — an
/// unknown commodity index is `unknownCommodity`, never a crash (the hold's index-API trust
/// boundary), and requests applied in sequence each see the state the previous left, the pure
/// form of the queue-order rule a stale-screen double-tap exercises (C13). The sell half is
/// pinned here too — the same mapping for `.sell` against a loaded hold, and the double-tap
/// against a wallet that fits only one buy (the spec's stale-screen edge case). The loop-drain
/// half (the queue itself, the log line) is a later story's task; this suite calls `apply`
/// exactly as the frame loop's `tradeRequested` drain will, headlessly — the
/// `MoveOrderRequestTests` precedent.
///
/// The fixtures are the landed siblings' shapes (T002): the shipped launch system
/// (`StarSystemList.load()`, the `MoveOrderRequestTests` precedent — the station Cradle, body
/// index 3, id `"station"`, fixed at (400, 0)) and a crafted market whose water is 10 cr each —
/// the same 1,000-credit launch wallet, whole-number arithmetic the two paths must agree on
/// bit-for-bit (`==` on the state, the receipt included). A missing or bad bundled system file
/// fails the tests here rather than passing them vacuously.
@Suite("Trade request")
struct TradeRequestTests {
    // MARK: - Fixtures (the landed siblings' shapes, T002)

    /// The shipped launch system (024 FR-008), loaded the way the frame loop loads it: the
    /// station Cradle at body index 3 (fixed (400, 0), docking radius 100).
    private func launchSystem() throws -> StarSystem {
        try StarSystemList.load().systems[0]
    }

    /// The crafted commodity list the crafted market validates against: two commodities, so
    /// the priced count is 2 and index 2 is the unknown one.
    private static let listJSON = """
    { "commodities": [
        { "id": "water", "name": "Water", "basePrice": 10 },
        { "id": "ore", "name": "Ore", "basePrice": 40 }
    ] }
    """

    /// The crafted market, one table for the shipped station `"station"`: water buy 10, so a
    /// buy of 5 items moves the 1,000-credit launch wallet by exactly 50 — small whole numbers the
    /// two paths' agreement pins exactly.
    private static let marketJSON = """
    { "stations": [
        { "id": "station", "prices": [
            { "commodity": "water", "buy": 10, "sell": 5 },
            { "commodity": "ore", "buy": 200, "sell": 120 }
        ] }
    ] }
    """

    /// The crafted market, built through the loader itself so the fixture is a value the
    /// launch path could really have loaded.
    private func market() throws -> StationMarketData {
        let list = try CommodityList(decoding: Data(Self.listJSON.utf8))
        return try StationMarketData(decoding: Data(Self.marketJSON.utf8), stationIDs: ["station"], list: list)
    }

    /// Cradle's dock target in the shipped system: body index 3, fixed at (400, 0), radius 100.
    private let cradle = DockTarget(bodyIndex: 3, centre: Vector2(x: 400, y: 0), dockingRadius: 100)

    /// A state docked at the crafted market's station with the launch wallet (1,000 credits)
    /// and a 20-unit hold.
    private func dockedState() -> SimulationState {
        var state = SimulationState(tickCount: 7, ship: Ship(hold: CargoHold(capacity: 20)))
        state.docked = cradle
        return state
    }

    /// A crafted loaded hold — `amountPerCommodity[i]` items of commodity `i` in a 20-unit hold: the
    /// sell cases' stock, a crafted initial condition exactly like the docked fact itself.
    private func loadedHold(_ amountPerCommodity: [Int]) -> CargoHold {
        var hold = CargoHold(capacity: 20)
        var index = 0
        while index < amountPerCommodity.count {
            _ = hold.add(amountPerCommodity[index], of: index, size: 1)
            index += 1
        }
        return hold
    }

    /// A state docked at the crafted market's station with the launch wallet and a loaded
    /// hold — the sell cases' starting point.
    private func dockedState(hold: CargoHold) -> SimulationState {
        var state = SimulationState(tickCount: 7, ship: Ship(hold: hold))
        state.docked = cradle
        return state
    }

    // MARK: - C14: the pure mapping

    @Test(
        "apply headlessly is the logic transition: the same outcome and the same state for the same inputs (C14)",
        arguments: [
            (0, 5),    // the nominal buy: accepted, credits 950, hold 5 items
            (0, 0),    // the zero-amount no-op: accepted, only the receipt
            (0, 20),   // exactly the free cargo units: accepted, the hold full
            (0, 21),   // one item too many: notEnoughHoldSpace
            (1, 5),    // 5 items of ore at 200: exactly the wallet, credits 0
            (0, -1),   // a negative amount: negativeAmount
            (1, 6),    // 1,200 cr against 1,000: notEnoughCredits
        ]
    )
    func applyIsTheLogicTransition(commodity: Int, amount: Int) throws {
        let market = try market()
        let system = try launchSystem()
        let request = TradeRequest(direction: .buy, commodityIndex: commodity, amount: amount)

        // The request's path: exactly what the frame loop's tradeRequested drain calls.
        var throughRequest = dockedState()
        let requestOutcome = request.apply(to: &throughRequest, market: market, system: system)

        // The logic transition's path, on a second copy of the same launch state.
        var throughTransition = dockedState()
        let transitionOutcome = throughTransition.trade(
            .buy, commodity: commodity, amount: amount, market: market, system: system
        )

        // C14: the same outcome and the same state — the request owns no rule of its own.
        #expect(requestOutcome == transitionOutcome)
        #expect(throughRequest == throughTransition)
    }

    // MARK: - C15: the unknown index

    @Test("A request naming an unknown commodity index is rejected unknownCommodity, never a crash (C15)")
    func unknownCommodityNeverCrashes() throws {
        let market = try market()
        let system = try launchSystem()

        // The crafted table prices 2 commodities (indices 0..<2): every index outside is
        // unknown, negative and far-past included — the request applies, rejects and returns.
        for index in [2, 99, -1] {
            var state = dockedState()
            let before = state
            let outcome = TradeRequest(direction: .buy, commodityIndex: index, amount: 1)
                .apply(to: &state, market: market, system: system)
            #expect(outcome == .rejected(.unknownCommodity))
            // The wallet and hold are unchanged and the receipt records the rejection.
            #expect(state.credits == before.credits)
            #expect(state.playerShip == before.playerShip)
            #expect(state.tradeReceipt.seq == before.tradeReceipt.seq + 1)
            #expect(state.tradeReceipt.rejection == .unknownCommodity)
        }
    }

    // MARK: - C13's pure form: the sequence

    @Test("Two requests applied in sequence each see the state the first left (C13, pure form)")
    func sequence() throws {
        let market = try market()
        let system = try launchSystem()
        var state = dockedState()

        // The first request: 20 items of water at 10 — the whole free hold, accepted, the wallet
        // down to 800 and the hold full.
        let first = TradeRequest(direction: .buy, commodityIndex: 0, amount: 20)
        #expect(first.apply(to: &state, market: market, system: system) == .accepted)
        #expect(state.credits == 800)
        #expect(state.playerShip.hold.used == 20)
        #expect(state.tradeReceipt.seq == 1)

        // The second request — the same one again, the stale-screen double-tap: against the
        // launch state it was accepted, against the state the first left it is the hold's
        // rejection. A queued duplicate cannot overload the hold or overdraw the wallet.
        let second = TradeRequest(direction: .buy, commodityIndex: 0, amount: 20)
        #expect(second.apply(to: &state, market: market, system: system) == .rejected(.notEnoughHoldSpace))
        #expect(state.credits == 800)
        #expect(state.playerShip.hold.used == 20)
        #expect(state.tradeReceipt.seq == 2)
        #expect(state.tradeReceipt.rejection == .notEnoughHoldSpace)

        // A third request sees the state the second left, not the launch state: 15 items of water
        // is affordable (150 of the 800 left) but the hold is still full — rejected again, the
        // wallet and hold once more bit-for-bit unchanged, the sequence once more advanced.
        let third = TradeRequest(direction: .buy, commodityIndex: 0, amount: 15)
        #expect(third.apply(to: &state, market: market, system: system) == .rejected(.notEnoughHoldSpace))
        #expect(state.credits == 800)
        #expect(state.tradeReceipt.seq == 3)
    }

    // MARK: - C14: the sell's pure mapping

    @Test(
        "apply sell headlessly is the logic transition: the same outcome and the same state for the same inputs (C14)",
        arguments: [
            (0, 2),   // the nominal sell: accepted, credits +10, water down to 3 items
            (0, 5),   // exactly the water held: accepted, water at 0 (C9)
            (1, 3),   // exactly the ore held: accepted, ore at 0
            (0, 6),   // one item more than held: notEnoughCargoHeld (C8)
            (0, 0),   // the zero-amount no-op: accepted, only the receipt (C6)
            (0, -1),  // a negative amount: negativeAmount (C8)
            (2, 1),   // an unknown commodity index: unknownCommodity, never a crash (C15)
        ]
    )
    func applySellIsTheLogicTransition(commodity: Int, amount: Int) throws {
        let market = try market()
        let system = try launchSystem()
        let request = TradeRequest(direction: .sell, commodityIndex: commodity, amount: amount)

        // The request's path against a hold stocked with 5 items of water and 3 items of ore.
        var throughRequest = dockedState(hold: loadedHold([5, 3]))
        let requestOutcome = request.apply(to: &throughRequest, market: market, system: system)

        // The logic transition's path, on a second copy of the same crafted state.
        var throughTransition = dockedState(hold: loadedHold([5, 3]))
        let transitionOutcome = throughTransition.trade(
            .sell, commodity: commodity, amount: amount, market: market, system: system
        )

        // C14: the same outcome and the same state — the request owns no sell rule of its own.
        #expect(requestOutcome == transitionOutcome)
        #expect(throughRequest == throughTransition)
    }

    // MARK: - C13's pure form: the stale-screen double-tap, money side and stock side

    @Test("Two identical buys against a wallet that fits only one: the second is notEnoughCredits (C13)")
    func staleScreenDoubleTapCannotOverdraw() throws {
        let market = try market()
        let system = try launchSystem()
        var state = dockedState()

        // 5 items of ore at 200 cr is exactly the 1,000-credit launch wallet: the first tap
        // applies — credits 0, the hold at 5 of 20 — and the identical second tap, the screen's
        // stale snapshot still showing the launch wallet, finds 15 free cargo units but 0 credits.
        let tap = TradeRequest(direction: .buy, commodityIndex: 1, amount: 5)
        #expect(tap.apply(to: &state, market: market, system: system) == .accepted)
        #expect(state.credits == 0)
        #expect(state.playerShip.hold.used == 5)
        #expect(state.tradeReceipt.seq == 1)

        let staleTap = TradeRequest(direction: .buy, commodityIndex: 1, amount: 5)
        #expect(staleTap.apply(to: &state, market: market, system: system) == .rejected(.notEnoughCredits))
        // The wallet and hold are exactly what the first tap left; the receipt is the one
        // change, and it still publishes (seq 2, R6).
        #expect(state.credits == 0)
        #expect(state.playerShip.hold.used == 5)
        #expect(state.tradeReceipt.seq == 2)
        #expect(state.tradeReceipt.accepted == false)
        #expect(state.tradeReceipt.rejection == .notEnoughCredits)
    }

    @Test("Two identical sells against a hold that fits only one: the second is notEnoughCargoHeld (C13)")
    func staleScreenDoubleTapCannotOversell() throws {
        let market = try market()
        let system = try launchSystem()
        var state = dockedState(hold: loadedHold([0, 3]))

        // All 3 items of ore, twice: the first empties the row (+360 credits), the identical
        // second finds nothing left to sell.
        let tap = TradeRequest(direction: .sell, commodityIndex: 1, amount: 3)
        #expect(tap.apply(to: &state, market: market, system: system) == .accepted)
        #expect(state.credits == 1_360)
        #expect(state.playerShip.hold.amount(of: 1) == 0)
        #expect(state.tradeReceipt.seq == 1)

        let staleTap = TradeRequest(direction: .sell, commodityIndex: 1, amount: 3)
        #expect(staleTap.apply(to: &state, market: market, system: system) == .rejected(.notEnoughCargoHeld))
        #expect(state.credits == 1_360)
        #expect(state.playerShip.hold.amount(of: 1) == 0)
        #expect(state.tradeReceipt.seq == 2)
        #expect(state.tradeReceipt.rejection == .notEnoughCargoHeld)
    }
}
