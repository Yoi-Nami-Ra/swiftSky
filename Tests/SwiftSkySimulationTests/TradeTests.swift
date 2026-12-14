import Foundation
import Testing

@testable import SwiftSkySimulation

/// The buy rule pinned exactly (028 US1, spec FR-006, FR-008, FR-009, FR-011, contracts/trade.md
/// C3–C6 and C10, research R4, R6, R14, quickstart checks 4–7): the wallet and hold deltas, the
/// exact boundaries (a buy costing exactly the wallet, a buy of exactly the free tons), every
/// rejection reason with the wallet and hold bit-for-bit unchanged, the deterministic check
/// order, and the receipt — `seq + 1` on **every** applied trade, accepted or rejected (R6).
///
/// The sell half (C7–C9) is this suite's companion task; the generated-sequence invariants and
/// the price semantics (checks 8–9) land with their own tasks. Every whole-state comparison is
/// bit-for-bit through `StateBits`, the receipt's bits included — and for the atomicity pins the
/// receipt's own block is the one slot allowed to differ.
///
/// The fixtures are crafted against the landed siblings' shapes (T002): the shipped launch
/// system (`StarSystemList.load()`, the `MoveOrderRequestTests` precedent — the station Cradle,
/// body index 3, id `"station"`, fixed at (400, 0); the planet Thistle at index 1; the second
/// station Forge at index 4) and a crafted market whose table prices exactly what the task's
/// maths needs — water at 10 cr/t for the nominal 5 t, ore at 200 for the exact-wallet boundary,
/// gold at 1001 for the one-credit-short rejection, and a crafted price at `Int.max` for the
/// overflow case (R14's own edge: the product is rejected, never wrapped). A missing or bad
/// bundled system file fails the tests here rather than passing them vacuously.
@Suite("Trades")
struct TradeTests {
    // MARK: - Fixtures (the landed siblings' shapes, T002)

    /// The shipped launch system (024 FR-008), loaded the way the frame loop loads it: the
    /// station Cradle at body index 3 (fixed (400, 0), docking radius 100), the planet Thistle
    /// at index 1, the second station Forge at index 4 (fixed (2200, 0)).
    private func launchSystem() throws -> StarSystem {
        try StarSystemList.load().systems[0]
    }

    /// The crafted commodity list the crafted market validates against: four commodities, so
    /// the priced count is 4 and index 4 is the unknown one. Only the ids matter to the rule.
    private static let listJSON = """
    { "commodities": [
        { "id": "water", "name": "Water", "basePrice": 10 },
        { "id": "ore", "name": "Ore", "basePrice": 40 },
        { "id": "gold", "name": "Gold", "basePrice": 500 },
        { "id": "antique", "name": "Antique", "basePrice": 1000 }
    ] }
    """

    /// The crafted market, one table for the shipped station `"station"`: water buy 10 (the
    /// nominal 5 t = 50 cr), ore buy 200 (5 t = the whole 1,000-credit launch wallet), gold buy
    /// 1001 (1 t = one credit short of it), and the crafted `Int.max` price the overflow case
    /// multiplies (R14). Every price passes the loader's own validation (`buy > sell > 0`).
    private static let marketJSON = """
    { "stations": [
        { "id": "station", "prices": [
            { "commodity": "water", "buy": 10, "sell": 5 },
            { "commodity": "ore", "buy": 200, "sell": 120 },
            { "commodity": "gold", "buy": 1001, "sell": 500 },
            { "commodity": "antique", "buy": 9223372036854775807, "sell": 1000 }
        ] }
    ] }
    """

    /// The crafted market, built through the loader itself so the fixture is a value the launch
    /// path could really have loaded (validated whole, C2 of market-data.md).
    private func market() throws -> StationMarketData {
        let list = try CommodityList(decoding: Data(Self.listJSON.utf8))
        return try StationMarketData(decoding: Data(Self.marketJSON.utf8), stationIDs: ["station"], list: list)
    }

    /// Cradle's dock target in the shipped system: body index 3, fixed at (400, 0), radius 100.
    private let station = DockTarget(bodyIndex: 3, centre: Vector2(x: 400, y: 0), dockingRadius: 100)

    /// A state docked at the crafted market's station with the launch wallet (1,000 credits)
    /// and the launch hold (20 t free). The logic layer's docked fact recorded directly, the
    /// placement rules being the state's whatever got it there (026's own suite's precedent).
    /// `tickCount` 7 pins that the transition moves nothing but the wallet, the hold and the
    /// receipt.
    private func dockedState(_ ship: Ship = Ship()) -> SimulationState {
        var state = SimulationState(tickCount: 7, ship: ship)
        state.docked = station
        return state
    }

    /// The state's exact bits with the receipt's block masked out (StateBits's receipt block is
    /// 6 slots, `screenOpen` the last one) — the comparison a rejection's atomicity pin and a
    /// zero-ton trade's only-the-receipt pin both need: everything but the receipt bit-equal.
    private func bitsExcludingReceipt(_ state: SimulationState) -> [UInt64] {
        var all = bits(state)
        let screenOpen = all.removeLast()
        all.removeLast(6)
        all.append(screenOpen)
        return all
    }

    /// The rejection pin every C5 case shares (FR-011, SC-002's exact scope): the named reason,
    /// the wallet and hold bit-for-bit unchanged — the whole state unchanged but the receipt —
    /// and the receipt recording the rejection with `seq + 1` (R6).
    private func expectRejection(
        _ outcome: TradeOutcome,
        _ reason: TradeRejection,
        applied: SimulationState,
        before: SimulationState
    ) {
        #expect(outcome == .rejected(reason))
        #expect(applied.credits == before.credits)
        #expect(applied.ship == before.ship)
        #expect(bitsExcludingReceipt(applied) == bitsExcludingReceipt(before))
        #expect(applied.tradeReceipt.seq == before.tradeReceipt.seq + 1)
        #expect(applied.tradeReceipt.accepted == false)
        #expect(applied.tradeReceipt.rejection == reason)
    }

    // MARK: - C3: the buy maths (quickstart check 4)

    @Test("5 t at 10 cr/t from a 1,000-credit docked wallet: credits 950, hold 5 t, seq advances (C3)")
    func buyMovesWalletAndHoldExactly() throws {
        let market = try market()
        let system = try launchSystem()
        var state = dockedState()
        let before = state

        let outcome = state.trade(.buy, commodity: 0, tons: 5, market: market, system: system)

        #expect(outcome == .accepted)
        // Exactly 5 × 10 out of the wallet, exactly 5 t into the hold — whole-credit integer
        // arithmetic, exact by construction (FR-006).
        #expect(state.credits == 950)
        #expect(state.ship.hold.tons(of: 0) == 5)
        #expect(state.ship.hold.used == 5)
        #expect(state.ship.hold.free == 15)
        // The receipt records the acceptance with seq + 1 (C3, R6) and everything else is
        // untouched: the docked fact, the tick, the market-open flag, the ship's flight state.
        #expect(state.tradeReceipt.seq == before.tradeReceipt.seq + 1)
        #expect(state.tradeReceipt.direction == .buy)
        #expect(state.tradeReceipt.commodityIndex == 0)
        #expect(state.tradeReceipt.tons == 5)
        #expect(state.tradeReceipt.accepted == true)
        #expect(state.tradeReceipt.rejection == nil)
    }

    @Test("A buy costing exactly the wallet is accepted and leaves credits 0 — a zero wallet is valid (C4)")
    func buyCostingExactlyTheWallet() throws {
        let market = try market()
        let system = try launchSystem()
        var state = dockedState()

        // Ore at 200 cr/t: 5 t is exactly the 1,000-credit launch wallet.
        let outcome = state.trade(.buy, commodity: 1, tons: 5, market: market, system: system)

        #expect(outcome == .accepted)
        #expect(state.credits == 0)
        #expect(state.ship.hold.tons(of: 1) == 5)
        #expect(state.tradeReceipt.seq == 1)
        #expect(state.tradeReceipt.accepted == true)
    }

    @Test("A buy of exactly the free tons fills the hold — the hold boundary is inclusive (check 5)")
    func buyOfExactlyTheFreeTons() throws {
        let market = try market()
        let system = try launchSystem()
        var state = dockedState()

        // The launch hold's 20 free tons, exactly: accepted, the hold full, nothing rejected.
        let outcome = state.trade(.buy, commodity: 0, tons: 20, market: market, system: system)

        #expect(outcome == .accepted)
        #expect(state.credits == 800)
        #expect(state.ship.hold.used == 20)
        #expect(state.ship.hold.free == 0)
        #expect(state.tradeReceipt.accepted == true)
    }

    // MARK: - C6: the zero-ton trade (quickstart check 7)

    @Test("A buy of 0 t is accepted and nothing changes but the receipt (C6, FR-008)")
    func zeroTonBuy() throws {
        let market = try market()
        let system = try launchSystem()
        var state = dockedState()
        let before = state

        let outcome = state.trade(.buy, commodity: 0, tons: 0, market: market, system: system)

        #expect(outcome == .accepted)
        // Nothing but the receipt: the wallet, the hold, the docked fact, the tick — all
        // bit-for-bit the launch values (022 FR-006's precedent).
        #expect(state.credits == before.credits)
        #expect(state.ship == before.ship)
        #expect(bitsExcludingReceipt(state) == bitsExcludingReceipt(before))
        // The receipt is the one change: seq + 1, an accepted trade of 0 t.
        #expect(state.tradeReceipt.seq == 1)
        #expect(state.tradeReceipt.tons == 0)
        #expect(state.tradeReceipt.accepted == true)
        #expect(state.tradeReceipt.rejection == nil)
    }

    // MARK: - C5: every rejection, each leaving wallet and hold bit-for-bit unchanged (check 6)

    @Test("One credit short is notEnoughCredits, wallet and hold bit-for-bit unchanged (C5)")
    func oneCreditShort() throws {
        let market = try market()
        let system = try launchSystem()
        var state = dockedState()
        let before = state

        // Gold at 1001 cr/t against the 1,000-credit wallet: exactly one credit short, with
        // tons of hold space to spare — the money rule is the one violated.
        let outcome = state.trade(.buy, commodity: 2, tons: 1, market: market, system: system)
        expectRejection(outcome, .notEnoughCredits, applied: state, before: before)
    }

    @Test("One ton more than the hold's free space is notEnoughHoldSpace, unchanged (C5)")
    func oneTonShort() throws {
        let market = try market()
        let system = try launchSystem()
        var state = dockedState()
        let before = state

        // 21 t against the launch hold's 20 free tons, affordable at 210 cr — the hold rule is
        // the one violated.
        let outcome = state.trade(.buy, commodity: 0, tons: 21, market: market, system: system)
        expectRejection(outcome, .notEnoughHoldSpace, applied: state, before: before)
    }

    @Test("A negative amount is negativeAmount, unchanged (C5)")
    func negativeAmount() throws {
        let market = try market()
        let system = try launchSystem()
        var state = dockedState()
        let before = state

        let outcome = state.trade(.buy, commodity: 0, tons: -1, market: market, system: system)
        expectRejection(outcome, .negativeAmount, applied: state, before: before)
    }

    @Test("An unpriced commodity index is unknownCommodity, never a crash (C5, check 6)")
    func unknownCommodity() throws {
        let market = try market()
        let system = try launchSystem()

        // The crafted table prices 4 commodities (indices 0..<4): every index outside is
        // unknown, negative included — the hold's index-API trust boundary, no trap.
        for index in [4, 99, -1] {
            var state = dockedState()
            let before = state
            let outcome = state.trade(.buy, commodity: index, tons: 1, market: market, system: system)
            expectRejection(outcome, .unknownCommodity, applied: state, before: before)
            #expect(state.tradeReceipt.commodityIndex == index)
        }
    }

    @Test("A docked planet, a station without a table, a stale body index and an undocked ship are all notDockedAtStation (C5)")
    func notDockedAtStation() throws {
        let market = try market()
        let system = try launchSystem()

        // A docked planet — Thistle, body index 1: docked, but not at a station.
        var planetDocked = dockedState()
        planetDocked.docked = DockTarget(
            bodyIndex: 1,
            centre: system.bodies[1].position(atTick: 0),
            dockingRadius: 200
        )
        var before = planetDocked
        var outcome = planetDocked.trade(.buy, commodity: 0, tons: 1, market: market, system: system)
        expectRejection(outcome, .notDockedAtStation, applied: planetDocked, before: before)

        // The second station, Forge (index 4): a station the crafted market has no table for —
        // docked at a station, but one that prices nothing here.
        var tablelessStation = dockedState()
        tablelessStation.docked = DockTarget(
            bodyIndex: 4,
            centre: Vector2(x: 2200, y: 0),
            dockingRadius: 100
        )
        before = tablelessStation
        outcome = tablelessStation.trade(.buy, commodity: 0, tons: 1, market: market, system: system)
        expectRejection(outcome, .notDockedAtStation, applied: tablelessStation, before: before)

        // A stale body index no system could resolve (the docked fact built against another
        // system): nil-safe resolution, no crash.
        var stale = dockedState()
        stale.docked = DockTarget(bodyIndex: 99, centre: .zero, dockingRadius: 100)
        before = stale
        outcome = stale.trade(.buy, commodity: 0, tons: 1, market: market, system: system)
        expectRejection(outcome, .notDockedAtStation, applied: stale, before: before)

        // An undocked ship: no docked fact at all.
        var flying = SimulationState(tickCount: 7)
        before = flying
        outcome = flying.trade(.buy, commodity: 0, tons: 1, market: market, system: system)
        expectRejection(outcome, .notDockedAtStation, applied: flying, before: before)

        // No system at all — the load-failed safe degradation: nothing is a station with a
        // table, however docked the state claims to be.
        var noSystem = dockedState()
        before = noSystem
        outcome = noSystem.trade(.buy, commodity: 0, tons: 1, market: market, system: nil)
        expectRejection(outcome, .notDockedAtStation, applied: noSystem, before: before)
    }

    @Test("A crafted price whose tons × price overflows is amountOverflow, never wrapped (C5, FR-009, R14)")
    func amountOverflow() throws {
        let market = try market()
        let system = try launchSystem()
        var state = dockedState()
        let before = state

        // The documented limit (R14): a price at Int.max that 2 tons multiply past the whole-
        // credit range. The product is rejected before any wallet or hold arithmetic happens.
        let outcome = state.trade(.buy, commodity: 3, tons: 2, market: market, system: system)
        expectRejection(outcome, .amountOverflow, applied: state, before: before)

        // The same price at 1 t does not overflow the product (Int.max itself), so the ordinary
        // rules answer instead: unaffordable against the 1,000-credit wallet.
        var single = dockedState()
        let singleBefore = single
        let singleOutcome = single.trade(.buy, commodity: 3, tons: 1, market: market, system: system)
        expectRejection(singleOutcome, .notEnoughCredits, applied: single, before: singleBefore)
    }

    // MARK: - C10: the check order, pinned by two-rule violations (R4)

    @Test("A trade violating more than one rule reports the first in the fixed order (C10)")
    func checkOrder() throws {
        let market = try market()
        let system = try launchSystem()

        // Undocked and negative and unknown: docked-at-station answers first (step 1).
        var flying = SimulationState(tickCount: 7)
        var before = flying
        var outcome = flying.trade(.buy, commodity: 99, tons: -1, market: market, system: system)
        expectRejection(outcome, .notDockedAtStation, applied: flying, before: before)

        // Docked, negative and unknown: negativeAmount answers before unknownCommodity (2 < 3).
        var negative = dockedState()
        before = negative
        outcome = negative.trade(.buy, commodity: 99, tons: -1, market: market, system: system)
        expectRejection(outcome, .negativeAmount, applied: negative, before: before)

        // Overflow against a hold with one free ton: the crafted price's product overflows and
        // 2 t does not fit either — overflow answers before hold space (4 < 5), and before the
        // credits the 1,000-credit wallet would also fail (4 < 6). A hold of capacity 1 is the
        // smallest state that violates both at once.
        let tightShip = Ship(
            position: .zero,
            velocity: .zero,
            heading: 0,
            angularVelocity: 0,
            hold: CargoHold(capacity: 1)
        )
        var overflowFirst = dockedState(tightShip)
        before = overflowFirst
        outcome = overflowFirst.trade(.buy, commodity: 3, tons: 2, market: market, system: system)
        expectRejection(outcome, .amountOverflow, applied: overflowFirst, before: before)

        // Hold space against credits: an empty wallet that also has no room for the tons —
        // notEnoughHoldSpace answers before notEnoughCredits (5 < 6). The empty wallet is
        // reached through the transition itself (C4's zero wallet): 5 t of ore at 200 spends
        // exactly the launch wallet, leaving 15 free tons, and 21 t of water then violates
        // both rules at once.
        var spent = dockedState()
        #expect(spent.trade(.buy, commodity: 1, tons: 5, market: market, system: system) == .accepted)
        #expect(spent.credits == 0)
        #expect(spent.ship.hold.free == 15)
        before = spent
        outcome = spent.trade(.buy, commodity: 0, tons: 21, market: market, system: system)
        expectRejection(outcome, .notEnoughHoldSpace, applied: spent, before: before)
    }

    // MARK: - R6: the sequence advances on every applied trade, accepted or rejected

    @Test("Every applied trade advances the receipt's seq — a rejection after an acceptance is seq 2 (C3, R6)")
    func sequenceAdvancesOnRejectionsToo() throws {
        let market = try market()
        let system = try launchSystem()
        var state = dockedState()
        #expect(state.tradeReceipt.seq == 0)

        // An accepted trade, then a rejected one: the seq is the count of trades applied, not
        // of successes (R6) — what makes a repeated identical rejection a publishable change.
        #expect(state.trade(.buy, commodity: 0, tons: 1, market: market, system: system) == .accepted)
        #expect(state.tradeReceipt.seq == 1)
        #expect(state.trade(.buy, commodity: 2, tons: 1, market: market, system: system) == .rejected(.notEnoughCredits))
        #expect(state.tradeReceipt.seq == 2)
        #expect(state.tradeReceipt.accepted == false)
        #expect(state.tradeReceipt.rejection == .notEnoughCredits)
    }
}
