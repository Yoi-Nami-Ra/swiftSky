import Testing

@testable import SwiftSkyPlatform
import SwiftSkySimulation

/// Which state goes to which slot (032 FR-010, FR-011).
// On the main actor: a debug build keeps many 7 KB states in one frame, too many for a test
// thread's stack.
@MainActor
@Suite("Save triggers")
struct SaveTriggersTests {
    private let market: StationMarketData
    private let haven: StarSystem

    init() throws {
        haven = try GalaxyMap.load().systems[0].system
        market = try StationMarketData.load(
            stationIDs: haven.bodies.filter { $0.kind == .station }.map(\.id)
        )
    }

    /// A ship ordered to dock at Cradle from its centre: the next tick docks it.
    private func docking() -> SimulationState {
        let centre = Vector2(x: 400, y: 0)
        var state = SimulationState(
            tickCount: 0,
            ship: Ship(position: centre, velocity: .zero, heading: 0, angularVelocity: 0)
        )
        state.setOrder(to: centre, system: haven)
        return state
    }

    private func docked() -> SimulationState {
        var state = docking()
        state = Simulation.advance(state, ticks: 1)
        return state
    }

    @Test func launchNotesNothing() {
        var triggers = SaveTriggers(docked: true)
        triggers.advanced(to: docked())
        #expect(triggers.takePending() == nil)
    }

    @Test func flightNotesNothing() {
        var state = SimulationState()
        var triggers = SaveTriggers(docked: false)
        let before = state
        state.setOrder(to: Vector2(x: -500, y: 0))
        triggers.eventApplied(before: before, after: state)
        state = Simulation.advance(state, ticks: 10)
        triggers.advanced(to: state)
        #expect(triggers.takePending() == nil)
    }

    @Test func dockingGoesToBothSlotsOnce() {
        var triggers = SaveTriggers(docked: false)
        let state = docked()
        #expect(state.docked != nil)
        triggers.advanced(to: state)
        let pending = triggers.takePending()
        #expect(pending?.checkpoint == state)
        #expect(pending?.resume == state)
        triggers.advanced(to: state)
        #expect(triggers.takePending() == nil)
    }

    @Test func tradingNotesNothingAndLeaveKeepsTheTrades() {
        var state = docked()
        var triggers = SaveTriggers(docked: true)
        var before = state
        state.trade(.buy, commodity: 0, tons: 2, market: market, system: haven)
        #expect(state.credits < before.credits)
        triggers.eventApplied(before: before, after: state)
        #expect(triggers.takePending() == nil)

        before = state
        state.undock()
        triggers.eventApplied(before: before, after: state)
        let pending = triggers.takePending()
        #expect(pending?.checkpoint == before)
        #expect(pending?.checkpoint?.docked != nil)
        #expect(pending?.resume == state)
        #expect(pending?.resume?.docked == nil)
    }

    @Test func aNewOrderUndocks() {
        var state = docked()
        var triggers = SaveTriggers(docked: true)
        let before = state
        state.setOrder(to: Vector2(x: -500, y: 0))
        triggers.eventApplied(before: before, after: state)
        let pending = triggers.takePending()
        #expect(pending?.checkpoint == before)
        #expect(pending?.resume == state)
    }

    @Test func dockingAgainBeforeTheHandOffWins() {
        var triggers = SaveTriggers(docked: true)
        let before = docked()
        var state = before
        state.undock()
        triggers.eventApplied(before: before, after: state)
        let again = docked()
        triggers.advanced(to: again)
        let pending = triggers.takePending()
        #expect(pending?.checkpoint == again)
        #expect(pending?.resume == again)
    }
}
