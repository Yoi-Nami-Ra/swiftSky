import Foundation
import Observation
import Synchronization
import Testing

@testable import SwiftSkyPlatform
@testable import SwiftSkySimulation

/// A settable flag an observation-tracking `onChange` closure (which is `@Sendable`) can flip.
private final class ChangeFlag: Sendable {
    private let value = Mutex(false)
    func set() { value.withLock { $0 = true } }
    var isSet: Bool { value.withLock { $0 } }
}

/// The snapshot's market fields (028 US4, contracts/market-screen.md C1–C5, research R9, R10;
/// quickstart check 12): the cadence classification of each new field — `marketOpen` an
/// open-state change that publishes on the applying frame, the wallet, the receipt, the price
/// rows and the hold facts data changes under the 1.0 s cadence — the receipt's `seq` rule that
/// keeps a repeated identical rejection publishable (C3), the rows built only while the market
/// is open (C4), and the model's per-field apply (025 FR-007, SKY-91's "per-field granularity"
/// finding: unchanged fields re-render nothing). Pure values, headless, no GPU and no running
/// app (SC-001, SC-005).
///
/// The build-and-compare allocation proof (025 FR-002) lives beside the allocation counter's own
/// suite (`AllocationCounterTests`): the counter's hook is process-wide, so only that one
/// serialized suite may install it — the guarantee is the same one this suite pins field by
/// field: every market field is an integer, a flag or a fixed-capacity `InlineArray` row, with no
/// string and no heap anywhere in the build.
@Suite("Screen snapshot market fields")
@MainActor
struct ScreenSnapshotMarketTests {
    // MARK: - Fixtures (the landed siblings' shapes, T002)

    /// A two-commodity list the crafted market prices, ids only mattering to the rule.
    private static let listJSON = """
    { "commodities": [
        { "id": "water", "name": "Water", "basePrice": 10 },
        { "id": "ore", "name": "Ore", "basePrice": 40 }
    ] }
    """

    /// A crafted market whose one table prices both commodities for the station `"port"`: water
    /// 12 / 7, ore 34 / 22 — numbers the row tests read back per index.
    private static let marketJSON = """
    { "stations": [
        { "id": "port", "prices": [
            { "commodity": "water", "buy": 12, "sell": 7 },
            { "commodity": "ore", "buy": 34, "sell": 22 }
        ] }
    ] }
    """

    private func list() throws -> CommodityList {
        try CommodityList(decoding: Data(Self.listJSON.utf8))
    }

    private func market() throws -> StationMarketData {
        try StationMarketData(decoding: Data(Self.marketJSON.utf8), stationIDs: ["port"], list: list())
    }

    /// A system with one station `"port"` fixed at the origin — the docked body the market
    /// resolves its table through.
    private func system() -> StarSystem {
        let station = StarSystemBody(
            id: "port",
            name: "Port",
            kind: .station,
            size: 6,
            placement: .fixed(Vector2(x: 0, y: 0)),
            dockingRadius: 10
        )
        return StarSystem(id: "sys", name: "S", bodies: [station])
    }

    /// A state docked at the station, market open or closed as asked, with the launch wallet and
    /// the launch hold.
    private func dockedState(marketOpen: Bool) -> SimulationState {
        var state = SimulationState(tickCount: 5, ship: Ship(), screenOpen: false)
        state.docked = DockTarget(bodyIndex: 0, centre: Vector2(x: 0, y: 0), dockingRadius: 10)
        state.marketOpen = marketOpen
        return state
    }

    /// An open-market snapshot built from the fixtures, with the hold carrying `amountOfWater` items of water.
    private func openSnapshot(amountOfWater: Int = 0) throws -> ScreenSnapshot {
        var state = dockedState(marketOpen: true)
        _ = state.playerShip.hold.add(amountOfWater, of: 0, size: 1)
        return ScreenSnapshot(state: state, system: system(), market: try market())
    }

    // MARK: - The build from the state (C2, C4, FR-013)

    @Test("An open market carries the wallet, the receipt, both prices per row and the hold facts")
    func openMarketCarriesData() throws {
        var state = dockedState(marketOpen: true)
        _ = state.playerShip.hold.add(5, of: 0, size: 1)
        state.trade(.buy, commodity: 0, amount: 2, market: try market(), system: system())
        let snapshot = ScreenSnapshot(state: state, system: system(), market: try market())

        #expect(snapshot.marketOpen)
        #expect(snapshot.isDocked)
        #expect(snapshot.credits == 1_000 - 2 * 12)
        #expect(snapshot.marketPriceCount == 2)
        #expect(snapshot.marketPrices[0] == MarketPriceRow(buy: 12, sell: 7))
        #expect(snapshot.marketPrices[1] == MarketPriceRow(buy: 34, sell: 22))
        #expect(snapshot.holdAmounts[0] == 7)
        #expect(snapshot.holdAmounts[1] == 0)
        #expect(snapshot.holdUsed == 7)
        #expect(snapshot.holdCapacity == 20)
        // The receipt is the state's own — the last applied trade, seq included (C3).
        #expect(snapshot.tradeReceipt == state.tradeReceipt)
        #expect(snapshot.tradeReceipt.seq == 1)
        // No strings in the market's fields: names resolve on the main thread from the list the
        // model holds (C12) — the snapshot's only string remains the docked body's name.
    }

    @Test("A closed market builds no rows and carries the zeroed constants (C4)")
    func closedMarketCarriesNoData() throws {
        var state = dockedState(marketOpen: false)
        // Cargo and a trade exist — and still nothing is carried: a closed market has no
        // consumer, whatever the hold and the receipt hold (FR-017).
        _ = state.playerShip.hold.add(5, of: 0, size: 1)
        state.trade(.buy, commodity: 0, amount: 1, market: try market(), system: system())
        let snapshot = ScreenSnapshot(state: state, system: system(), market: try market())

        #expect(!snapshot.marketOpen)
        #expect(snapshot.credits == 0)
        #expect(snapshot.tradeReceipt == ScreenSnapshot.noTrade)
        #expect(snapshot.marketPriceCount == 0)
        #expect(snapshot.marketPrices[0] == MarketPriceRow(buy: 0, sell: 0))
        #expect(snapshot.holdAmounts[0] == 0)
        #expect(snapshot.holdUsed == 0)
        #expect(snapshot.holdCapacity == 0)
    }

    @Test("An open market with no station table degrades to the zeroed rows (market-data C3)")
    func openWithoutTableDegrades() throws {
        let snapshot = ScreenSnapshot(state: dockedState(marketOpen: true), system: system(), market: .empty)
        #expect(snapshot.marketOpen)
        #expect(snapshot.marketPriceCount == 0)
        #expect(snapshot.credits == 0)
    }

    @Test("The docked flag, name and kind are unchanged by the market's fields (027 S1–S3)")
    func dockedFieldsUnchanged() throws {
        let snapshot = try openSnapshot()
        #expect(snapshot.isDocked)
        #expect(snapshot.dockedBodyName == "Port")
        #expect(snapshot.dockedBodyKind == .station)
    }

    // MARK: - Exact equality, the market's fields included (FR-003)

    @Test("A difference in any one market field is unequal — no tolerances")
    func perFieldDifferences() throws {
        let base = try openSnapshot()
        var credits = base; credits.credits = base.credits + 1
        var receipt = base
        receipt.tradeReceipt = TradeReceipt(
            seq: base.tradeReceipt.seq + 1,
            direction: base.tradeReceipt.direction,
            commodityIndex: base.tradeReceipt.commodityIndex,
            amount: base.tradeReceipt.amount,
            accepted: base.tradeReceipt.accepted,
            rejection: base.tradeReceipt.rejection
        )
        var buy = base; buy.marketPrices[0] = MarketPriceRow(buy: 99, sell: 7)
        var amount = base; amount.holdAmounts[0] = 1
        var used = base; used.holdUsed = 1
        var count = base; count.marketPriceCount = 1
        #expect(base != credits)
        #expect(base != receipt)
        #expect(base != buy)
        #expect(base != amount)
        #expect(base != used)
        #expect(base != count)
        // And the identity case: an equal build is equal.
        #expect(base == ScreenSnapshot(state: dockedState(marketOpen: true), system: system(), market: try market()))
    }

    // MARK: - The seq rule: a repeated identical rejection still publishes (C3, research R6)

    @Test("Two identical rejections differ in seq, so the second is a change the channel carries")
    func repeatedRejectionStillPublishes() throws {
        var state = dockedState(marketOpen: true)
        let market = try market(), system = system()
        // Two identical buys, each beyond the hold's space: the same reason, the same commodity,
        // the same items — the receipt's seq is the only difference.
        let first = state.trade(.buy, commodity: 1, amount: 100, market: market, system: system)
        let receiptOne = state.tradeReceipt
        let second = state.trade(.buy, commodity: 1, amount: 100, market: market, system: system)
        let receiptTwo = state.tradeReceipt
        #expect(first == .rejected(.notEnoughHoldSpace))
        #expect(second == .rejected(.notEnoughHoldSpace))
        #expect(receiptOne != receiptTwo)
        #expect(receiptTwo.seq == receiptOne.seq + 1)

        // Through the channel: the open snapshot with the first rejection publishes; the second
        // rejection's snapshot — equal but for the seq — publishes too once the cadence allows
        // (C2's data cadence, never suppressed by the change check).
        var stateOne = dockedState(marketOpen: true)
        stateOne.tradeReceipt = receiptOne
        var stateTwo = dockedState(marketOpen: true)
        stateTwo.tradeReceipt = receiptTwo
        var channel = ScreenChannel()
        let publishedOne = channel.decide(
            stateOpen: true,
            candidate: { ScreenSnapshot(state: stateOne, system: system, market: market) },
            timestamp: 0
        )
        #expect(publishedOne != nil)
        // At 0.5 s: still inside the cadence — nothing yet (C7).
        var held = channel.decide(
            stateOpen: true,
            candidate: { ScreenSnapshot(state: stateTwo, system: system, market: market) },
            timestamp: 0.5
        )
        #expect(held == nil)
        // At 1.0 s: the repeated rejection publishes — the seq made it a change (C3).
        held = channel.decide(
            stateOpen: true,
            candidate: { ScreenSnapshot(state: stateTwo, system: system, market: market) },
            timestamp: 1.0
        )
        #expect(held != nil)
    }

    // MARK: - The cadence classification of each field (C1, C2; quickstart check 12)

    @Test("A marketOpen change is an open-state change: it publishes on the applying frame (C1)")
    func marketOpenPublishesPromptly() throws {
        var channel = ScreenChannel()
        // The docked screen opens first (its own open-state publish), the market closed.
        let docked = dockedState(marketOpen: false)
        _ = channel.decide(
            stateOpen: true,
            candidate: { ScreenSnapshot(state: docked, system: self.system(), market: try! self.market()) },
            timestamp: nil
        )
        #expect(channel.lastPublished?.isDocked == true)
        #expect(channel.lastPublished?.marketOpen == false)

        // The market opens on the applying frame — no clock, ahead of the cadence (C1, FR-005).
        let opened = dockedState(marketOpen: true)
        let published = channel.decide(
            stateOpen: true,
            candidate: { ScreenSnapshot(state: opened, system: self.system(), market: try! self.market()) },
            timestamp: nil
        )
        #expect(published?.marketOpen == true)
        #expect(channel.lastDataPublishClock == nil)

        // And closes the same way — the closing publish is what removes the screen.
        let closed = dockedState(marketOpen: false)
        let closePublished = channel.decide(
            stateOpen: true,
            candidate: { ScreenSnapshot(state: closed, system: self.system(), market: try! self.market()) },
            timestamp: nil
        )
        #expect(closePublished?.marketOpen == false)
    }

    @Test("Credits, receipt, price and hold changes are data changes: the 1.0 s cadence governs (C2)")
    func dataFieldsAreCadenced() throws {
        var channel = ScreenChannel()
        _ = channel.decide(
            stateOpen: true,
            candidate: { self.snapshot(marketOpen: true, credits: 1_000) },
            timestamp: 0
        )
        // 0.99 s: every one of the data fields is held.
        #expect(channel.decide(
            stateOpen: true,
            candidate: { self.snapshot(marketOpen: true, credits: 990) },
            timestamp: 0.99
        ) == nil)
        #expect(channel.decide(
            stateOpen: true,
            candidate: { self.snapshot(marketOpen: true, receiptSeq: 1) },
            timestamp: 0.99
        ) == nil)
        #expect(channel.decide(
            stateOpen: true,
            candidate: { self.snapshot(marketOpen: true, waterBuy: 99) },
            timestamp: 0.99
        ) == nil)
        #expect(channel.decide(
            stateOpen: true,
            candidate: { self.snapshot(marketOpen: true, waterHeld: 3) },
            timestamp: 0.99
        ) == nil)
        // Exactly 1.0 s: each publishes — the data cadence's bound (C7).
        #expect(channel.decide(
            stateOpen: true,
            candidate: { self.snapshot(marketOpen: true, credits: 990) },
            timestamp: 1.0
        ) != nil)
        #expect(channel.decide(
            stateOpen: true,
            candidate: { self.snapshot(marketOpen: true, waterHeld: 3) },
            timestamp: 2.0
        ) != nil)
    }

    /// A minimal open-market snapshot with one field varied — the data-field cadence probe.
    private func snapshot(
        marketOpen: Bool,
        credits: Int = 1_000,
        receiptSeq: UInt64 = 0,
        waterBuy: Int = 12,
        waterHeld: Int = 0
    ) -> ScreenSnapshot {
        var prices = InlineArray<16, MarketPriceRow>(repeating: MarketPriceRow(buy: 0, sell: 0))
        prices[0] = MarketPriceRow(buy: waterBuy, sell: 7)
        var amount = InlineArray<16, Int>(repeating: 0)
        amount[0] = waterHeld
        return ScreenSnapshot(
            isDocked: true,
            dockedBodyName: "Port",
            dockedBodyKind: .station,
            marketOpen: marketOpen,
            credits: credits,
            tradeReceipt: TradeReceipt(
                seq: receiptSeq, direction: .buy, commodityIndex: 0, amount: 0,
                accepted: receiptSeq == 0, rejection: nil
            ),
            marketPrices: prices,
            marketPriceCount: 1,
            holdAmounts: amount,
            holdUsed: waterHeld,
            holdCapacity: 20
        )
    }

    // MARK: - The model's per-field apply (025 FR-007; SKY-91's finding)

    @Test("The model holds the commodity list once, for the screen's row names (C12)")
    func modelHoldsTheList() throws {
        let withList = ScreenModel(commodities: try list())
        #expect(withList.commodities?.count == 2)
        #expect(withList.commodities?[0].name == "Water")
        let without = ScreenModel()
        #expect(without.commodities == nil)
    }

    @Test("A market publish applies every new field; an equal publish writes nothing")
    func modelAppliesTheMarketFields() throws {
        let model = ScreenModel()
        let open = try openSnapshot()
        model.apply(open, sequence: 1)
        #expect(model.marketOpen)
        #expect(model.credits == open.credits)
        #expect(model.tradeReceipt == open.tradeReceipt)
        #expect(model.marketPrices[0] == MarketPriceRow(buy: 12, sell: 7))
        #expect(model.marketPriceCount == 2)
        #expect(model.holdAmounts[0] == 0)
        #expect(model.holdUsed == 0)
        #expect(model.holdCapacity == 20)

        // An equal snapshot at a newer sequence: nothing fires (C13's rule, the market's fields
        // included).
        let anyChange = ChangeFlag()
        withObservationTracking {
            _ = model.marketOpen
            _ = model.credits
            _ = model.tradeReceipt
            _ = model.marketPrices[0]
            _ = model.holdAmounts[0]
            _ = model.holdUsed
        } onChange: {
            anyChange.set()
        }
        model.apply(open, sequence: 2)
        #expect(!anyChange.isSet)
    }

    @Test("A credits-only publish writes only credits — unchanged fields re-render nothing")
    func perFieldMarketApply() throws {
        let model = ScreenModel()
        model.apply(try openSnapshot(), sequence: 1)

        let creditsChanged = ChangeFlag()
        let receiptChanged = ChangeFlag()
        let amountsChanged = ChangeFlag()
        withObservationTracking { _ = model.credits } onChange: { creditsChanged.set() }
        withObservationTracking { _ = model.tradeReceipt } onChange: { receiptChanged.set() }
        withObservationTracking { _ = model.holdAmounts[0] } onChange: { amountsChanged.set() }

        var sold = try openSnapshot()
        sold.credits = 1_000 + 16
        model.apply(sold, sequence: 2)

        #expect(model.credits == 1_016)
        #expect(creditsChanged.isSet)
        #expect(!receiptChanged.isSet)
        #expect(!amountsChanged.isSet)

        // A hold-only publish (a buy): only the hold fields fire.
        let creditsChangedAgain = ChangeFlag()
        withObservationTracking { _ = model.credits } onChange: { creditsChangedAgain.set() }
        var bought = sold
        bought.holdAmounts[0] = 3
        bought.holdUsed = 3
        model.apply(bought, sequence: 3)
        #expect(model.holdAmounts[0] == 3)
        #expect(amountsChanged.isSet)
        #expect(!creditsChangedAgain.isSet)
    }

    @Test("The stale-sequence guard drops an older market publish whole")
    func staleMarketPublishDropped() throws {
        let model = ScreenModel()
        model.apply(try openSnapshot(), sequence: 5)
        let before = (model.marketOpen, model.credits, model.marketPriceCount)
        var older = try openSnapshot()
        older.credits = 0
        older.marketOpen = false
        model.apply(older, sequence: 4)
        #expect((model.marketOpen, model.credits, model.marketPriceCount) == before)
    }
}
