import Observation
import Synchronization
import Testing

@testable import SwiftSkyPlatform
import SwiftSkySimulation

/// A settable flag an observation-tracking `onChange` closure (which is `@Sendable`) can flip.
private final class ChangeFlag: Sendable {
    private let value = Mutex(false)
    func set() { value.withLock { $0 = true } }
    var isSet: Bool { value.withLock { $0 } }
}

/// The model's contract (025 FR-005, FR-007, contracts C13–C16, quickstart check 3): per-field apply,
/// the staleness guard and the initial state, `@MainActor` and headless — no view, no loop, no GPU
/// (SC-005). The properties are `private(set)`, so "no other writer exists" (C16) is enforced by the
/// compiler; these tests assert everything visible through the model's own API.
@Suite("Screen model")
@MainActor
struct ScreenModelTests {
    private func hold(count: Int, capacity: Int = 20) -> CargoHold {
        var hold = CargoHold(capacity: capacity, commodityCount: count)
        _ = hold.add(count + 1, of: 0)
        return hold
    }

    private func snapshot(open: Bool, speed: Double, hold: CargoHold) -> ScreenSnapshot {
        ScreenSnapshot(screenOpen: open, shipSpeed: speed, hold: hold)
    }

    // MARK: - The initial state, and the quiet exception (C15)

    @Test("Created closed, with zeroed data fields")
    func createdClosed() {
        let model = ScreenModel()
        #expect(!model.isOpen)
        #expect(model.shipSpeed == 0)
        #expect(model.holdCapacity == 0)
        #expect(model.holdCommodityCount == 0)
        var index = 0
        while index < 16 {
            #expect(model.holdTons[index] == 0)
            index += 1
        }
    }

    @Test("The quiet exception: initiallyOpen creates the model open")
    func createdOpenInQuietMode() {
        let model = ScreenModel(initiallyOpen: true)
        #expect(model.isOpen)
        #expect(model.shipSpeed == 0)
    }

    // MARK: - Order and staleness (C14, FR-005)

    @Test("A sequence not greater than the last applied changes nothing")
    func staleSequenceDropped() {
        let model = ScreenModel()
        let applied = snapshot(open: true, speed: 5, hold: hold(count: 3))
        model.apply(applied, sequence: 5)
        let before = (model.isOpen, model.shipSpeed, model.holdCapacity, model.holdCommodityCount)
        // An equal sequence: dropped.
        model.apply(snapshot(open: false, speed: 99, hold: hold(count: 6)), sequence: 5)
        #expect((model.isOpen, model.shipSpeed, model.holdCapacity, model.holdCommodityCount) == before)
        // A lower sequence: dropped.
        model.apply(snapshot(open: false, speed: 99, hold: hold(count: 6)), sequence: 3)
        #expect((model.isOpen, model.shipSpeed, model.holdCapacity, model.holdCommodityCount) == before)
        // A sequence of 0 — the channel's pre-first-publish value — never applies either.
        model.apply(snapshot(open: false, speed: 99, hold: hold(count: 6)), sequence: 0)
        #expect(model.shipSpeed == 5)
        // A greater sequence applies: the visible state is the highest sequence's.
        model.apply(snapshot(open: false, speed: 2, hold: hold(count: 3)), sequence: 6)
        #expect(!model.isOpen)
        #expect(model.shipSpeed == 2)
    }

    // MARK: - Per-field apply (C13, FR-007)

    @Test("A newer snapshot writes only the fields that differ")
    func perFieldApply() {
        let model = ScreenModel()
        let hold = hold(count: 4)
        model.apply(snapshot(open: true, speed: 5, hold: hold), sequence: 1)
        #expect(model.isOpen)
        #expect(model.shipSpeed == 5)
        #expect(model.holdCapacity == hold.capacity)
        #expect(model.holdCommodityCount == hold.commodityCount)
        #expect(model.holdTons[0] == hold.tons(of: 0))
        // A speed-only change leaves the hold properties untouched.
        model.apply(snapshot(open: true, speed: 6, hold: hold), sequence: 2)
        #expect(model.shipSpeed == 6)
        #expect(model.holdCapacity == hold.capacity)
        #expect(model.holdCommodityCount == hold.commodityCount)
        #expect(model.holdTons[0] == hold.tons(of: 0))
        // An open-state-only change leaves the data untouched.
        model.apply(snapshot(open: false, speed: 6, hold: hold), sequence: 3)
        #expect(!model.isOpen)
        #expect(model.shipSpeed == 6)
        #expect(model.holdTons[0] == hold.tons(of: 0))
    }

    @Test("An equal snapshot writes nothing — no observable mutation fires (C13)")
    func equalSnapshotWritesNothing() {
        let model = ScreenModel()
        let hold = hold(count: 2)
        let applied = snapshot(open: true, speed: 5, hold: hold)
        model.apply(applied, sequence: 1)

        let anyChange = ChangeFlag()
        withObservationTracking {
            _ = model.isOpen
            _ = model.shipSpeed
            _ = model.holdCapacity
            _ = model.holdCommodityCount
            _ = model.holdTons[0]
        } onChange: {
            anyChange.set()
        }
        // The same snapshot at a newer sequence: the guard passes, the comparison writes nothing.
        model.apply(applied, sequence: 2)
        #expect(!anyChange.isSet)

        // A changed speed fires the speed's observers and nothing else's.
        let speedChanged = ChangeFlag()
        withObservationTracking {
            _ = model.shipSpeed
        } onChange: {
            speedChanged.set()
        }
        let holdChanged = ChangeFlag()
        withObservationTracking {
            _ = model.holdTons[0]
        } onChange: {
            holdChanged.set()
        }
        model.apply(snapshot(open: true, speed: 7, hold: hold), sequence: 3)
        #expect(speedChanged.isSet)
        #expect(!holdChanged.isSet)
    }

    @Test("The hold's slots are written one by one; slots past the count stay zeros (FR-002)")
    func holdSlotsApplied() {
        let model = ScreenModel()
        var hold = CargoHold(capacity: 20, commodityCount: 3)
        _ = hold.add(7, of: 1)
        model.apply(snapshot(open: true, speed: 1, hold: hold), sequence: 1)
        #expect(model.holdCommodityCount == 3)
        #expect(model.holdTons[0] == 0)
        #expect(model.holdTons[1] == 7)
        #expect(model.holdTons[2] == 0)
        // Past the count: carried as zeros, not rows.
        var index = 3
        while index < 16 {
            #expect(model.holdTons[index] == 0)
            index += 1
        }
    }
}
