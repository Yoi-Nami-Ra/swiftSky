import Testing

@testable import SwiftSkyPlatform
import SwiftSkySimulation

/// The snapshot's contract (025 FR-001–FR-003, contracts C1–C3, quickstart check 2): exact equality,
/// the embedded hold's bounds, and the speed as the velocity's magnitude. A pure value, so these
/// tests need no GPU and no running app (SC-005).
@Suite("Screen snapshot")
struct ScreenSnapshotTests {
    /// A hold with `count` valid slots, slot `i` carrying `i + 1` tons, so every slot differs. The
    /// capacity is generous so every fill lands.
    private func hold(count: Int, capacity: Int = 200) -> CargoHold {
        var hold = CargoHold(capacity: capacity, commodityCount: count)
        var index = 0
        while index < count {
            _ = hold.add(index + 1, of: index)
            index += 1
        }
        return hold
    }

    // MARK: - Exact equality (C1, C3, FR-003)

    @Test("Equal fields are equal")
    func equalFields() {
        let a = ScreenSnapshot(screenOpen: true, shipSpeed: 12.5, hold: hold(count: 6))
        let b = ScreenSnapshot(screenOpen: true, shipSpeed: 12.5, hold: hold(count: 6))
        #expect(a == b)
    }

    @Test("A 1-ulp speed difference is unequal — no tolerances (FR-003)")
    func oneUlpSpeedDifference() {
        let speed = 5.0
        let exact = ScreenSnapshot(screenOpen: false, shipSpeed: speed, hold: hold(count: 6))
        let oneUlp = ScreenSnapshot(screenOpen: false, shipSpeed: speed + speed.ulp, hold: hold(count: 6))
        #expect(speed + speed.ulp != speed)
        #expect(exact != oneUlp)
    }

    @Test("An open-state difference and a hold difference are each unequal")
    func openAndHoldDifferences() {
        let base = ScreenSnapshot(screenOpen: false, shipSpeed: 3, hold: hold(count: 6))
        #expect(base != ScreenSnapshot(screenOpen: true, shipSpeed: 3, hold: hold(count: 6)))
        #expect(base != ScreenSnapshot(screenOpen: false, shipSpeed: 3, hold: hold(count: 6, capacity: 21)))
        #expect(base != ScreenSnapshot(screenOpen: false, shipSpeed: 3, hold: hold(count: 7)))
        // A slot's tons are part of equality, not just the count.
        var otherSlot = hold(count: 6)
        _ = otherSlot.add(1, of: 2)
        #expect(base != ScreenSnapshot(screenOpen: false, shipSpeed: 3, hold: otherSlot))
    }

    // MARK: - The hold's bounds and the omission rule (C3, FR-002)

    @Test("commodityCount 0, 6 and 16 embed as they are; 16 is the cap")
    func holdBounds() {
        for count in [0, 6, 16] {
            let snapshot = ScreenSnapshot(screenOpen: true, shipSpeed: 1, hold: hold(count: count))
            #expect(snapshot.hold.commodityCount == count)
        }
        // Above the cap the hold clamps to 16 — rows beyond the cap are omitted, never truncated
        // mid-row (FR-002's edge case).
        let over = CargoHold(capacity: 20, commodityCount: 17)
        #expect(over.commodityCount == 16)
    }

    @Test("Slots past the count are not rows (FR-002)")
    func slotsPastTheCountAreNotRows() {
        let snapshot = ScreenSnapshot(screenOpen: true, shipSpeed: 0, hold: hold(count: 6))
        // An unknown slot reads 0 and cannot carry tons: the hold's own validity is the omission rule.
        var probe = snapshot.hold
        var index = 6
        while index < CargoHold.maxCommodities {
            #expect(snapshot.hold.tons(of: index) == 0)
            #expect(probe.add(1, of: index) == .unknownCommodity)
            index += 1
        }
        // The valid slots are the rows.
        #expect(snapshot.hold.tons(of: 5) == 6)
    }

    // MARK: - The speed is the velocity's magnitude (C2, FR-001)

    @Test("Speed is the velocity's magnitude: at rest, on the axes, diagonally")
    func speedIsMagnitude() {
        func snapshot(velocity: Vector2) -> ScreenSnapshot {
            let ship = Ship(position: .zero, velocity: velocity, heading: 0, angularVelocity: 0)
            return ScreenSnapshot(state: SimulationState(tickCount: 5, ship: ship, screenOpen: true))
        }
        #expect(snapshot(velocity: Vector2(x: 0, y: 0)).shipSpeed == 0)
        #expect(snapshot(velocity: Vector2(x: -5, y: 0)).shipSpeed == 5)
        #expect(snapshot(velocity: Vector2(x: 0, y: 12)).shipSpeed == 12)
        #expect(snapshot(velocity: Vector2(x: 3, y: 4)).shipSpeed == 5)
        #expect(snapshot(velocity: Vector2(x: 1, y: 1)).shipSpeed == (2.0).squareRoot())
    }

    @Test("A snapshot from a state carries its screen state and hold (C1, C2)")
    func fromState() {
        var hold = CargoHold(capacity: 20, commodityCount: 6)
        _ = hold.add(4, of: 0)
        let ship = Ship(position: .zero, velocity: Vector2(x: 0, y: 0), heading: 0, angularVelocity: 0, hold: hold)
        let state = SimulationState(tickCount: 9, ship: ship, screenOpen: true)
        let snapshot = ScreenSnapshot(state: state)
        #expect(snapshot.screenOpen)
        #expect(snapshot.hold == hold)
        #expect(snapshot.hold.tons(of: 0) == 4)
    }
}
