/// A ship's hull and shield points (SKY-59): shields absorb damage first and come back by the rules of
/// their `ShieldClass` (SKY-120), the hull takes what gets past the armour (SKY-121) and never recovers. A hull at zero is a destroyed ship; what happens
/// then is SKY-64's.
public struct ShipHealth: Sendable, Equatable {
    /// The starting ship's full hull and full shields, in points, from her
    /// data (SKY-122).
    public static let defaultHull: Double = StartingShip.lisiaLapa.maxHull
    public static let defaultShields: Double = StartingShip.lisiaLapa.maxShields

    /// How long after the last damage the continuous class's shields start to recharge: 3 s.
    public static let rechargeDelayTicks = 3 * FixedTimestep.tickRate

    /// Shield points regained per second once recharging.
    public static let rechargePerSecond: Double = 10

    /// The launch ship: undamaged.
    public static let launch = ShipHealth()

    public let maxHull: Double
    public let maxShields: Double
    public private(set) var hull: Double
    public private(set) var shields: Double

    /// The fitted generator's class (SKY-120).
    public let shieldClass: ShieldClass

    /// Ticks still to pass before continuous shields recharge again.
    public private(set) var rechargeDelayRemaining: Int

    /// Ticks until the shields come online after undocking (SKY-120). Until then they keep their points
    /// but absorb nothing, and the generator stands still: nothing recharges and no other timer runs.
    public private(set) var shieldsOfflineRemaining: Int

    /// Ticks until depleted shields of the reset class come back.
    public private(set) var resetWaitRemaining: Int

    /// Ticks until the on-demand class can regenerate again.
    public private(set) var cooldownRemaining: Int

    public var isDestroyed: Bool { hull <= 0 }

    /// An undamaged ship. A negative or non-finite maximum becomes 0.
    public init(
        maxHull: Double = defaultHull,
        maxShields: Double = defaultShields,
        shieldClass: ShieldClass = .continuous
    ) {
        self.maxHull = maxHull.isFinite ? max(0, maxHull) : 0
        self.maxShields = maxShields.isFinite ? max(0, maxShields) : 0
        self.hull = self.maxHull
        self.shields = self.maxShields
        self.shieldClass = shieldClass
        self.rechargeDelayRemaining = 0
        self.shieldsOfflineRemaining = 0
        self.resetWaitRemaining = 0
        self.cooldownRemaining = 0
    }

    /// A loaded ship's health (032), with the default maximums. The values arrive validated.
    init(
        hull: Double,
        shields: Double,
        shieldClass: ShieldClass,
        rechargeDelayRemaining: Int,
        shieldsOfflineRemaining: Int,
        resetWaitRemaining: Int,
        cooldownRemaining: Int
    ) {
        self.init(shieldClass: shieldClass)
        self.hull = hull
        self.shields = shields
        self.rechargeDelayRemaining = rechargeDelayRemaining
        self.shieldsOfflineRemaining = shieldsOfflineRemaining
        self.resetWaitRemaining = resetWaitRemaining
        self.cooldownRemaining = cooldownRemaining
    }

    /// The shields' part of a hit of `amount` points, positive and finite: nothing while they are offline.
    /// Any hit restarts the continuous class's delay; only the hit that depletes the shields starts the
    /// reset class's wait. Called through `Ship.takeHit(_:random:)`, which `SimulationState.damage(_:)`
    /// and its docked rule lead to.
    ///
    /// - Returns: how much of it the shields absorbed.
    mutating func absorb(_ amount: Double) -> Double {
        let absorbed = shieldsOfflineRemaining > 0 ? 0 : min(shields, amount)
        shields -= absorbed
        switch shieldClass {
        case .continuous:
            rechargeDelayRemaining = Self.rechargeDelayTicks
        case .reset:
            if absorbed > 0, shields <= 0 { resetWaitRemaining = ShieldClass.resetWaitTicks }
        case .onDemand:
            break
        }
        return absorbed
    }

    /// Takes `amount` points off the hull.
    mutating func damageHull(_ amount: Double) {
        hull = max(0, hull - amount)
    }

    /// Takes the shields offline for `ShieldClass.onlineDelayTicks`: the ship undocked (SKY-120).
    mutating func undocked() {
        shieldsOfflineRemaining = ShieldClass.onlineDelayTicks
    }

    /// One paid on-demand regeneration. Its conditions are `SimulationState.regenerateShields()`'s.
    mutating func regenerateOnDemand() {
        shields = min(maxShields, shields + ShieldClass.onDemandAmount)
        cooldownRemaining = ShieldClass.onDemandCooldownTicks
    }

    /// One tick of the shield generator: the time until it is online, then its class's rule. Called
    /// through `Ship.tickSystems()`, which skips a destroyed ship.
    mutating func tick() {
        if shieldsOfflineRemaining > 0 {
            shieldsOfflineRemaining -= 1
            return
        }
        switch shieldClass {
        case .continuous:
            if rechargeDelayRemaining > 0 {
                rechargeDelayRemaining -= 1
            } else {
                shields = min(maxShields, shields + Self.rechargePerSecond * FixedTimestep.tickDuration)
            }
        case .reset:
            if resetWaitRemaining > 0 {
                resetWaitRemaining -= 1
            } else if shields <= 0 {
                shields = maxShields
            }
        case .onDemand:
            if cooldownRemaining > 0 { cooldownRemaining -= 1 }
        }
    }
}
