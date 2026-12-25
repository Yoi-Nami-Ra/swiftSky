import Testing

@testable import SwiftSkySimulation

/// SKY-41 (031): the last tick's engine activity recorded on the state — both
/// advance entry points, no order, steady turn and spin-up (contract C1–C3).
@Suite("EngineActivity")
struct EngineActivityTests {
    @Test("Launch records nothing firing")
    func launchIsZero() {
        #expect(SimulationState().lastEngineActivity == .zero)
    }

    @Test("Explicit input records its thrust and the angular acceleration applied")
    func explicitInput() {
        let state = Simulation.advance(
            SimulationState(), ticks: 1, input: ControlInput(thrust: 0.5, turn: 1)
        )
        #expect(state.lastEngineActivity.thrust == 0.5)
        // From rest the rate moves by the full step: maxAngularAcceleration.
        #expect(abs(state.lastEngineActivity.angularAcceleration - 2 * Double.pi) < 1e-9)
    }

    @Test("Explicit clockwise turn records negative angular acceleration")
    func explicitClockwise() {
        let state = Simulation.advance(
            SimulationState(), ticks: 1, input: ControlInput(thrust: 0, turn: -1)
        )
        #expect(state.lastEngineActivity.thrust == 0)
        #expect(abs(state.lastEngineActivity.angularAcceleration + 2 * Double.pi) < 1e-9)
    }

    @Test("A steady turn records zero angular acceleration")
    func steadyTurn() {
        // Spin up to the top rate, then keep asking for it: nothing accelerates.
        var state = Simulation.advance(
            SimulationState(), ticks: 120, input: ControlInput(thrust: 0, turn: 1)
        )
        #expect(state.playerShip.angularVelocity == Double.pi)
        #expect(state.lastEngineActivity.angularAcceleration == 0)
        state = Simulation.advance(state, ticks: 1, input: ControlInput(thrust: 0, turn: 1))
        #expect(state.lastEngineActivity == .zero)
    }

    @Test("The tick that snaps onto the target rate records the smaller real acceleration")
    func snapOntoTarget() {
        // One tick short of the top rate the remaining delta is under a full step.
        let ship = Ship(
            position: .zero, velocity: .zero, heading: 0,
            angularVelocity: Double.pi - Double.pi / 120
        )
        let state = Simulation.advance(
            SimulationState(tickCount: 0, ship: ship), ticks: 1,
            input: ControlInput(thrust: 0, turn: 1)
        )
        let expected = (Double.pi / 120) / FixedTimestep.tickDuration
        #expect(abs(state.lastEngineActivity.angularAcceleration - expected) < 1e-9)
    }

    @Test("No order records zero, even while the neutral input spins the ship down")
    func noOrderIsZero() {
        let ship = Ship(position: .zero, velocity: .zero, heading: 0, angularVelocity: 1)
        let state = Simulation.advance(SimulationState(tickCount: 0, ship: ship), ticks: 1)
        #expect(state.playerShip.angularVelocity < 1)
        #expect(state.lastEngineActivity == .zero)
    }

    @Test("Autopilot burn records thrust and no angular acceleration")
    func autopilotBurn() {
        var state = SimulationState()
        #expect(state.setOrder(to: Vector2(x: 1000, y: 0)) == true)
        state = Simulation.advance(state, ticks: 1)
        #expect(state.lastEngineActivity.thrust > 0)
        #expect(state.lastEngineActivity.angularAcceleration == 0)
    }

    @Test("Autopilot turn records angular acceleration and no thrust")
    func autopilotTurn() {
        var state = SimulationState()
        #expect(state.setOrder(to: Vector2(x: -1000, y: 0)) == true)
        state = Simulation.advance(state, ticks: 1)
        #expect(state.lastEngineActivity.thrust == 0)
        #expect(state.lastEngineActivity.angularAcceleration != 0)
    }

    @Test("Docked ticks record zero on both entry points, clearing a burn")
    func dockedIsZero() {
        var state = Simulation.advance(
            SimulationState(), ticks: 1, input: ControlInput(thrust: 1, turn: 1)
        )
        #expect(state.lastEngineActivity != .zero)
        state.docked = DockTarget(
            bodyIndex: 0, centre: .zero, dockingRadius: 100
        )
        state = Simulation.advance(
            state, ticks: 1, input: ControlInput(thrust: 1, turn: 1)
        )
        #expect(state.lastEngineActivity == .zero)
        state = Simulation.advance(state, ticks: 1)
        #expect(state.lastEngineActivity == .zero)
    }

    @Test("Jump alignment records turn-only activity; transition ticks record zero")
    func jumpTransitionIsZero() throws {
        let galaxy = try GalaxyMap.load()
        let ship = Ship(
            position: Vector2(x: Jump.jumpRadius + 1, y: 0), velocity: .zero,
            heading: 0, angularVelocity: 0
        )
        var state = SimulationState(tickCount: 0, ship: ship)
        #expect(state.setJumpOrder(to: 1, galaxy: galaxy, reduceMotion: false) == nil)
        // Align tick by tick: the turn fires with no thrust until the transition.
        var sawAlignmentTurn = false
        var ticks = 0
        while !state.isJumpTransitioning, ticks < 1_200 {
            state = Simulation.advance(state, ticks: 1)
            if state.lastEngineActivity.angularAcceleration != 0 {
                #expect(state.lastEngineActivity.thrust == 0)
                sawAlignmentTurn = true
            }
            ticks += 1
        }
        #expect(state.isJumpTransitioning)
        #expect(sawAlignmentTurn)
        state = Simulation.advance(state, ticks: 1)
        #expect(state.isJumpTransitioning)
        #expect(state.lastEngineActivity == .zero)
    }

    @Test("A multi-tick advance records the final tick, and zero ticks leave it")
    func finalTickWins() {
        let state = Simulation.advance(
            SimulationState(), ticks: 120, input: ControlInput(thrust: 0.25, turn: 1)
        )
        #expect(state.lastEngineActivity.thrust == 0.25)
        #expect(state.lastEngineActivity.angularAcceleration == 0)
        let unchanged = Simulation.advance(state, ticks: 0)
        #expect(unchanged.lastEngineActivity == state.lastEngineActivity)
    }
}
