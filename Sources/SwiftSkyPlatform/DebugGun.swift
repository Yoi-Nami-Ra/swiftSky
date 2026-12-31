// DebugGun.swift — trying the gun by hand (SKY-60), while no player control fires it (SKY-61) and nothing
// draws shots (SKY-62). Debug and instrumented Release builds only: plain Release has neither the
// argument, the key nor the log lines.

#if SWIFTSKY_INSTRUMENTATION
import SwiftSkySimulation

/// `--debug-gun`: a new game with a second ship at rest straight ahead, which nothing draws, and the
/// `KeyBindings` debug key that starts and stops the gun. Implies `--no-save`.
struct DebugGunOption: Equatable {
    static let argument = "--debug-gun"

    /// Within the gun's 900 units.
    static let targetDistance: Double = 600

    var isOn: Bool

    init(arguments: [String]) {
        isOn = arguments.contains(Self.argument)
    }

    static func addTarget(to state: inout SimulationState) {
        state.insertShip(Ship(
            position: Vector2(x: targetDistance, y: 0), velocity: .zero, heading: 0, angularVelocity: 0
        ))
    }
}

/// One press of the debug key and the gun right after it: noted in the drain, written after the counted
/// stretch like `OrderLogLine`.
struct DebugGunLogLine: Equatable {
    let accepted: Bool
    let isFiring: Bool
    let shots: Int
    let charge: Double
    let tickCount: UInt64

    /// Starts the gun, or stops it when it fires, through the game's own transition.
    init(togglingGunOf state: inout SimulationState) {
        accepted = state.setFiring(!state.playerShip.gun.isFiring)
        isFiring = state.playerShip.gun.isFiring
        shots = state.projectiles.count
        charge = state.playerShip.energy.charge
        tickCount = state.tickCount
    }
}
#endif
