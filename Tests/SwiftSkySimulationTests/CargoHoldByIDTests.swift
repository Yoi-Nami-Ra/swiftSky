import Foundation
import Testing

@testable import SwiftSkySimulation

/// The id-checked hold operations (022 FR-004, FR-005, US2 scenario 2): an id that is not in the list is
/// rejected even on the 16-slot launch hold, whose index API accepts any slot.
@Suite("CargoHold by id")
struct CargoHoldByIDTests {
    private let list = try! CommodityList(decoding: Data("""
        { "commodities": [
          { "id": "water", "name": "Water", "basePrice": 10 },
          { "id": "ore", "name": "Ore", "basePrice": 40 }
        ] }
        """.utf8))

    @Test func unknownIDIsRejectedOnTheLaunchHold() {
        var hold = Ship().hold
        let before = hold
        #expect(hold.add(1, of: "no-such-commodity", in: list) == .unknownCommodity)
        #expect(hold.remove(0, of: "no-such-commodity", in: list) == .unknownCommodity)
        #expect(hold == before)
    }

    @Test func knownIDAddsAndRemovesAtItsIndex() {
        var hold = CargoHold(capacity: 20)
        #expect(hold.add(5, of: "ore", in: list) == nil)
        #expect(hold.amount(of: 1) == 5)
        #expect(hold.remove(2, of: "ore", in: list) == nil)
        #expect(hold.amount(of: 1) == 3)
        #expect(hold.used == 3)
    }

    @Test func knownIDKeepsTheIndexRules() {
        var hold = CargoHold(capacity: 20)
        #expect(hold.add(21, of: "water", in: list) == .overCapacity)
        #expect(hold.remove(1, of: "water", in: list) == .notEnoughStock)
        #expect(hold == CargoHold(capacity: 20))
    }

    @Test func idOperationsUseTheListsSize() throws {
        let bulky = try CommodityList(decoding: Data("""
            { "commodities": [ { "id": "ore", "name": "Ore", "basePrice": 40, "size": 3 } ] }
            """.utf8))
        var hold = CargoHold(capacity: 20)
        #expect(hold.add(7, of: "ore", in: bulky) == .overCapacity)
        #expect(hold.add(6, of: "ore", in: bulky) == nil)
        #expect(hold.used == 18)
        #expect(hold.remove(2, of: "ore", in: bulky) == nil)
        #expect(hold.used == 12)
    }

    @Test func negativeWinsOverUnknownID() {
        var hold = CargoHold(capacity: 20)
        #expect(hold.add(-1, of: "no-such-commodity", in: list) == .negativeAmount)
        #expect(hold.remove(-1, of: "no-such-commodity", in: list) == .negativeAmount)
    }
}

/// Holes the 022 review's mutation probe found: behaviour no earlier test could catch breaking.
@Suite("Cargo hold contract gaps")
struct CargoHoldContractTests {
    private final class TestBundleMarker {}

    @Test func bundleWithoutTheFileThrowsFileMissing() {
        #expect(throws: CommodityListError.fileMissing) {
            try CommodityList.load(from: Bundle(for: TestBundleMarker.self))
        }
    }

    @Test func bundledListOrderAndNamesArePinned() throws {
        // The overlay prints names by slot index, so the order is part of the contract.
        let list = try CommodityList.load()
        #expect(list.commodities.map(\.id) == ["water", "food", "ore", "metals", "machinery", "electronics"])
        #expect(list.commodities.map(\.name) == ["Water", "Food", "Ore", "Metals", "Machinery", "Electronics"])
    }

    @Test func shipInitsKeepTheHoldTheyAreGiven() {
        let hold = CargoHold(capacity: 3, commodityCount: 2)
        #expect(Ship(hold: hold).hold == hold)
        let moving = Ship(
            position: .zero, velocity: .zero, heading: 0, angularVelocity: 0, hold: hold
        )
        #expect(moving.hold == hold)
    }

    @Test func equalityComparesCapacityAndCount() {
        #expect(CargoHold(capacity: 5) != CargoHold(capacity: 6))
        #expect(CargoHold(capacity: 5, commodityCount: 3) != CargoHold(capacity: 5, commodityCount: 4))
        #expect(CargoHold(capacity: 5, commodityCount: 3) == CargoHold(capacity: 5, commodityCount: 3))
    }

    @Test func removeChecksNegativeBeforeUnknown() {
        var hold = CargoHold(capacity: 20, commodityCount: 3)
        #expect(hold.remove(-1, of: 9, size: 1) == .negativeAmount)
    }

    @Test func addChecksUnknownBeforeCapacity() {
        var hold = CargoHold(capacity: 20, commodityCount: 3)
        #expect(hold.add(Int.max, of: 9, size: 1) == .unknownCommodity)
    }
}
