import Testing

@testable import SwiftSkySimulation

/// The screen state's transitions (025 FR-008, FR-009, contracts C17–C18, quickstart check 4): pure
/// logic-layer state, so these tests need no GPU and no running app (SC-005). Every transition is
/// compared with `StateBits`' `bits(_:)`, so whole-state bit-for-bit equality covers the new field —
/// and proves `closeScreen()` touches nothing else.
@Suite("Screen state")
struct ScreenStateTests {
    /// The state's bits without the trailing screen-state bit (0 closed, 1 open).
    private func bitsBesideScreen(_ state: SimulationState) -> [UInt64] {
        Array(bits(state).dropLast())
    }

    // MARK: - The initial condition (C18, C20)

    @Test("A state created with screenOpen: true starts open, everything else as at launch")
    func initialConditionOpens() {
        let open = SimulationState(screenOpen: true)
        let closed = SimulationState()
        #expect(open.screenOpen)
        #expect(!closed.screenOpen)
        // Whole-state equality covers the field: identical beside the screen bit, different only in it.
        #expect(bitsBesideScreen(open) == bitsBesideScreen(closed))
        #expect(bits(open) != bits(closed))
        #expect(open.tickCount == closed.tickCount)
        #expect(open.playerShip == closed.playerShip)
        #expect(open.autopilot == closed.autopilot)
        #expect(open.plannedPath == closed.plannedPath)
    }

    @Test("Every other init leaves the screen closed (C20)")
    func defaultIsClosed() {
        #expect(!SimulationState().screenOpen)
        #expect(!SimulationState(tickCount: 7).screenOpen)
        #expect(!SimulationState(tickCount: 7, ship: Ship()).screenOpen)
    }

    // MARK: - closeScreen() (C18, FR-009)

    @Test("closeScreen() from open closes the screen and touches nothing else")
    func closeFromOpen() {
        var state = SimulationState(tickCount: 12, ship: Ship(), screenOpen: true)
        // A flying ship with a live order, so "touches nothing else" has something to touch.
        state.setOrder(to: Vector2(x: 400, y: -300))
        let before = bits(state)
        state.closeScreen()
        #expect(!state.screenOpen)
        let after = bits(state)
        // Exactly one bit changed: the screen-state bit, the last one.
        #expect(after.count == before.count)
        #expect(after.dropLast() == before.dropLast())
        #expect(after.last == 0)
        #expect(before.last == 1)
        // The ship, its order, its autopilot and its hold are untouched (FR-009).
        #expect(state.playerShip == SimulationState(tickCount: 12).playerShip)
        #expect(state.autopilot.phase != nil)
    }

    @Test("closeScreen() on a closed state changes nothing, bit for bit (idempotence)")
    func closeOnClosedIsIdentity() {
        var state = SimulationState(tickCount: 3, ship: Ship(), screenOpen: false)
        state.setOrder(to: Vector2(x: 100, y: 100))
        let before = bits(state)
        state.closeScreen()
        #expect(!state.screenOpen)
        #expect(bits(state) == before)
    }

    // MARK: - closeScreen()'s own boundaries (C18, FR-009)
    //
    // These pin the state-level transition `closeScreen()` itself, 025's bare screen-state close —
    // still the field's own idempotent rule, whatever calls it. Since 027's composed Leave (T015,
    // plan Complexity Tracking row 4) the frame loop's `screenLeaveRequested` drain no longer calls
    // it: the drain applies `undock()` — the composed leave→undock transition, whose state
    // postconditions (the placement beside the close) are pinned by LeaveUndockTransitionTests
    // beside 026's undock tests. What an applied leave does to the state is that suite's subject;
    // this one remains closeScreen()'s own guarantee. The hold is compared directly — `bits(_ ship:)`
    // predates the hold field (022) — and `CargoHold`'s `==` compares capacity, count and every slot.

    @Test("A leave applied to an open state changes only the screen bit; ship, order, autopilot and hold are untouched")
    func leaveAppliedToOpenState() {
        // A loaded hold and a live order, so "touches nothing else" has something to touch.
        var ship = Ship()
        #expect(ship.hold.add(5, of: 0, size: 1) == nil)
        #expect(ship.hold.add(2, of: 3, size: 1) == nil)
        var state = SimulationState(tickCount: 40, ship: ship, screenOpen: true)
        state.setOrder(to: Vector2(x: -250, y: 180))
        let holdBefore = state.playerShip.hold
        let before = bits(state)
        #expect(before.last == 1)
        state.closeScreen()
        let after = bits(state)
        #expect(!state.screenOpen)
        // The whole state's bits differ only in the screen-state bit, the last one.
        #expect(after.count == before.count)
        #expect(after.dropLast() == before.dropLast())
        #expect(after.last == 0)
        // The ship, its order, its autopilot and its hold are bit-identical (FR-009's "nothing else").
        #expect(state.playerShip.hold == holdBefore)
        #expect(state.playerShip.hold.used == 7)
        #expect(state.autopilot.phase != nil)
    }

    @Test("A leave applied to a closed state is bit-identical, hold included (idempotence at the boundary)")
    func leaveAppliedToClosedState() {
        var ship = Ship()
        #expect(ship.hold.add(3, of: 1, size: 1) == nil)
        var state = SimulationState(tickCount: 9, ship: ship, screenOpen: false)
        state.setOrder(to: Vector2(x: 500, y: 500))
        let before = bits(state)
        state.closeScreen()
        #expect(!state.screenOpen)
        #expect(bits(state) == before)
        #expect(state.playerShip.hold == ship.hold)
    }
}
