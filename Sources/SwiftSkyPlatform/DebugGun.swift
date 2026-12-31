// DebugGun.swift — trying the gun by hand (SKY-60), while no player control fires it
// (SKY-61). Debug and instrumented Release builds only: plain Release has neither the
// argument, the key nor the log lines.

#if SWIFTSKY_INSTRUMENTATION
import SwiftSkySimulation

/// `--debug-gun`: a new game with a second ship at rest straight ahead — drawn since SKY-63,
/// like every other ship — and the `KeyBindings` debug key that starts and stops the gun.
/// Implies `--no-save`. `--debug-gun=rapid` does the
/// same with `rapidGun`.
struct DebugGunOption: Equatable {
    static let argument = "--debug-gun"

    /// Within the gun's 900 units, and near enough to see the hits on an upright iPhone.
    static let targetDistance: Double = 190

    /// Fills the space up to the target with more than 200 slow, weak shots and hits it on every tick: 1,000
    /// hits on the shields, then armour hits and more and more penetrations. For measuring a frame that draws that many (SKY-62).
    static let rapidGun = Weapon(
        fireIntervalTicks: 1, projectileSpeed: 40, lifetimeTicks: 240, damage: 0.1,
        damageType: .kinetic, energyCost: 0
    )

    var isOn: Bool
    var weapon = Weapon.lightCannon

    init(arguments: [String]) {
        let isRapid = arguments.contains(Self.argument + "=rapid")
        isOn = isRapid || arguments.contains(Self.argument)
        if isRapid { weapon = Self.rapidGun }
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
