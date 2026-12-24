import Foundation
import Testing

@testable import SwiftSkySimulation

/// Jumping between star systems (029, SKY-55): the jump-radius rule, the rejections,
/// alignment, the transition and the arrival position, both ways.
@Suite("Jump")
struct JumpTests {
    /// A state with the ship at rest at `position`, heading zero.
    private func state(at position: Vector2) -> SimulationState {
        SimulationState(
            tickCount: 0,
            ship: Ship(position: position, velocity: .zero, heading: 0, angularVelocity: 0)
        )
    }

    /// Just outside the jump radius on the +x axis.
    private var outside: Vector2 { Vector2(x: Jump.jumpRadius + 1, y: 0) }

    @Test func jumpRadiusRuleIsStrict() {
        #expect(!Jump.isOutsideJumpRadius(.zero))
        #expect(!Jump.isOutsideJumpRadius(Vector2(x: Jump.jumpRadius, y: 0)))
        #expect(!Jump.isOutsideJumpRadius(Vector2(x: 0, y: -Jump.jumpRadius)))
        #expect(Jump.isOutsideJumpRadius(outside))
        #expect(Jump.isOutsideJumpRadius(Vector2(x: -Jump.jumpRadius - 1, y: 0)))
    }

    @Test func arrivalIsOnTheEdgeFacingTheOrigin() {
        // Haven (0,0) → Vesper (120,40): arrival opposite the travel direction,
        // at exactly the jump radius, heading back along the travel direction.
        let arrival = Jump.arrivalPosition(
            originMap: Vector2(x: 0, y: 0), destinationMap: Vector2(x: 120, y: 40)
        )
        let distance = (arrival.x * arrival.x + arrival.y * arrival.y).squareRoot()
        #expect(abs(distance - Jump.jumpRadius) < 0.001)
        #expect(arrival.x < 0 && arrival.y < 0)
        // The return arrival mirrors it.
        let back = Jump.arrivalPosition(
            originMap: Vector2(x: 120, y: 40), destinationMap: Vector2(x: 0, y: 0)
        )
        #expect(abs(back.x + arrival.x) < 0.001)
        #expect(abs(back.y + arrival.y) < 0.001)
    }

    @Test func rejectionsChangeNothing() throws {
        let galaxy = try GalaxyMap.load()
        var inside = state(at: .zero)
        #expect(inside.setJumpOrder(to: 1, galaxy: galaxy, reduceMotion: false) == .insideJumpRadius)
        #expect(inside.jump == nil && inside.currentSystemIndex == 0)

        var outsideState = state(at: outside)
        // Anvil (3) is not a neighbour of Haven (0); neither is Haven itself.
        #expect(outsideState.setJumpOrder(to: 3, galaxy: galaxy, reduceMotion: false) == .notNeighbour)
        #expect(outsideState.setJumpOrder(to: 0, galaxy: galaxy, reduceMotion: false) == .notNeighbour)
        #expect(outsideState.setJumpOrder(to: 99, galaxy: galaxy, reduceMotion: false) == .notNeighbour)
        #expect(outsideState.jump == nil)

        #expect(outsideState.setJumpOrder(to: 1, galaxy: galaxy, reduceMotion: false) == nil)
        #expect(outsideState.setJumpOrder(to: 2, galaxy: galaxy, reduceMotion: false) == .alreadyJumping)
    }

    @Test func dockedShipCannotJump() throws {
        let galaxy = try GalaxyMap.load()
        var docked = state(at: outside)
        docked.docked = DockTarget(bodyIndex: 3, centre: Vector2(x: 400, y: 0), dockingRadius: 100)
        #expect(docked.setJumpOrder(to: 1, galaxy: galaxy, reduceMotion: false) == .docked)
        #expect(docked.jump == nil)
    }

    @Test func jumpBothWaysArrivesAtTheEdge() throws {
        let galaxy = try GalaxyMap.load()
        var state = state(at: outside)
        #expect(state.setJumpOrder(to: 1, galaxy: galaxy, reduceMotion: false) == nil)
        state = Simulation.advance(state, ticks: 1_200)
        #expect(state.jump == nil)
        #expect(state.currentSystemIndex == 1)
        let expected = Jump.arrivalPosition(
            originMap: galaxy.systems[0].mapPosition,
            destinationMap: galaxy.systems[1].mapPosition
        )
        #expect(abs(state.playerShip.position.x - expected.x) < 0.001)
        #expect(abs(state.playerShip.position.y - expected.y) < 0.001)
        #expect(state.playerShip.velocity == .zero)
        #expect(abs(state.playerShip.heading - Jump.travelHeading(
            from: galaxy.systems[0].mapPosition, to: galaxy.systems[1].mapPosition
        )) < 0.001)

        // Arrival is exactly on the radius: jumping straight back is refused
        // until the ship flies out again.
        #expect(state.setJumpOrder(to: 0, galaxy: galaxy, reduceMotion: false) == .insideJumpRadius)
        state.playerShip.position = Vector2(x: state.playerShip.position.x * 1.01, y: state.playerShip.position.y * 1.01)
        #expect(state.setJumpOrder(to: 0, galaxy: galaxy, reduceMotion: false) == nil)
        state = Simulation.advance(state, ticks: 1_200)
        #expect(state.currentSystemIndex == 0)
        #expect(state.jump == nil)
    }

    @Test func driftingInsideCancelsAlignment() throws {
        let galaxy = try GalaxyMap.load()
        var state = SimulationState(
            tickCount: 0,
            ship: Ship(
                position: outside, velocity: Vector2(x: -600, y: 0),
                heading: .pi, angularVelocity: 0
            )
        )
        #expect(state.setJumpOrder(to: 1, galaxy: galaxy, reduceMotion: false) == nil)
        state = Simulation.advance(state, ticks: 60)
        #expect(state.jump == nil)
        #expect(state.currentSystemIndex == 0)
    }

    @Test func moveOrderCancelsAligningJump() throws {
        let galaxy = try GalaxyMap.load()
        var state = state(at: outside)
        #expect(state.setJumpOrder(to: 1, galaxy: galaxy, reduceMotion: false) == nil)
        let accepted = state.setOrder(to: .zero)
        #expect(accepted)
        #expect(state.jump == nil)
        #expect(state.autopilot.order != nil)
    }

    @Test func moveOrdersAreIgnoredWhileTransitioning() throws {
        let galaxy = try GalaxyMap.load()
        // Already aligned with Vesper's direction: one tick starts the transition.
        let heading = Jump.travelHeading(
            from: galaxy.systems[0].mapPosition, to: galaxy.systems[1].mapPosition
        )
        var state = SimulationState(
            tickCount: 0,
            ship: Ship(position: outside, velocity: .zero, heading: heading, angularVelocity: 0)
        )
        #expect(state.setJumpOrder(to: 1, galaxy: galaxy, reduceMotion: false) == nil)
        state.advanceJump()
        #expect(state.isJumpTransitioning)
        let before = state.jump

        let accepted = state.setOrder(to: .zero)
        #expect(!accepted)
        let order = state.setOrder(to: .zero, system: nil)
        #expect(order == nil)

        #expect(state.jump == before)
        #expect(state.autopilot.order == nil)
    }

    @Test func reduceMotionShortensTheTransition() throws {
        let galaxy = try GalaxyMap.load()
        // Already aligned with Vesper's direction: one tick starts the transition.
        let heading = Jump.travelHeading(
            from: galaxy.systems[0].mapPosition, to: galaxy.systems[1].mapPosition
        )
        var state = SimulationState(
            tickCount: 0,
            ship: Ship(position: outside, velocity: .zero, heading: heading, angularVelocity: 0)
        )
        #expect(state.setJumpOrder(to: 1, galaxy: galaxy, reduceMotion: true) == nil)
        state = Simulation.advance(state, ticks: 1)
        #expect(state.jump?.phase == .transitioning(
            ticksRemaining: Jump.reduceMotionTransitionTicks,
            totalTicks: Jump.reduceMotionTransitionTicks
        ))
        state = Simulation.advance(state, ticks: Jump.reduceMotionTransitionTicks)
        #expect(state.currentSystemIndex == 1)
        #expect(state.jump == nil)
    }
}
