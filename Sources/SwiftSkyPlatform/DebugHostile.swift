// DebugHostile.swift — meeting the hostile by hand (SKY-63), while no encounter or
// mission spawns one in normal play (SKY-65). Debug and instrumented Release builds only:
// plain Release has neither the argument nor the spawn.

#if SWIFTSKY_INSTRUMENTATION
import SwiftSkySimulation

/// `--debug-hostile`: a new game with a hostile lone raider ahead of the ship, inside its
/// detection range and outside its firing distance, so it approaches and attacks. Implies
/// `--no-save`.
struct DebugHostileOption: Equatable {
    static let argument = "--debug-hostile"

    /// Within `HostilePilot.detectionRange`, beyond `HostilePilot.firingDistance`, and
    /// near enough to watch the approach on an upright iPhone.
    static let spawnDistance: Double = 900

    var isOn: Bool

    init(arguments: [String]) {
        isOn = arguments.contains(Self.argument)
    }

    static func addHostile(to state: inout SimulationState) {
        state.spawnHostile(at: Vector2(x: spawnDistance, y: 0))
    }
}
#endif
