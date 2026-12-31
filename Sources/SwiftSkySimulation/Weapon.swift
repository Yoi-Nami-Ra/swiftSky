/// What a shot does damage with (SKY-60). Armour will treat the two differently (SKY-121); until then it
/// changes nothing.
public enum DamageType: Sendable, Equatable {
    case kinetic
    case energy
}

/// A gun's fixed data (SKY-60). A ballistic weapon costs little energy per shot; an energy weapon draws
/// most of its power from the same battery.
public struct Weapon: Sendable, Equatable {
    /// Ticks from one shot to the next, at least 1.
    public let fireIntervalTicks: Int

    /// The shot's speed along the ship's heading, in units per second, added to the ship's velocity.
    public let projectileSpeed: Double

    /// How many ticks a shot flies before it is gone, at least 1.
    public let lifetimeTicks: Int

    /// Points of damage one hit deals.
    public let damage: Double
    public let damageType: DamageType

    /// Battery energy one shot costs. Without it, no shot is fired.
    public let energyCost: Double

    /// A negative or non-finite speed, damage or cost becomes 0.
    public init(
        fireIntervalTicks: Int,
        projectileSpeed: Double,
        lifetimeTicks: Int,
        damage: Double,
        damageType: DamageType,
        energyCost: Double
    ) {
        func sanitised(_ value: Double) -> Double { value.isFinite ? max(0, value) : 0 }
        self.fireIntervalTicks = max(1, fireIntervalTicks)
        self.projectileSpeed = sanitised(projectileSpeed)
        self.lifetimeTicks = max(1, lifetimeTicks)
        self.damage = sanitised(damage)
        self.damageType = damageType
        self.energyCost = sanitised(energyCost)
    }

    /// The launch ship's gun: 4 shots per second, 600 units per second, 1.5 s of flight (900 units), 10
    /// kinetic damage and 1 energy per shot. Placeholders until SKY-122 defines the starting ship.
    public static let lightCannon = Weapon(
        fireIntervalTicks: FixedTimestep.tickRate / 4,
        projectileSpeed: 600,
        lifetimeTicks: 3 * FixedTimestep.tickRate / 2,
        damage: 10,
        damageType: .kinetic,
        energyCost: 1
    )
}

/// A ship's forward-firing gun (SKY-60): its weapon, and whether and when it fires next.
public struct Gun: Sendable, Equatable {
    public let weapon: Weapon

    /// Whether the gun fires whenever it can. Changed for the player's ship by
    /// `SimulationState.setFiring(_:)`.
    public internal(set) var isFiring = false

    /// Ticks until the next shot is possible.
    public private(set) var cooldownRemaining = 0

    public init(weapon: Weapon = .lightCannon) {
        self.weapon = weapon
    }

    /// One tick of the time between shots.
    mutating func tick() {
        if cooldownRemaining > 0 { cooldownRemaining -= 1 }
    }

    /// Starts the time to the next shot.
    mutating func fired() {
        cooldownRemaining = weapon.fireIntervalTicks
    }
}
