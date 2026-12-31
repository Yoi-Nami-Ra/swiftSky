#if SWIFTSKY_INSTRUMENTATION
import SwiftSkySimulation
import Testing

@testable import SwiftSkyPlatform

/// `--debug-shields=` and its two keys' actions (SKY-120).
@Suite("Debug shields")
struct DebugShieldsTests {
    @Test(arguments: [
        ([String](), nil),
        (["--debug-shields=continuous"], .continuous),
        (["--no-ship", "--debug-shields=reset"], .reset),
        (["--debug-shields=on-demand"], .onDemand),
        (["--debug-shields=other"], nil),
        (["--debug-shields"], nil),
    ] as [([String], ShieldClass?)])
    func launchArguments(arguments: [String], shieldClass: ShieldClass?) {
        #expect(DebugShieldsOption(arguments: ["swiftSky"] + arguments).shieldClass == shieldClass)
    }

    @Test("A hit and a regeneration go through the game's rules and report the ship after them")
    func actions() {
        var state = SimulationState(tickCount: 7, ship: Ship(shieldClass: .onDemand))
        #expect(DebugShieldAction.hit.apply(to: &state) == DebugShieldLogLine(
            action: .hit, rejection: nil, tickCount: 7, hull: 100, shields: 60, armour: 100, internalDamage: 0, cargo: 0,
            charge: 100
        ))
        #expect(DebugShieldAction.regenerate.apply(to: &state) == DebugShieldLogLine(
            action: .regenerate, rejection: nil, tickCount: 7, hull: 100, shields: 100, armour: 100, internalDamage: 0, cargo: 0,
            charge: 50
        ))
        #expect(DebugShieldAction.regenerate.apply(to: &state).rejection == .coolingDown)
    }
}
#endif
