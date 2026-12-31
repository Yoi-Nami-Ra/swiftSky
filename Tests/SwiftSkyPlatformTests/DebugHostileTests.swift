#if SWIFTSKY_INSTRUMENTATION
import SwiftSkySimulation
import Testing

@testable import SwiftSkyPlatform

/// `--debug-hostile` (SKY-63).
@Suite("Debug hostile")
struct DebugHostileTests {
    @Test func launchArgument() {
        #expect(DebugHostileOption(arguments: ["swiftSky", "--debug-hostile"]).isOn)
        #expect(!DebugHostileOption(arguments: ["swiftSky", "--debug-hostiles"]).isOn)
        #expect(DebugSaveOption(arguments: ["swiftSky", "--debug-hostile"]).disablesSave)
    }

    @Test("The spawned hostile approaches and attacks the ship")
    func spawn() {
        var state = SimulationState()
        DebugHostileOption.addHostile(to: &state)
        #expect(state.otherShips.count == 1)
        #expect(state.otherShips[0].isHostile)
        state = Simulation.advance(state, ticks: 600)
        #expect(state.hostileState(of: state.otherShips[0].id) == .attack)
        #expect(state.projectiles.hitCount > 0)
    }
}
#endif
