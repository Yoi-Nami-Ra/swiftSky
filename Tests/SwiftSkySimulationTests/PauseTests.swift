import Foundation
import Testing

@testable import SwiftSkySimulation

/// The active pause (033, SKY-94, SC-001): no tick while paused, orders flown on resume, refused while
/// docked, and unpaused in a new or loaded game.
@Suite("Pause")
struct PauseTests {
    private let galaxy: GalaxyMap

    init() throws {
        galaxy = try GalaxyMap.load()
    }

    /// A moving, turning ship with damaged shields at `position`, so that any tick would change its bits.
    private func flying(at position: Vector2 = Vector2(x: 120, y: 40)) -> SimulationState {
        var state = SimulationState(
            tickCount: 100,
            ship: Ship(position: position, velocity: Vector2(x: 3, y: -2), heading: 0.5, angularVelocity: 0.25)
        )
        state.damage(30)
        return state
    }

    /// Advances a paused state through both overloads and expects nothing to change.
    private func expectHeld(_ state: SimulationState) {
        let marker = ShipPose(Ship(position: Vector2(x: -7, y: 9), velocity: .zero, heading: 1, angularVelocity: 0))
        var pose = marker
        let flown = Simulation.advance(state, ticks: 600, previousPose: &pose)
        #expect(bits(flown) == bits(state))
        #expect(pose == marker)
        let input = ControlInput(thrust: 1, turn: 1)
        let driven = Simulation.advance(state, ticks: 600, input: input, previousPose: &pose)
        #expect(bits(driven) == bits(state))
        #expect(pose == marker)
        #expect(bits(Simulation.advance(state, ticks: 600)) == bits(state))
        #expect(bits(Simulation.advance(state, ticks: 600, input: input)) == bits(state))
    }

    @Test func toggleSetsAndClearsTheFlag() {
        var state = flying()
        #expect(!state.paused)
        state.togglePause()
        #expect(state.paused)
        state.togglePause()
        #expect(state == flying())
    }

    @Test func noTickRunsWhilePaused() {
        var state = flying()
        state.togglePause()
        expectHeld(state)
    }

    @Test func aJumpHoldsWhilePaused() {
        // Aligning, then transitioning: both wait.
        var state = SimulationState(
            tickCount: 0,
            ship: Ship(position: Vector2(x: Jump.jumpRadius + 1, y: 0), velocity: .zero, heading: 0, angularVelocity: 0)
        )
        #expect(state.setJumpOrder(to: 1, galaxy: galaxy, reduceMotion: false) == nil)
        state.togglePause()
        expectHeld(state)
        state.togglePause()
        while !state.isJumpTransitioning { state = Simulation.advance(state, ticks: 1) }
        state.togglePause()
        expectHeld(state)
    }

    @Test func anOrderGivenWhilePausedIsFlownOnResume() {
        var state = flying()
        var unpaused = state
        state.togglePause()
        let accepted = state.setOrder(to: Vector2(x: 800, y: 300))
        #expect(accepted)
        unpaused.setOrder(to: Vector2(x: 800, y: 300))
        expectHeld(state)
        state.togglePause()
        #expect(bits(Simulation.advance(state, ticks: 120)) == bits(Simulation.advance(unpaused, ticks: 120)))
    }

    @Test func aDockOrderAtTheShipsOwnDockDocksOnResume() throws {
        let haven = galaxy.systems[0].system
        let cradle = try #require(haven.bodies.first { $0.name == "Cradle" })
        let centre = try #require(Docking.dockTarget(under: Vector2(x: 400, y: 0), in: haven)).centre
        var state = SimulationState(
            tickCount: 0,
            ship: Ship(position: centre, velocity: .zero, heading: 0, angularVelocity: 0)
        )
        state.togglePause()
        let order = state.setOrder(to: centre, system: haven)
        #expect(order?.dockTarget?.dockingRadius == cradle.dockingRadius)
        expectHeld(state)
        state.togglePause()
        state = Simulation.advance(state, ticks: 1)
        #expect(state.docked != nil)
    }

    @Test func refusedWhileDocked() {
        var state = flying()
        state.docked = DockTarget(bodyIndex: 3, centre: Vector2(x: 400, y: 0), dockingRadius: 100)
        let before = state
        state.togglePause()
        #expect(bits(state) == bits(before))
        #expect(!state.paused)
    }

    @Test func aNewAndALoadedGameAreUnpaused() throws {
        #expect(!SimulationState().paused)
        let commodities = try CommodityList.load()
        var state = flying()
        state.togglePause()
        let data = try SavedGame(state, galaxy: galaxy, commodities: commodities).encoded()
        let loaded = try SavedGame.decode(data).state(galaxy: galaxy, commodities: commodities)
        #expect(!loaded.paused)
    }
}
