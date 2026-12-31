// DebugShields.swift — trying the shield classes by hand (SKY-120), while no hostile deals damage (SKY-63) and
// no player control regenerates shields. Debug and instrumented Release builds only: plain Release has
// neither the argument, the keys nor the log lines.

#if SWIFTSKY_INSTRUMENTATION
import SwiftSkySimulation

/// `--debug-shields=continuous|reset|on-demand`: a new game whose ship has that shield class, with the
/// `KeyBindings` debug keys turned on. An unknown class is ignored. Implies `--no-save`, so neither the
/// class nor the damage reaches a real save.
struct DebugShieldsOption: Equatable {
    static let argumentPrefix = "--debug-shields="

    var shieldClass: ShieldClass?

    init(arguments: [String]) {
        shieldClass = arguments.first { $0.hasPrefix(Self.argumentPrefix) }
            .flatMap { ShieldClass(rawValue: String($0.dropFirst(Self.argumentPrefix.count))) }
    }
}

/// What a debug key does to the shields.
public enum DebugShieldAction: Sendable, Equatable {
    case hit
    case regenerate

    static let hitDamage: Double = 40

    /// Applies the action through the transitions the game itself will use.
    func apply(to state: inout SimulationState) -> DebugShieldLogLine {
        var rejection: ShieldRegenerationRejection?
        switch self {
        case .hit: state.damage(Self.hitDamage)
        case .regenerate: rejection = state.regenerateShields()
        }
        let ship = state.playerShip
        return DebugShieldLogLine(
            action: self,
            rejection: rejection,
            tickCount: state.tickCount,
            hull: ship.health.hull,
            shields: ship.health.shields,
            armour: ship.armour.current,
            internalDamage: ship.internalDamage.total,
            cargo: ship.hold.used,
            charge: ship.energy.charge
        )
    }
}

/// One applied action and the ship right after it: noted in the drain, written after the counted stretch
/// like `OrderLogLine`.
struct DebugShieldLogLine: Equatable {
    let action: DebugShieldAction
    let rejection: ShieldRegenerationRejection?
    let tickCount: UInt64
    let hull: Double
    let shields: Double
    let armour: Double
    let internalDamage: Double
    let cargo: Int
    let charge: Double
}
#endif
