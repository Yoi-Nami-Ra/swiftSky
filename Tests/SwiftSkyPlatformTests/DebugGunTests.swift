#if SWIFTSKY_INSTRUMENTATION
import SwiftSkySimulation
import Testing

@testable import SwiftSkyPlatform

/// `--debug-gun` and its key (SKY-60).
@Suite("Debug gun")
struct DebugGunTests {
    @Test func launchArgument() {
        #expect(DebugGunOption(arguments: ["swiftSky", "--debug-gun"]).isOn)
        #expect(!DebugGunOption(arguments: ["swiftSky", "--debug-guns"]).isOn)
    }

    @Test("The key starts and stops the gun, which hits the target ahead")
    func toggling() {
        var state = SimulationState()
        DebugGunOption.addTarget(to: &state)
        let start = DebugGunLogLine(togglingGunOf: &state)
        #expect(start.accepted && start.isFiring && start.shots == 0)
        state = Simulation.advance(state, ticks: 120)
        #expect(state.projectiles.hitCount > 0)
        let stop = DebugGunLogLine(togglingGunOf: &state)
        #expect(stop.accepted && !stop.isFiring && stop.shots > 0 && stop.tickCount == 120)
    }
}
#endif
