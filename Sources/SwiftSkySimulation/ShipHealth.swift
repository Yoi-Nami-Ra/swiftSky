/// A ship's hull and shield points (SKY-59): shields absorb damage first and recharge after a delay,
/// the hull takes the overflow and never recovers. A hull at zero is a destroyed ship; what happens
/// then is SKY-64's.
public struct ShipHealth: Sendable, Equatable {
    /// The launch ship's full hull and full shields, in points.
    public static let defaultHull: Double = 100
    public static let defaultShields: Double = 100

    /// How long after the last damage the shields start to recharge: 3 s.
    public static let rechargeDelayTicks = 3 * FixedTimestep.tickRate

    /// Shield points regained per second once recharging.
    public static let rechargePerSecond: Double = 10

    /// The launch ship: undamaged.
    public static let launch = ShipHealth()

    public let maxHull: Double
    public let maxShields: Double
    public private(set) var hull: Double
    public private(set) var shields: Double

    /// Ticks still to pass before the shields recharge again.
    public private(set) var rechargeDelayRemaining: Int

    public var isDestroyed: Bool { hull <= 0 }

    /// An undamaged ship. A negative or non-finite maximum becomes 0.
    public init(maxHull: Double = defaultHull, maxShields: Double = defaultShields) {
        self.maxHull = maxHull.isFinite ? max(0, maxHull) : 0
        self.maxShields = maxShields.isFinite ? max(0, maxShields) : 0
        self.hull = self.maxHull
        self.shields = self.maxShields
        self.rechargeDelayRemaining = 0
    }

    /// A loaded ship's health (032), with the default maximums. The values arrive validated.
    init(hull: Double, shields: Double, rechargeDelayRemaining: Int) {
        self.init()
        self.hull = hull
        self.shields = shields
        self.rechargeDelayRemaining = rechargeDelayRemaining
    }

    /// Takes `amount` points of damage and restarts the recharge delay. An amount that is not a
    /// positive finite number does nothing. Module-internal, so that damage from outside goes through
    /// `SimulationState.damage(_:)` and its docked rule.
    mutating func damage(_ amount: Double) {
        guard amount.isFinite, amount > 0 else { return }
        let absorbed = min(shields, amount)
        shields -= absorbed
        hull = max(0, hull - (amount - absorbed))
        rechargeDelayRemaining = Self.rechargeDelayTicks
    }

    /// One tick of recovery: counts the delay down, then restores shields up to the maximum. A
    /// destroyed ship recovers nothing.
    mutating func tick() {
        guard !isDestroyed else { return }
        if rechargeDelayRemaining > 0 {
            rechargeDelayRemaining -= 1
        } else {
            shields = min(maxShields, shields + Self.rechargePerSecond * FixedTimestep.tickDuration)
        }
    }
}
