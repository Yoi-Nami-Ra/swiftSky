// Booster.swift — battery-powered boost (SKY-126): extra thrust for the autopilot's burn, paid for tick by
// tick from the battery.

/// Why a boost was refused or stopped. A refusal changes nothing in flight.
public enum BoostRejection: Sendable, Equatable {
    case docked
    /// A jump is aligning or under way: it burns nothing.
    case jumping
    case destroyed
    /// There is no order, or it has arrived: nothing to burn for.
    case noOrder
    /// The battery refused the draw.
    case energy(EnergyRejection)
}

/// What a boost control shows.
public enum BoostStatus: Sendable, Equatable {
    /// Boost cannot be started: no order being flown, docked, jumping or destroyed.
    case unavailable
    case ready
    case on
    /// The battery stopped or refused the boost. It stays off until the player starts it again.
    case depleted
}

/// The ship's booster (SKY-126): on or off, and why the battery last stopped it. Not saved.
///
/// It multiplies the thrust of a burn and never touches the autopilot's braking profile, which stays
/// planned with normal thrust, so a boosted ship can always still stop at its destination.
public struct Booster: Sendable, Equatable {
    /// A boosted burn's most thrust, as a multiple of `ShipLimits.maxThrustAcceleration`. Placeholders,
    /// both values, written only here.
    public static let thrustMultiplier = 2.0

    /// Battery energy drawn per second of boosted burn.
    public static let drawPerSecond = 30.0

    static let drawPerTick = drawPerSecond * FixedTimestep.tickDuration

    static let off = Booster()

    public internal(set) var isOn = false

    /// The battery's refusal that stopped or prevented the last boost; `nil` once the player starts or
    /// stops it, or the order ends.
    public internal(set) var rejection: EnergyRejection?

    /// This tick's thrust multiplier. `demand` is the thrust the autopilot's burn could use, as a multiple
    /// of the normal limit. Only a burn that wants more than normal thrust fires the booster and draws, so
    /// turning, coasting and braking cost nothing. A refused draw turns the booster off.
    mutating func fire(demand: Double, energy: inout ShipEnergy) -> Double {
        guard isOn, demand > 1 else { return 1 }
        if let refusal = energy.draw(Self.drawPerTick) {
            isOn = false
            rejection = refusal
            return 1
        }
        return min(demand, Self.thrustMultiplier)
    }
}

extension SimulationState {
    /// Starts or stops boosting and predicts the order's path again. Accepted while paused, like an order,
    /// and then drawn for only once the game resumes. A new order keeps a running boost.
    ///
    /// - Returns: the rejection, or `nil` when the boost was started or stopped.
    @discardableResult
    public mutating func toggleBoost() -> BoostRejection? {
        if booster.isOn {
            booster = .off
        } else {
            if let refusal = boostUnavailable { return refusal }
            // The first tick's draw, tried on a copy.
            var energy = playerShip.energy
            if let refusal = energy.draw(Booster.drawPerTick) {
                booster.rejection = refusal
                return .energy(refusal)
            }
            booster = Booster(isOn: true)
        }
        predictPath(atTick: tickCount)
        return nil
    }

    public var boostStatus: BoostStatus {
        if booster.isOn { return .on }
        if boostUnavailable != nil { return .unavailable }
        return booster.rejection == nil ? .ready : .depleted
    }

    /// Why no boost can start now, the battery apart.
    private var boostUnavailable: BoostRejection? {
        if docked != nil { return .docked }
        if jump != nil { return .jumping }
        if playerShip.health.isDestroyed { return .destroyed }
        if autopilot.order == nil || autopilot.phase == .arrived { return .noOrder }
        return nil
    }

    /// The current order's path from the ship as it is at `tick`, or empty without an order.
    mutating func predictPath(atTick tick: UInt64) {
        plannedPath = PlannedPath(
            predictingFrom: playerShip, autopilot: autopilot, booster: booster, tickCount: tick
        )
    }
}
