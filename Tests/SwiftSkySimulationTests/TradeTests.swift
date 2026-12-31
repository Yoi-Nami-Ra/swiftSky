import Foundation
import Testing

@testable import SwiftSkySimulation

/// The buy rule pinned exactly (028 US1, spec FR-006, FR-008, FR-009, FR-011, contracts/trade.md
/// C3–C6 and C10, research R4, R6, R14, quickstart checks 4–7): the wallet and hold deltas, the
/// exact boundaries (a buy costing exactly the wallet, a buy of exactly the free cargo units), every
/// rejection reason with the wallet and hold bit-for-bit unchanged, the deterministic check
/// order, and the receipt — `seq + 1` on **every** applied trade, accepted or rejected (R6).
///
/// The sell half (C7–C9, quickstart check 5's sell side) and the generated-sequence invariants
/// (SC-002, check 8) are pinned here too; the price semantics (check 9) land with their own
/// task. Every whole-state comparison is
/// bit-for-bit through `StateBits`, the receipt's bits included — and for the atomicity pins the
/// receipt's own block is the one slot allowed to differ.
///
/// The fixtures are crafted against the landed siblings' shapes (T002): the shipped launch
/// system (`StarSystemList.load()`, the `MoveOrderRequestTests` precedent — the station Cradle,
/// body index 3, id `"station"`, fixed at (400, 0); the planet Thistle at index 1; the second
/// station Forge at index 4) and a crafted market whose table prices exactly what the task's
/// maths needs — water at 10 cr each for the nominal 5 items, ore at 200 for the exact-wallet boundary,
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
    /// nominal 5 items = 50 cr) and sell 8 (the nominal 2-item sell = +16 cr, C7), ore buy 200 (5 items =
    /// the whole 1,000-credit launch wallet) and sell 120, gold buy 1001 (1 item = one credit
    /// short of it) and sell 500, and the crafted `Int.max` buy price the overflow case
    /// multiplies (R14). Every price passes the loader's own validation (`buy > sell > 0`).
    private static let marketJSON = """
    { "stations": [
        { "id": "station", "prices": [
            { "commodity": "water", "buy": 10, "sell": 8 },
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

    /// The crafted boundary market — the sell side's own numeric edge (R14): antique's sell
    /// price is `Int.max − 1_000`, so a 1-item sell from the 1,000-credit launch wallet lands
    /// the wallet at exactly `Int.max` — the credits range's documented ceiling, reached
    /// through the transition alone — and any further sell overflows the wallet's sum, the
    /// sell-proceeds branch of `amountOverflow` (FR-009's second half). The same price's
    /// 2-item product overflows first: the product branch the buy half already pins, on the
    /// sell side. Every price passes the loader's own validation (`buy > sell > 0`).
    private static let boundaryMarketJSON = """
    { "stations": [
        { "id": "station", "prices": [
            { "commodity": "water", "buy": 10, "sell": 8 },
            { "commodity": "ore", "buy": 200, "sell": 120 },
            { "commodity": "gold", "buy": 1001, "sell": 500 },
            { "commodity": "antique", "buy": 9223372036854775807, "sell": 9223372036854774807 }
        ] }
    ] }
    """

    /// The boundary market, built through the loader like the primary one.
    private func boundaryMarket() throws -> StationMarketData {
        let list = try CommodityList(decoding: Data(Self.listJSON.utf8))
        return try StationMarketData(
            decoding: Data(Self.boundaryMarketJSON.utf8), stationIDs: ["station"], list: list
        )
    }

    /// Cradle's dock target in the shipped system: body index 3, fixed at (400, 0), radius 100.
    private let station = DockTarget(bodyIndex: 3, centre: Vector2(x: 400, y: 0), dockingRadius: 100)

    /// A state docked at the crafted market's station with the launch wallet (1,000 credits)
    /// and a 20-unit hold. The logic layer's docked fact recorded directly, the
    /// placement rules being the state's whatever got it there (026's own suite's precedent).
    /// `tickCount` 7 pins that the transition moves nothing but the wallet, the hold and the
    /// receipt.
    private func dockedState(_ ship: Ship = Ship(hold: CargoHold(capacity: 20))) -> SimulationState {
        var state = SimulationState(tickCount: 7, ship: ship)
        state.docked = station
        return state
    }

    /// The state's exact bits with the receipt's block masked out (StateBits's receipt block is
    /// 6 slots, `screenOpen` the last one) — the comparison a rejection's atomicity pin and a
    /// zero-amount trade's only-the-receipt pin both need: everything but the receipt bit-equal.
    private func bitsExcludingReceipt(_ state: SimulationState) -> [UInt64] {
        var all = bits(state)
        let screenOpen = all.removeLast()
        all.removeLast(6)
        all.append(screenOpen)
        return all
    }

    /// A crafted loaded hold — `amountPerCommodity[i]` items of commodity `i` in a 20-unit hold: the
    /// sell cases' stock, a crafted initial condition exactly like the docked fact itself (the
    /// placement rules got the state docked; here the hold's contents are simply given).
    private func loadedHold(_ amountPerCommodity: [Int]) -> CargoHold {
        var hold = CargoHold(capacity: 20)
        var index = 0
        while index < amountPerCommodity.count {
            _ = hold.add(amountPerCommodity[index], of: index, size: 1)
            index += 1
        }
        return hold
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
        #expect(applied.playerShip == before.playerShip)
        #expect(bitsExcludingReceipt(applied) == bitsExcludingReceipt(before))
        #expect(applied.tradeReceipt.seq == before.tradeReceipt.seq + 1)
        #expect(applied.tradeReceipt.accepted == false)
        #expect(applied.tradeReceipt.rejection == reason)
    }

    // MARK: - C3: the buy maths (quickstart check 4)

    @Test("5 items at 10 cr each from a 1,000-credit docked wallet: credits 950, hold 5 items, seq advances (C3)")
    func buyMovesWalletAndHoldExactly() throws {
        let market = try market()
        let system = try launchSystem()
        var state = dockedState()
        let before = state

        let outcome = state.trade(.buy, commodity: 0, amount: 5, market: market, system: system)

        #expect(outcome == .accepted)
        // Exactly 5 × 10 out of the wallet, exactly 5 items into the hold — whole-credit integer
        // arithmetic, exact by construction (FR-006).
        #expect(state.credits == 950)
        #expect(state.playerShip.hold.amount(of: 0) == 5)
        #expect(state.playerShip.hold.used == 5)
        #expect(state.playerShip.hold.free == 15)
        // The receipt records the acceptance with seq + 1 (C3, R6) and everything else is
        // untouched: the docked fact, the tick, the market-open flag, the ship's flight state.
        #expect(state.tradeReceipt.seq == before.tradeReceipt.seq + 1)
        #expect(state.tradeReceipt.direction == .buy)
        #expect(state.tradeReceipt.commodityIndex == 0)
        #expect(state.tradeReceipt.amount == 5)
        #expect(state.tradeReceipt.accepted == true)
        #expect(state.tradeReceipt.rejection == nil)
    }

    @Test("A buy costing exactly the wallet is accepted and leaves credits 0 — a zero wallet is valid (C4)")
    func buyCostingExactlyTheWallet() throws {
        let market = try market()
        let system = try launchSystem()
        var state = dockedState()

        // Ore at 200 cr each: 5 items is exactly the 1,000-credit launch wallet.
        let outcome = state.trade(.buy, commodity: 1, amount: 5, market: market, system: system)

        #expect(outcome == .accepted)
        #expect(state.credits == 0)
        #expect(state.playerShip.hold.amount(of: 1) == 5)
        #expect(state.tradeReceipt.seq == 1)
        #expect(state.tradeReceipt.accepted == true)
    }

    @Test("A buy of exactly the free cargo units fills the hold — the hold boundary is inclusive (check 5)")
    func buyOfExactlyTheFreeSpace() throws {
        let market = try market()
        let system = try launchSystem()
        var state = dockedState()

        // The launch hold's 20 free cargo units, exactly: accepted, the hold full, nothing rejected.
        let outcome = state.trade(.buy, commodity: 0, amount: 20, market: market, system: system)

        #expect(outcome == .accepted)
        #expect(state.credits == 800)
        #expect(state.playerShip.hold.used == 20)
        #expect(state.playerShip.hold.free == 0)
        #expect(state.tradeReceipt.accepted == true)
    }

    // MARK: - C6: the zero-amount trade (quickstart check 7)

    @Test("A buy of 0 items is accepted and nothing changes but the receipt (C6, FR-008)")
    func zeroAmountBuy() throws {
        let market = try market()
        let system = try launchSystem()
        var state = dockedState()
        let before = state

        let outcome = state.trade(.buy, commodity: 0, amount: 0, market: market, system: system)

        #expect(outcome == .accepted)
        // Nothing but the receipt: the wallet, the hold, the docked fact, the tick — all
        // bit-for-bit the launch values (022 FR-006's precedent).
        #expect(state.credits == before.credits)
        #expect(state.playerShip == before.playerShip)
        #expect(bitsExcludingReceipt(state) == bitsExcludingReceipt(before))
        // The receipt is the one change: seq + 1, an accepted trade of 0 items.
        #expect(state.tradeReceipt.seq == 1)
        #expect(state.tradeReceipt.amount == 0)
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

        // Gold at 1001 cr each against the 1,000-credit wallet: exactly one credit short, with
        // hold space to spare — the money rule is the one violated.
        let outcome = state.trade(.buy, commodity: 2, amount: 1, market: market, system: system)
        expectRejection(outcome, .notEnoughCredits, applied: state, before: before)
    }

    @Test("One item more than the hold's free space is notEnoughHoldSpace, unchanged (C5)")
    func oneItemTooMany() throws {
        let market = try market()
        let system = try launchSystem()
        var state = dockedState()
        let before = state

        // 21 items against the launch hold's 20 free cargo units, affordable at 210 cr — the hold rule is
        // the one violated.
        let outcome = state.trade(.buy, commodity: 0, amount: 21, market: market, system: system)
        expectRejection(outcome, .notEnoughHoldSpace, applied: state, before: before)
    }

    @Test("A negative amount is negativeAmount, unchanged (C5)")
    func negativeAmount() throws {
        let market = try market()
        let system = try launchSystem()
        var state = dockedState()
        let before = state

        let outcome = state.trade(.buy, commodity: 0, amount: -1, market: market, system: system)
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
            let outcome = state.trade(.buy, commodity: index, amount: 1, market: market, system: system)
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
        var outcome = planetDocked.trade(.buy, commodity: 0, amount: 1, market: market, system: system)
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
        outcome = tablelessStation.trade(.buy, commodity: 0, amount: 1, market: market, system: system)
        expectRejection(outcome, .notDockedAtStation, applied: tablelessStation, before: before)

        // A stale body index no system could resolve (the docked fact built against another
        // system): nil-safe resolution, no crash.
        var stale = dockedState()
        stale.docked = DockTarget(bodyIndex: 99, centre: .zero, dockingRadius: 100)
        before = stale
        outcome = stale.trade(.buy, commodity: 0, amount: 1, market: market, system: system)
        expectRejection(outcome, .notDockedAtStation, applied: stale, before: before)

        // An undocked ship: no docked fact at all.
        var flying = SimulationState(tickCount: 7)
        before = flying
        outcome = flying.trade(.buy, commodity: 0, amount: 1, market: market, system: system)
        expectRejection(outcome, .notDockedAtStation, applied: flying, before: before)

        // No system at all — the load-failed safe degradation: nothing is a station with a
        // table, however docked the state claims to be.
        var noSystem = dockedState()
        before = noSystem
        outcome = noSystem.trade(.buy, commodity: 0, amount: 1, market: market, system: nil)
        expectRejection(outcome, .notDockedAtStation, applied: noSystem, before: before)
    }

    @Test("A crafted price whose amount × price overflows is amountOverflow, never wrapped (C5, FR-009, R14)")
    func amountOverflow() throws {
        let market = try market()
        let system = try launchSystem()
        var state = dockedState()
        let before = state

        // The documented limit (R14): a price at Int.max that 2 items multiply past the whole-
        // credit range. The product is rejected before any wallet or hold arithmetic happens.
        let outcome = state.trade(.buy, commodity: 3, amount: 2, market: market, system: system)
        expectRejection(outcome, .amountOverflow, applied: state, before: before)

        // The same price for 1 item does not overflow the product (Int.max itself), so the ordinary
        // rules answer instead: unaffordable against the 1,000-credit wallet.
        var single = dockedState()
        let singleBefore = single
        let singleOutcome = single.trade(.buy, commodity: 3, amount: 1, market: market, system: system)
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
        var outcome = flying.trade(.buy, commodity: 99, amount: -1, market: market, system: system)
        expectRejection(outcome, .notDockedAtStation, applied: flying, before: before)

        // Docked, negative and unknown: negativeAmount answers before unknownCommodity (2 < 3).
        var negative = dockedState()
        before = negative
        outcome = negative.trade(.buy, commodity: 99, amount: -1, market: market, system: system)
        expectRejection(outcome, .negativeAmount, applied: negative, before: before)

        // Overflow against a hold with one free cargo unit: the crafted price's product overflows and
        // 2 items do not fit either — overflow answers before hold space (4 < 5), and before the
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
        outcome = overflowFirst.trade(.buy, commodity: 3, amount: 2, market: market, system: system)
        expectRejection(outcome, .amountOverflow, applied: overflowFirst, before: before)

        // Hold space against credits: an empty wallet that also has no room for the items —
        // notEnoughHoldSpace answers before notEnoughCredits (5 < 6). The empty wallet is
        // reached through the transition itself (C4's zero wallet): 5 items of ore at 200 spends
        // exactly the launch wallet, leaving 15 free cargo units, and 21 items of water then violates
        // both rules at once.
        var spent = dockedState()
        #expect(spent.trade(.buy, commodity: 1, amount: 5, market: market, system: system) == .accepted)
        #expect(spent.credits == 0)
        #expect(spent.playerShip.hold.free == 15)
        before = spent
        outcome = spent.trade(.buy, commodity: 0, amount: 21, market: market, system: system)
        expectRejection(outcome, .notEnoughHoldSpace, applied: spent, before: before)
    }

    // MARK: - SKY-130: item sizes

    /// The crafted market over a list whose ore takes 3 cargo units; everything else stays at 1.
    private func bulkyOreMarket() throws -> StationMarketData {
        let json = Self.listJSON.replacingOccurrences(of: #""basePrice": 40 "#, with: #""basePrice": 40, "size": 3 "#)
        let list = try CommodityList(decoding: Data(json.utf8))
        try #require(list[1].size == 3)
        return try StationMarketData(decoding: Data(Self.marketJSON.utf8), stationIDs: ["station"], list: list)
    }

    @Test("A buy takes amount × size cargo units and pays per item; a sell gives them back")
    func tradesCountTheItemSize() throws {
        let market = try bulkyOreMarket()
        let system = try launchSystem()
        var state = dockedState()

        #expect(state.trade(.buy, commodity: 1, amount: 4, market: market, system: system) == .accepted)
        #expect(state.credits == 200)
        #expect(state.playerShip.hold.used == 12)
        // 8 cargo units free: 3 more ore need 9. Space answers before the credits they also lack.
        let before = state
        let outcome = state.trade(.buy, commodity: 1, amount: 3, market: market, system: system)
        expectRejection(outcome, .notEnoughHoldSpace, applied: state, before: before)
        // Water fills the rest exactly.
        #expect(state.trade(.buy, commodity: 0, amount: 8, market: market, system: system) == .accepted)
        #expect(state.playerShip.hold.free == 0)

        #expect(state.trade(.sell, commodity: 1, amount: 4, market: market, system: system) == .accepted)
        #expect(state.playerShip.hold.used == 8)
    }

    @Test("An overfilled hold rejects every buy and sells normally until it fits again")
    func overfilledHoldOnlySells() throws {
        let market = try bulkyOreMarket()
        let system = try launchSystem()
        var amounts = InlineArray<16, Int>(repeating: 0)
        var sizes = InlineArray<16, Int>(repeating: 0)
        amounts[1] = 7
        sizes[1] = 3
        let hold = try #require(CargoHold(capacity: 20, restoring: amounts, sizes: sizes))
        var state = dockedState(Ship(hold: hold))
        let before = state

        // Not even 0 items, which every other hold accepts.
        for amount in [0, 1] {
            var attempt = before
            let outcome = attempt.trade(.buy, commodity: 0, amount: amount, market: market, system: system)
            expectRejection(outcome, .notEnoughHoldSpace, applied: attempt, before: before)
        }
        #expect(state.trade(.sell, commodity: 1, amount: 1, market: market, system: system) == .accepted)
        #expect(state.playerShip.hold.free == 2)
        #expect(state.trade(.buy, commodity: 0, amount: 2, market: market, system: system) == .accepted)
    }

    // MARK: - SKY-131: the buy maximum

    @Test("The buy maximum is the smaller of what fits and what the wallet pays for")
    func buyLimitValues() {
        func limit(_ credits: Int, _ price: Int, _ size: Int, _ free: Int) -> (Int, TradeRejection?) {
            let limit = BuyLimit(credits: credits, price: price, size: size, free: free)
            return (limit.maximum, limit.blocked)
        }
        #expect(limit(1_000, 10, 1, 20) == (20, nil))
        #expect(limit(1_000, 10, 3, 20) == (6, nil))
        #expect(limit(1_000, 300, 3, 20) == (3, nil))
        #expect(limit(9, 10, 1, 20) == (0, .notEnoughCredits))
        #expect(limit(1_000, 10, 3, 2) == (0, .notEnoughHoldSpace))
        #expect(limit(1_000, 10, 1, -1) == (0, .notEnoughHoldSpace))
        // Both short: space answers first, as in the trade rule.
        #expect(limit(0, 10, 1, 0) == (0, .notEnoughHoldSpace))
        // The extremes neither trap nor wrap, nor do the zeroed rows of a closed market.
        #expect(limit(Int.max, 1, 1, Int.max) == (Int.max, nil))
        #expect(limit(Int.max, Int.max, 1, Int.max) == (1, nil))
        #expect(limit(1, 1, Int.max, -Int.max) == (0, .notEnoughHoldSpace))
        #expect(limit(0, 0, 1, 0) == (0, .notEnoughHoldSpace))
        #expect(limit(1_000, 10, 0, 20) == (0, .notEnoughHoldSpace))
    }

    @Test("The trade rule accepts the buy maximum, rejects one more, and gives the reason shown when blocked")
    func buyLimitAgreesWithTheTradeRule() throws {
        let market = try bulkyOreMarket()
        let system = try launchSystem()
        let prices = try #require(market.prices(ofStation: "station"))
        // Holds from empty to over capacity: water saved at size 1, at 0...22 of 20 cargo units.
        for held in 0...22 {
            var amounts = InlineArray<16, Int>(repeating: 0)
            amounts[0] = held
            let hold = try #require(CargoHold(capacity: 20, restoring: amounts, sizes: InlineArray(repeating: 1)))
            for credits in [0, 9, 10, 199, 200, 600, 1_000, 1_001, 5_000, Int.max] {
                var state = dockedState(Ship(hold: hold))
                state.credits = credits
                for commodity in 0..<prices.count {
                    let limit = BuyLimit(
                        credits: credits, price: prices[commodity].buy,
                        size: prices.size[commodity], free: hold.free
                    )
                    func buy(_ amount: Int) -> TradeOutcome {
                        var copy = state
                        return copy.trade(.buy, commodity: commodity, amount: amount, market: market, system: system)
                    }
                    #expect((limit.maximum == 0) == (limit.blocked != nil))
                    if let blocked = limit.blocked {
                        #expect(buy(1) == .rejected(blocked))
                    } else {
                        #expect(buy(limit.maximum) == .accepted)
                        #expect(buy(limit.maximum + 1) != .accepted)
                    }
                }
            }
        }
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
        #expect(state.trade(.buy, commodity: 0, amount: 1, market: market, system: system) == .accepted)
        #expect(state.tradeReceipt.seq == 1)
        #expect(state.trade(.buy, commodity: 2, amount: 1, market: market, system: system) == .rejected(.notEnoughCredits))
        #expect(state.tradeReceipt.seq == 2)
        #expect(state.tradeReceipt.accepted == false)
        #expect(state.tradeReceipt.rejection == .notEnoughCredits)
    }

    // MARK: - C7: the sell maths (quickstart check 5, sell side)

    @Test("2 items at 8 cr each out of a loaded hold: +16 credits, −2 items, seq advances (C7)")
    func sellMovesWalletAndHoldExactly() throws {
        let market = try market()
        let system = try launchSystem()
        var state = dockedState(Ship(hold: loadedHold([5])))
        let before = state

        let outcome = state.trade(.sell, commodity: 0, amount: 2, market: market, system: system)

        #expect(outcome == .accepted)
        // Exactly 2 × 8 into the wallet, exactly 2 items out of the hold — the buy maths' mirror,
        // whole-credit integer arithmetic, exact by construction (FR-007).
        #expect(state.credits == before.credits + 16)
        #expect(state.playerShip.hold.amount(of: 0) == 3)
        #expect(state.playerShip.hold.used == 3)
        #expect(state.playerShip.hold.free == 17)
        // The receipt records the acceptance with seq + 1 (C7, R6) and everything else is
        // untouched: the docked fact, the tick, the market-open flag, the ship's flight state.
        #expect(state.tradeReceipt.seq == before.tradeReceipt.seq + 1)
        #expect(state.tradeReceipt.direction == .sell)
        #expect(state.tradeReceipt.commodityIndex == 0)
        #expect(state.tradeReceipt.amount == 2)
        #expect(state.tradeReceipt.accepted == true)
        #expect(state.tradeReceipt.rejection == nil)
    }

    @Test("Selling exactly the amount held is accepted and leaves the commodity at 0 (C9)")
    func sellOfExactlyTheHeldStock() throws {
        let market = try market()
        let system = try launchSystem()
        var state = dockedState(Ship(hold: loadedHold([5, 3, 1])))

        // All 3 items of ore at 120 cr each: accepted, the commodity at exactly 0 (US2-3), the wallet
        // up by exactly 360 and the hold down by exactly 3.
        let outcome = state.trade(.sell, commodity: 1, amount: 3, market: market, system: system)

        #expect(outcome == .accepted)
        #expect(state.credits == 1_360)
        #expect(state.playerShip.hold.amount(of: 1) == 0)
        #expect(state.playerShip.hold.used == 6)
        #expect(state.tradeReceipt.seq == 1)
        #expect(state.tradeReceipt.accepted == true)
    }

    @Test("A sell of 0 items is accepted and nothing changes but the receipt (C6)")
    func zeroAmountSell() throws {
        let market = try market()
        let system = try launchSystem()
        var state = dockedState(Ship(hold: loadedHold([5])))
        let before = state

        let outcome = state.trade(.sell, commodity: 0, amount: 0, market: market, system: system)

        #expect(outcome == .accepted)
        // Nothing but the receipt: the wallet, the hold and its stock, the docked fact, the
        // tick — all bit-for-bit the crafted values (FR-008's sell side, C6).
        #expect(state.credits == before.credits)
        #expect(state.playerShip == before.playerShip)
        #expect(bitsExcludingReceipt(state) == bitsExcludingReceipt(before))
        // The receipt is the one change: seq + 1, an accepted sell of 0 items.
        #expect(state.tradeReceipt.seq == 1)
        #expect(state.tradeReceipt.direction == .sell)
        #expect(state.tradeReceipt.amount == 0)
        #expect(state.tradeReceipt.accepted == true)
        #expect(state.tradeReceipt.rejection == nil)
    }

    // MARK: - C8: the sell's rejections, each leaving wallet and hold bit-for-bit unchanged

    @Test("One item more than held is notEnoughCargoHeld, unchanged (C8)")
    func oneItemMoreThanHeld() throws {
        let market = try market()
        let system = try launchSystem()
        var state = dockedState(Ship(hold: loadedHold([2])))
        let before = state

        // 3 items asked of a hold carrying 2: the stock rule is the one violated.
        let outcome = state.trade(.sell, commodity: 0, amount: 3, market: market, system: system)
        expectRejection(outcome, .notEnoughCargoHeld, applied: state, before: before)
    }

    @Test("The sell routes through the shared checks too: undocked, a docked planet, negative, unknown (C8)")
    func sellSharedRejections() throws {
        let market = try market()
        let system = try launchSystem()

        // An undocked ship: no docked fact at all.
        var flying = SimulationState(tickCount: 7, ship: Ship(hold: loadedHold([5])))
        var before = flying
        var outcome = flying.trade(.sell, commodity: 0, amount: 1, market: market, system: system)
        expectRejection(outcome, .notDockedAtStation, applied: flying, before: before)

        // A docked planet — Thistle, body index 1: docked, but not at a station.
        var planetDocked = dockedState(Ship(hold: loadedHold([5])))
        planetDocked.docked = DockTarget(
            bodyIndex: 1,
            centre: system.bodies[1].position(atTick: 0),
            dockingRadius: 200
        )
        before = planetDocked
        outcome = planetDocked.trade(.sell, commodity: 0, amount: 1, market: market, system: system)
        expectRejection(outcome, .notDockedAtStation, applied: planetDocked, before: before)

        // A negative amount, docked and stocked: the sell's own amount rule.
        var negative = dockedState(Ship(hold: loadedHold([5])))
        before = negative
        outcome = negative.trade(.sell, commodity: 0, amount: -1, market: market, system: system)
        expectRejection(outcome, .negativeAmount, applied: negative, before: before)

        // An unpriced commodity index: unknown, never a crash — even with stock in slot 99's
        // place being irrelevant, the priced list's bound answers first.
        var unknown = dockedState(Ship(hold: loadedHold([5])))
        before = unknown
        outcome = unknown.trade(.sell, commodity: 4, amount: 1, market: market, system: system)
        expectRejection(outcome, .unknownCommodity, applied: unknown, before: before)
    }

    @Test("A sell whose amount × sell price overflows is amountOverflow, unchanged (C8, FR-009, R14)")
    func sellProductOverflow() throws {
        let market = try boundaryMarket()
        let system = try launchSystem()
        var state = dockedState(Ship(hold: loadedHold([0, 0, 0, 2])))
        let before = state

        // 2 items of the crafted `Int.max − 1_000` sell price: the product overflows before the
        // stock or the wallet is even consulted — rejected, never wrapped (FR-009, R14).
        let outcome = state.trade(.sell, commodity: 3, amount: 2, market: market, system: system)
        expectRejection(outcome, .amountOverflow, applied: state, before: before)
    }

    @Test("A sell to exactly Int.max credits is accepted — the wallet's documented limit — and the next sell overflows the wallet's sum (C8, FR-009, R14)")
    func sellProceedsWalletOverflow() throws {
        let market = try boundaryMarket()
        let system = try launchSystem()
        var state = dockedState(Ship(hold: loadedHold([1, 0, 0, 1])))
        let before = state

        // 1 item of antique at `Int.max − 1_000` into the 1,000-credit wallet: the proceeds and
        // the wallet sum to exactly `Int.max` — no overflow, accepted. The credits range's
        // documented ceiling (R14: `0 ≤ credits ≤ Int.max`), reached through the transition
        // alone.
        let outcome = state.trade(.sell, commodity: 3, amount: 1, market: market, system: system)
        #expect(outcome == .accepted)
        #expect(state.credits == Int.max)
        #expect(state.playerShip.hold.amount(of: 3) == 0)
        #expect(state.tradeReceipt.seq == 1)
        #expect(state.tradeReceipt.accepted == true)

        // The very next sell — any positive proceeds at all — overflows the wallet's sum: the
        // sell-proceeds branch of `amountOverflow` (FR-009's second half, R14's "a sell whose
        // proceeds overflow is rejected"), wallet and hold bit-for-bit unchanged.
        let atLimit = state
        let next = state.trade(.sell, commodity: 0, amount: 1, market: market, system: system)
        expectRejection(next, .amountOverflow, applied: state, before: atLimit)
        // And the sequence advanced through both trades.
        #expect(state.tradeReceipt.seq == before.tradeReceipt.seq + 2)
    }

    @Test("A sell violating more than one rule reports the first in the sell's fixed order (C10)")
    func sellCheckOrder() throws {
        let market = try boundaryMarket()
        let system = try launchSystem()

        // Negative and unknown: negativeAmount answers before unknownCommodity (2 < 3).
        var negative = dockedState(Ship(hold: loadedHold([5])))
        var before = negative
        var outcome = negative.trade(.sell, commodity: 99, amount: -1, market: market, system: system)
        expectRejection(outcome, .negativeAmount, applied: negative, before: before)

        // Product overflow against a stock the sell also lacks: 2 items of the crafted price with
        // none held — the product overflows (step 4) before the stock is consulted (step 5).
        var productFirst = dockedState()
        before = productFirst
        outcome = productFirst.trade(.sell, commodity: 3, amount: 2, market: market, system: system)
        expectRejection(outcome, .amountOverflow, applied: productFirst, before: before)

        // Stock against the wallet: a wallet grown to `Int.max` by an accepted sell, then 2 items
        // of gold asked of 1 held — the stock is short and the wallet's sum would overflow,
        // and the stock answers first (C10's sell order: stock before the credits check).
        var rich = dockedState(Ship(hold: loadedHold([0, 0, 1, 1])))
        #expect(rich.trade(.sell, commodity: 3, amount: 1, market: market, system: system) == .accepted)
        #expect(rich.credits == Int.max)
        before = rich
        outcome = rich.trade(.sell, commodity: 2, amount: 2, market: market, system: system)
        expectRejection(outcome, .notEnoughCargoHeld, applied: rich, before: before)
    }

    // MARK: - SC-002: the generated-sequence property (quickstart check 8)

    @Test("Generated interleaved accepted and rejected trades keep every invariant (SC-002)")
    func generatedSequenceInvariants() throws {
        let market = try market()
        let system = try launchSystem()
        var state = dockedState(Ship(hold: loadedHold([5, 3, 1])))

        // A fixed-seed LCG: the sequence is deterministic and reproducible, different every
        // step — no clock, no randomness. The amounts span −2…22 (negatives, zero, the hold's
        // boundaries and past them); the commodity index spans 0–4 (the fourth is unpriced).
        var seed: UInt64 = 0x9E37_79B9_7F4A_7C15
        var acceptedBuys = 0
        var acceptedSells = 0
        var rejectedTrades = 0
        var i = 0
        while i < 1_000 {
            seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            let direction: TradeDirection = (seed >> 33) & 1 == 0 ? .buy : .sell
            let commodity = Int((seed >> 40) % 5)
            let amount = Int((seed >> 50) % 25) - 2
            let before = state
            let outcome = state.trade(direction, commodity: commodity, amount: amount, market: market, system: system)

            // SC-002: credits never negative, the whole run long.
            #expect(state.credits >= 0)
            // 022's hold invariants: every slot ≥ 0, the used total the exact sum of the
            // slots, and within the capacity.
            var slot = 0
            var sum = 0
            while slot < CargoHold.maxCommodities {
                let amountHeld = state.playerShip.hold.amount(of: slot)
                #expect(amountHeld >= 0)
                sum += amountHeld
                slot += 1
            }
            #expect(sum == state.playerShip.hold.used)
            #expect(state.playerShip.hold.used <= state.playerShip.hold.capacity)

            switch outcome {
            case .accepted:
                if direction == .buy { acceptedBuys += 1 } else { acceptedSells += 1 }
            case .rejected:
                rejectedTrades += 1
                // SC-002's exact scope: every rejection leaves wallet and hold bit-equal —
                // the whole state but the receipt.
                #expect(state.credits == before.credits)
                #expect(state.playerShip.hold == before.playerShip.hold)
                #expect(bitsExcludingReceipt(state) == bitsExcludingReceipt(before))
            }
            // R6: every applied trade, accepted or rejected, advances the sequence exactly once.
            #expect(state.tradeReceipt.seq == UInt64(i) + 1)
            i += 1
        }

        // The sequence really interleaved: both directions accepted, rejections included —
        // the property is pinned on a live mix, not a vacuous run.
        #expect(acceptedBuys > 0)
        #expect(acceptedSells > 0)
        #expect(rejectedTrades > 0)
        #expect(state.tradeReceipt.seq == 1_000)
    }

    // MARK: - The price semantics against the shipped data (quickstart check 9, US3)

    /// The shipped market (028 T021), loaded the way the launch path loads it: the shipped
    /// `market.json` against the shipped commodity list and the launch system's station ids —
    /// Cradle (`"station"`) and Forge (`"station-b"`), so these tests pin the data as shipped,
    /// not a crafted fixture (SC-003: the route guarantee is test-enforced against the file).
    private func shippedMarket() throws -> StationMarketData {
        let system = try launchSystem()
        return try StationMarketData.load(
            stationIDs: system.bodies.filter { $0.kind == .station }.map(\.id)
        )
    }

    /// Forge's dock target in the shipped system: body index 4, fixed at (2200, 0), radius 100.
    private let forge = DockTarget(bodyIndex: 4, centre: Vector2(x: 2200, y: 0), dockingRadius: 100)

    @Test("Buy 1 item and sell it back at the same station: credits strictly decrease (US3-3, FR-002)")
    func sameStationRoundTripLosesStrictly() throws {
        let market = try shippedMarket()
        let system = try launchSystem()

        // Every commodity of the shipped list, bought and sold back at Cradle: the load rule's
        // `buy > sell` means each round trip loses exactly `buy − sell` credits — pinned per
        // commodity against the shipped prices, strictly below the launch wallet every time.
        let list = try CommodityList.load()
        var index = 0
        while index < list.count {
            var state = dockedState()
            let start = state.credits
            let both = market.prices(ofStation: "station")![index]
            #expect(state.trade(.buy, commodity: index, amount: 1, market: market, system: system) == .accepted)
            #expect(state.credits == start - both.buy)
            #expect(state.trade(.sell, commodity: index, amount: 1, market: market, system: system) == .accepted)
            #expect(state.credits == start - both.buy + both.sell)
            #expect(state.credits < start)
            #expect(state.playerShip.hold.used == 0)
            index += 1
        }
    }

    @Test("The shipped route: buy at Cradle, fly the docked state to Forge, sell — credits strictly increase (US3-4, FR-003)")
    func shippedRouteGainsStrictly() throws {
        let market = try shippedMarket()
        let system = try launchSystem()
        let list = try CommodityList.load()

        // FR-003, asserted against the data as shipped: at least one commodity whose sell at
        // Forge strictly exceeds its buy at Cradle — the route the quickstart's profitable run
        // flies. The first such commodity in list order is the run; headlessly the flight is
        // the docked fact moved between the two stations (the crafted-dock precedent the whole
        // suite rests on).
        var route: Int?
        for index in 0..<list.count where route == nil {
            let buy = market.prices(ofStation: "station")![index].buy
            let sell = market.prices(ofStation: "station-b")![index].sell
            if sell > buy { route = index }
        }
        #expect(route != nil)
        let commodity = route!

        // The run: 1 item bought at Cradle's asking price out of the 1,000-credit launch wallet…
        var state = dockedState()
        let before = state.credits
        let buy = market.prices(ofStation: "station")![commodity].buy
        #expect(state.trade(.buy, commodity: commodity, amount: 1, market: market, system: system) == .accepted)
        #expect(state.credits == before - buy)
        #expect(state.playerShip.hold.amount(of: commodity) == 1)

        // …the ship flies to Forge — headlessly, the docked fact names Forge's body now —…
        state.docked = forge
        // …and the sale at Forge's bid price strictly exceeds the purchase: the wallet after
        // the sale is strictly above the wallet before it (US3-4, SC-004's headless half).
        let sell = market.prices(ofStation: "station-b")![commodity].sell
        #expect(sell > buy)
        #expect(state.trade(.sell, commodity: commodity, amount: 1, market: market, system: system) == .accepted)
        #expect(state.credits == before - buy + sell)
        #expect(state.credits > before)
        #expect(state.playerShip.hold.used == 0)
        #expect(state.tradeReceipt.seq == 2)
        #expect(state.tradeReceipt.accepted == true)
    }
}
