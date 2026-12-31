import Testing
@testable import SwiftSkySimulation

@Suite("CargoHold")
struct CargoHoldTests {
    // MARK: US1

    @Test func addThenReadBack() {
        var hold = CargoHold(capacity: 20)
        #expect(hold.add(5, of: 0, size: 1) == nil)
        #expect(hold.amount(of: 0) == 5)
        #expect(hold.used == 5)
        #expect(hold.free == 15)
    }

    @Test func removeReducesStock() {
        var hold = CargoHold(capacity: 20)
        _ = hold.add(5, of: 1, size: 1)
        #expect(hold.remove(2, of: 1, size: 1) == nil)
        #expect(hold.amount(of: 1) == 3)
        #expect(hold.used == 3)
        #expect(hold.free == 17)
    }

    @Test func fillsToExactlyCapacityThenRejects() {
        var hold = CargoHold(capacity: 20)
        #expect(hold.add(12, of: 0, size: 1) == nil)
        #expect(hold.add(8, of: 3, size: 1) == nil)
        #expect(hold.used == 20)
        #expect(hold.free == 0)
        let before = hold
        #expect(hold.add(1, of: 0, size: 1) == .overCapacity)
        #expect(hold == before)
    }

    @Test func nineteenUsedRejectsTwo() {
        var hold = CargoHold(capacity: 20)
        _ = hold.add(19, of: 0, size: 1)
        let before = hold
        #expect(hold.add(2, of: 1, size: 1) == .overCapacity)
        #expect(hold == before)
        #expect(hold.add(1, of: 1, size: 1) == nil)
    }

    @Test func removeMoreThanHeldRejected() {
        var hold = CargoHold(capacity: 20)
        _ = hold.add(3, of: 2, size: 1)
        _ = hold.add(5, of: 4, size: 1)
        let before = hold
        #expect(hold.remove(4, of: 2, size: 1) == .notEnoughStock)
        #expect(hold == before)
    }

    @Test func zeroAmountOnKnownCommodityIsAcceptedAndChangesNothing() {
        var hold = CargoHold(capacity: 20)
        _ = hold.add(4, of: 0, size: 1)
        let before = hold
        #expect(hold.add(0, of: 0, size: 1) == nil)
        #expect(hold.remove(0, of: 5, size: 1) == nil)
        #expect(hold == before)
    }

    @Test func capacityZeroAcceptsNothing() {
        var hold = CargoHold(capacity: 0, commodityCount: 6)
        #expect(hold.add(1, of: 0, size: 1) == .overCapacity)
        #expect(hold.add(0, of: 0, size: 1) == nil)
        #expect(hold.used == 0)
        #expect(hold.free == 0)
    }

    @Test func launchHoldIsEmptyWithCapacityForty() {
        let hold = CargoHold.launch
        #expect(hold.capacity == 40)
        #expect(hold.used == 0)
        #expect(hold.free == 40)
        #expect(hold.commodityCount == 16)
    }

    @Test func negativeCapacityIsClampedAndCountIsClamped() {
        #expect(CargoHold(capacity: -5, commodityCount: 3).capacity == 0)
        #expect(CargoHold(capacity: 5, commodityCount: 99).commodityCount == 16)
        #expect(CargoHold(capacity: 5, commodityCount: -1).commodityCount == 0)
    }

    // MARK: US2

    @Test func negativeAmountsRejected() {
        var hold = CargoHold(capacity: 20)
        _ = hold.add(3, of: 0, size: 1)
        let before = hold
        #expect(hold.add(-1, of: 0, size: 1) == .negativeAmount)
        #expect(hold.remove(-1, of: 0, size: 1) == .negativeAmount)
        #expect(hold == before)
    }

    @Test func unknownIndexRejected() {
        var hold = CargoHold(capacity: 20, commodityCount: 6)
        let before = hold
        for index in [-1, Int.min, 6, 7, 16, 1_000, Int.max] {
            #expect(hold.add(1, of: index, size: 1) == .unknownCommodity)
            #expect(hold.remove(1, of: index, size: 1) == .unknownCommodity)
            #expect(hold.amount(of: index) == 0)
        }
        #expect(hold == before)
    }

    @Test func unknownIndexOnFullSizeHold() {
        var hold = CargoHold(capacity: 20)
        #expect(hold.add(1, of: 16, size: 1) == .unknownCommodity)
        #expect(hold.add(1, of: 15, size: 1) == nil)
    }

    @Test func zeroAmountOnUnknownCommodityIsUnknown() {
        var hold = CargoHold(capacity: 20, commodityCount: 3)
        #expect(hold.add(0, of: 3, size: 1) == .unknownCommodity)
        #expect(hold.remove(0, of: -1, size: 1) == .unknownCommodity)
    }

    @Test func negativeAmountWinsOverUnknownCommodity() {
        var hold = CargoHold(capacity: 20, commodityCount: 3)
        #expect(hold.add(-1, of: 9, size: 1) == .negativeAmount)
    }

    @Test func extremeAmountsDoNotWrap() {
        var hold = CargoHold(capacity: 20)
        _ = hold.add(7, of: 0, size: 1)
        let before = hold
        #expect(hold.add(Int.max, of: 0, size: 1) == .overCapacity)
        #expect(hold.add(Int.min, of: 0, size: 1) == .negativeAmount)
        #expect(hold.remove(Int.max, of: 0, size: 1) == .notEnoughStock)
        #expect(hold.remove(Int.min, of: 0, size: 1) == .negativeAmount)
        #expect(hold == before)
    }

    @Test func generatedSequenceKeepsInvariants() {
        var hold = CargoHold(capacity: 20, commodityCount: 6)
        var state: UInt64 = 0x9E37_79B9_7F4A_7C15
        func next() -> Int {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            return Int(truncatingIfNeeded: state >> 33)
        }
        var accepted = 0
        var rejected = 0
        for _ in 0..<5_000 {
            let amount = next() % 14 - 3
            let index = next() % 9 - 1
            let size = max(0, index) % 3 + 1
            let before = hold
            let result = next() % 2 == 0 ? hold.add(amount, of: index, size: size)
                : hold.remove(amount, of: index, size: size)
            if result == nil {
                accepted += 1
            } else {
                rejected += 1
                #expect(hold == before)
            }
            #expect(hold.used <= hold.capacity)
            #expect(hold.used == (0..<16).reduce(0) { $0 + hold.amount(of: $1) * ($1 % 3 + 1) })
            #expect(hold.free >= 0)
            for slot in 0..<16 { #expect(hold.amount(of: slot) >= 0) }
        }
        #expect(accepted > 0)
        #expect(rejected > 0)
    }

    // MARK: Item sizes (SKY-130)

    /// A hold rebuilt with `amounts[i]` items of commodity `i`, each `sizes[i]` cargo units.
    private func restored(_ amounts: [Int], sizes: [Int], capacity: Int = 20) -> CargoHold? {
        var slots = InlineArray<16, Int>(repeating: 0)
        var slotSizes = InlineArray<16, Int>(repeating: 0)
        for index in amounts.indices {
            slots[index] = amounts[index]
            slotSizes[index] = sizes[index]
        }
        return CargoHold(capacity: capacity, restoring: slots, sizes: slotSizes)
    }

    @Test func sizeCountsAgainstTheSpaceNotTheAmount() {
        var hold = CargoHold(capacity: 20)
        #expect(hold.add(4, of: 0, size: 3) == nil)
        #expect(hold.add(2, of: 1, size: 1) == nil)
        #expect(hold.amount(of: 0) == 4)
        #expect(hold.used == 14)
        #expect(hold.free == 6)
        #expect(hold.remove(1, of: 0, size: 3) == nil)
        #expect(hold.amount(of: 0) == 3)
        #expect(hold.used == 11)
    }

    @Test func largeItemsFillTheHoldExactly() {
        var hold = CargoHold(capacity: 20)
        #expect(hold.add(5, of: 0, size: 4) == nil)
        #expect(hold.free == 0)
        let before = hold
        #expect(hold.add(1, of: 1, size: 1) == .overCapacity)
        #expect(hold == before)
    }

    @Test func oneCargoUnitTooManyIsRejected() {
        var hold = CargoHold(capacity: 20)
        #expect(hold.add(7, of: 0, size: 3) == .overCapacity)
        #expect(hold == CargoHold(capacity: 20))
        #expect(hold.add(6, of: 0, size: 3) == nil)
        // 2 cargo units free: an item of 3 does not fit, one of 2 does.
        #expect(hold.add(1, of: 0, size: 3) == .overCapacity)
        #expect(hold.add(1, of: 1, size: 2) == nil)
        #expect(hold.free == 0)
    }

    @Test func removingTheLastStackEmptiesTheHold() {
        var hold = CargoHold(capacity: 20)
        _ = hold.add(6, of: 2, size: 3)
        #expect(hold.remove(6, of: 2, size: 3) == nil)
        #expect(hold == CargoHold(capacity: 20))
        #expect(hold.used == 0)
    }

    @Test func hugeAmountOfLargeItemsDoesNotWrap() {
        var hold = CargoHold(capacity: Int.max)
        // The product of each would wrap; Int.max / 2 + 1 items of 2 wrap to a negative load.
        for amount in [Int.max, Int.max - 1, Int.max / 2 + 1] {
            #expect(hold.add(amount, of: 0, size: 2) == .overCapacity)
        }
        #expect(hold.used == 0)
        #expect(hold.add(Int.max / 2, of: 0, size: 2) == nil)
        #expect(hold.free == 1)
    }

    @Test func sizeBelowOneIsRejectedNotATrap() {
        var hold = CargoHold(capacity: 20)
        for size in [0, -1, Int.min] {
            #expect(!hold.hasSpace(for: 1, size: size))
            #expect(hold.add(1, of: 0, size: size) == .overCapacity)
        }
        #expect(hold == CargoHold(capacity: 20))
    }

    @Test func restoreRecomputesTheLoadFromCurrentSizes() throws {
        var expected = CargoHold(capacity: 20)
        _ = expected.add(3, of: 0, size: 2)
        _ = expected.add(5, of: 1, size: 1)
        #expect(try #require(restored([3, 5], sizes: [2, 1])) == expected)
    }

    @Test func overfilledHoldKeepsItsCargoAndOnlyEmpties() throws {
        // 20 items saved at size 1, now size 3.
        var hold = try #require(restored([20], sizes: [3]))
        #expect(hold.amount(of: 0) == 20)
        #expect(hold.used == 60)
        #expect(hold.free == -40)
        let before = hold
        for amount in [0, 1, Int.max] {
            #expect(hold.add(amount, of: 1, size: 1) == .overCapacity)
        }
        #expect(hold == before)
        // 21 of 20: still over, by less than one item.
        #expect(hold.remove(13, of: 0, size: 3) == nil)
        #expect(hold.free == -1)
        #expect(hold.add(0, of: 0, size: 3) == .overCapacity)
        #expect(hold.remove(1, of: 0, size: 3) == nil)
        #expect(hold.free == 2)
        #expect(hold.add(2, of: 1, size: 1) == nil)
    }

    @Test func restoreRefusesNegativeAndOverflowingLoads() {
        #expect(restored([-1], sizes: [1]) == nil)
        #expect(restored([Int.max], sizes: [2]) == nil)
        #expect(restored([Int.max, 1], sizes: [1, 1]) == nil)
        #expect(restored([Int.max], sizes: [1])?.used == Int.max)
    }
}
