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
        let rapid = DebugGunOption(arguments: ["swiftSky", "--debug-gun=rapid"])
        #expect(rapid.isOn && rapid.weapon == DebugGunOption.rapidGun)
    }

    @Test("The rapid gun keeps more than 200 shots in flight while it hits the target")
    func rapid() {
        var state = SimulationState(tickCount: 0, ship: Ship(weapon: DebugGunOption.rapidGun))
        DebugGunOption.addTarget(to: &state)
        state.setFiring(true)
        state = Simulation.advance(state, ticks: 600)
        #expect(state.projectiles.count > 200)
        #expect(state.projectiles.hitCount > 300)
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
