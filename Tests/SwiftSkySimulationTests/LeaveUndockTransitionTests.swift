import Foundation
import Testing

@testable import SwiftSkySimulation

/// The composed leave→undock transition (027 US2, FR-005, contracts/intents-and-verification.md
/// L2–L3, research R5, quickstart check 4): what an applied Leave intent does to the state, beside
/// specs/026's own undock tests. The frame loop's `screenLeaveRequested` drain applies the same
/// undock operation a new order triggers — `SimulationState.undock()` (026 FR-004/FR-009, T015) —
/// replacing 025's bare screen-state close, so these tests call exactly what the drain calls and pin
/// specs/026 FR-009's postconditions at their bounds: the ray placement at radius + 1, exact rest,
/// the heading unchanged, the docked state cleared, no order created — and the screen state closed,
/// which *is* the cleared docked state (026 Key Entities: the channel publishes `docked != nil` as
/// the screen's open flag, so a leave that undocks closes the screen through the publish alone).
///
/// The boundaries the contract names are all here: docked at an ordinary position, the docked-at-
/// centre degenerate ray (026 FR-009's own rule), the double press — the second leave applied to
/// the already-undocked state is 026's not-docked no-op, bit-for-bit — and the racing press, a
/// leave applied while flying. Every whole-state comparison is bit-for-bit through `StateBits`.
@Suite("Leave undock transition")
struct LeaveUndockTransitionTests {
    /// The body the tests dock at: a station-shaped target with a radius of 100, like 026's suite's
    /// Cradle. The placement rules are the state's, whatever body the docked fact names.
    private let cradle = DockTarget(bodyIndex: 3, centre: Vector2(x: 400, y: 0), dockingRadius: 100)

    private func distance(_ a: Vector2, _ b: Vector2) -> Double {
        let dx = a.x - b.x
        let dy = a.y - b.y
        return (dx * dx + dy * dy).squareRoot()
    }

    /// A state docked at `cradle` with the ship as the test places it — the logic layer's docked
    /// fact recorded directly, the placement rules being the state's whatever got it there (026's
    /// own suite's precedent). A real docked ship is at exact rest with no order; the tests keep
    /// that invariant except where they pin that undock zeroes a non-rest state regardless.
    private func dockedState(_ ship: Ship, tickCount: UInt64 = 0) -> SimulationState {
        var state = SimulationState(tickCount: tickCount, ship: ship)
        state.docked = cradle
        return state
    }

    /// What the frame loop's `screenLeaveRequested` drain applies (T015): the same undock operation
    /// a new order triggers, and nothing else. The drain lives in the platform layer, where
    /// `SurfaceEvent` rides; this is its state effect, applied here exactly as the drain applies it.
    private func appliedLeave(_ state: SimulationState) -> SimulationState {
        var applied = state
        applied.undock()
        return applied
    }

    // MARK: - L2: leave applied while docked is 026 FR-009's undock, and it closes the screen

    @Test("A leave applied while docked places the ship on the docked ray at exactly radius + 1, at exact rest, heading unchanged, no order created — and the screen state is closed", arguments: [
        (Vector2(x: 450, y: 0), Vector2(x: 501, y: 0)),
        (Vector2(x: 330, y: 0), Vector2(x: 299, y: 0)),
        (Vector2(x: 400, y: 60), Vector2(x: 400, y: 101)),
        (Vector2(x: 400, y: -60), Vector2(x: 400, y: -101)),
    ])
    func leaveUndocksOnTheRay(dockedPosition: Vector2, placement: Vector2) {
        // The docked invariant is exact rest with no order (026 FR-007), so the docked ship starts
        // as a real one: at rest, heading 0.7. The transition's own zeros are then pinned exactly —
        // and the not-docked no-op below pins that a non-rest state is untouched, never half-zeroed.
        let ship = Ship(position: dockedPosition, velocity: .zero, heading: 0.7, angularVelocity: 0)
        let state = dockedState(ship, tickCount: 21)
        let applied = appliedLeave(state)

        // Specs/026 FR-009's postconditions, exactly:
        #expect(bits(applied.playerShip.position) == bits(placement))
        #expect(bits(applied.playerShip.velocity) == bits(Vector2.zero))
        #expect(applied.playerShip.angularVelocity.bitPattern == 0.0.bitPattern)
        #expect(applied.playerShip.heading.bitPattern == 0.7.bitPattern)
        // No order is created and nothing else changes (L2): the tick count included.
        #expect(applied.autopilot.order == nil)
        #expect(applied.autopilot.phase == nil)
        #expect(applied.plannedPath == .empty)
        #expect(applied.tickCount == 21)

        // The screen state is closed — the docked state *is* the screen state (026 Key Entities):
        // the channel publishes `docked != nil` as the screen's open flag (027 S1–S2), so the
        // cleared docked fact is the closed screen, and the publish of this state is the only
        // thing that ever closes it (027 FR-002, FR-005).
        #expect(applied.docked == nil)
    }

    @Test("Off the axes the leave's placement still follows the docked ray to radius + 1 (FR-009)")
    func leaveUndocksOffAxis() {
        // A 3-4-5 docked position — 30 right, 40 up of the centre, length exactly 50. The rule
        // divides by that length, which no double holds exactly off the axes, so the honest pin is
        // the rule's own arithmetic error bound (026's suite's precedent): on the ray, at 101
        // within a few ulps.
        let state = dockedState(Ship(position: Vector2(x: 430, y: 40), velocity: .zero, heading: 0, angularVelocity: 0))
        let applied = appliedLeave(state)
        let ray = Vector2(x: 30, y: 40)
        let offset = Vector2(x: applied.playerShip.position.x - cradle.centre.x, y: applied.playerShip.position.y - cradle.centre.y)
        let cross = offset.x * ray.y - offset.y * ray.x
        #expect(abs(cross) < 1e-12)
        #expect(offset.x * ray.x + offset.y * ray.y > 0)
        #expect(abs(distance(applied.playerShip.position, cradle.centre) - (cradle.dockingRadius + Docking.undockMargin)) < 1e-12)
        #expect(applied.docked == nil)
        #expect(bits(applied.playerShip.velocity) == bits(Vector2.zero))
        #expect(applied.playerShip.heading.bitPattern == 0.0.bitPattern)
    }

    @Test("A leave applied while docked exactly at the body's centre undocks along the ship's heading — the degenerate ray (FR-009)")
    func leaveUndocksFromTheCentreAlongTheHeading() {
        // Heading zero is +x (004 FR-004): the ray is axial, the placement exact.
        let aheading = appliedLeave(
            dockedState(Ship(position: cradle.centre, velocity: .zero, heading: 0, angularVelocity: 0))
        )
        #expect(bits(aheading.playerShip.position) == bits(Vector2(x: 501, y: 0)))
        #expect(aheading.playerShip.heading.bitPattern == 0.0.bitPattern)
        #expect(aheading.docked == nil)

        // Any other heading: the ray is the heading's own direction, the contract's formula
        // verbatim — and the heading survives the transition untouched.
        let heading = 1.23
        let angled = appliedLeave(
            dockedState(Ship(position: cradle.centre, velocity: .zero, heading: heading, angularVelocity: 0))
        )
        let expected = Vector2(
            x: cradle.centre.x + cos(heading) * (cradle.dockingRadius + Docking.undockMargin),
            y: cradle.centre.y + sin(heading) * (cradle.dockingRadius + Docking.undockMargin)
        )
        #expect(bits(angled.playerShip.position) == bits(expected))
        #expect(angled.playerShip.heading.bitPattern == heading.bitPattern)
        #expect(angled.docked == nil)
    }

    // MARK: - L3: leave applied while not docked changes nothing

    @Test("A leave applied while not docked changes nothing, bit for bit (026's no-op, L3)")
    func leaveWhileFlyingIsANoOp() {
        // Three undocked states, nothing alike: at rest at launch, mid-flight under a plain order,
        // and mid-flight under a dock order not yet docked. None changes by a single bit — the
        // racing press is inert (FR-005, FR-008's idempotence).
        var states: [SimulationState] = [SimulationState(tickCount: 3)]

        var flying = SimulationState(
            tickCount: 9,
            ship: Ship(
                position: Vector2(x: -80, y: 40),
                velocity: Vector2(x: 60, y: -5),
                heading: 2.2,
                angularVelocity: 0.4
            )
        )
        let flyingAccepted = flying.setOrder(to: Vector2(x: 300, y: 200))
        #expect(flyingAccepted)
        states.append(Simulation.advance(flying, ticks: 10))

        var docking = SimulationState(tickCount: 9, ship: flying.playerShip)
        _ = docking.setOrder(to: cradle.centre)
        let midDockFlight = Simulation.advance(docking, ticks: 10)
        #expect(midDockFlight.docked == nil)
        states.append(midDockFlight)

        for state in states {
            #expect(bits(appliedLeave(state)) == bits(state))
        }
    }

    @Test("Leave pressed twice: the first applies the undock, the second is bit-for-bit inert (C8, L3)")
    func doublePressIsOneUndock() {
        // Docked at (450, 0), heading 0.7, tick 12. The first apply is the composed transition; the
        // second — the press that raced its own publish — applies to the already-undocked state and
        // is 026 FR-009's not-docked no-op: one undock per docking, bit for bit.
        let state = dockedState(
            Ship(position: Vector2(x: 450, y: 0), velocity: .zero, heading: 0.7, angularVelocity: 0),
            tickCount: 12
        )
        let first = appliedLeave(state)
        #expect(first.docked == nil)
        #expect(bits(first.playerShip.position) == bits(Vector2(x: 501, y: 0)))
        #expect(bits(first.playerShip.velocity) == bits(Vector2.zero))
        #expect(first.playerShip.heading.bitPattern == 0.7.bitPattern)
        #expect(first.autopilot.order == nil)
        #expect(first.plannedPath == .empty)

        let second = appliedLeave(first)
        #expect(bits(second) == bits(first))
        #expect(second.docked == nil)
    }

    // MARK: - L4: the rule is the state, not the button

    @Test("The screen state after a leave is the state a publish reads as closed: docked == nil is the closed screen (FR-002)")
    func undockedStateIsTheClosedScreen() {
        // L4's premise: whatever closed the docked fact — a leave, or an order's undock — the
        // state the channel reads is the same. An order while docked undocks first (026 FR-004),
        // and its state agrees with the leave's in the one fact the screen reads: no docked body.
        let docked = dockedState(
            Ship(position: Vector2(x: 450, y: 0), velocity: .zero, heading: 0.7, angularVelocity: 0),
            tickCount: 12
        )
        var byOrder = docked
        let accepted = byOrder.setOrder(to: Vector2(x: -250, y: 180))
        #expect(accepted)
        let byLeave = appliedLeave(docked)

        #expect(byOrder.docked == nil)
        #expect(byLeave.docked == nil)
        // Both closed the screen the same way — through the state the publish carries — while the
        // order's state alone flies one (the leave creates no order, L2).
        #expect(byOrder.autopilot.order != nil)
        #expect(byLeave.autopilot.order == nil)
    }
}
