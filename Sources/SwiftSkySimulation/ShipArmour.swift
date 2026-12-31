// ShipArmour.swift — what happens to damage behind the shields (SKY-121): the armour, the components inside
// the ship and the one rule for a hit. Every number of the rule that is a placeholder is written here only.

/// A ship's armour: it stops a hit or lets it through whole, and wears by what it stops. Never recovers.
public struct ShipArmour: Sendable, Equatable {
    /// The starting ship's full armour, in points, from her data (SKY-122).
    public static let defaultFull: Double = StartingShip.lisiaLapa.armourPoints

    public let full: Double
    public private(set) var current: Double

    /// Undamaged armour. A negative or non-finite maximum becomes 0.
    public init(full: Double = defaultFull) {
        self.full = full.isFinite ? max(0, full) : 0
        self.current = self.full
    }

    /// Armour with `current` points left, limited to the default maximum: a loaded ship's (032), and tests'.
    init(current: Double) {
        self.init()
        self.current = min(max(current, 0), full)
    }

    /// The chance that a hit goes through: the part of the armour that is gone. 0 at full armour, 1 at
    /// none. SKY-121's owner chose this over twice as much, which would reach 1 at half armour.
    public var penetrationChance: Double {
        full > 0 ? (full - current) / full : 1
    }

    /// Stops up to `amount` points.
    ///
    /// - Returns: how much it stopped; the rest is more than was left of it.
    mutating func absorb(_ amount: Double) -> Double {
        let absorbed = min(current, amount)
        current -= absorbed
        return absorbed
    }
}

/// A component inside the starting ship. A fixed table until outfits exist (SKY-74).
public enum ShipComponent: Int, Sendable, Equatable, CaseIterable {
    case engine
    case thrusters
    case generator
    case shieldGenerator
    case gun

    static let count = 5

    /// The name in the save file.
    var id: String {
        switch self {
        case .engine: "engine"
        case .thrusters: "thrusters"
        case .generator: "generator"
        case .shieldGenerator: "shield-generator"
        case .gun: "gun"
        }
    }

    /// The chance of being the one hit is this over the sum of all sizes.
    var size: Double {
        switch self {
        case .engine: 4
        case .thrusters: 2
        case .generator: 3
        case .shieldGenerator: 2
        case .gun: 1
        }
    }

    /// The chance to take no damage from a penetration that hits it.
    var resistance: Double {
        self == .generator ? 0.5 : 0
    }

    /// The most damage it can take, in points: 10 per unit of size.
    public var maxDamage: Double { size * 10 }

    /// The component at `roll`, in `0..<1`, with each one's share of that range as large as its share of
    /// the sizes.
    static func component(at roll: Double) -> ShipComponent {
        var total: Double = 0
        var index = 0
        while index < count {
            total += ShipComponent(rawValue: index)!.size
            index += 1
        }
        var left = roll * total
        index = 0
        while index < count - 1 {
            left -= ShipComponent(rawValue: index)!.size
            if left < 0 { break }
            index += 1
        }
        return ShipComponent(rawValue: index)!
    }
}

/// The damage each component has taken, in points. Recorded only: a damaged component still works.
public struct InternalDamage: Sendable, Equatable {
    private var points = InlineArray<5, Double>(repeating: 0)

    init() {}

    public subscript(component: ShipComponent) -> Double { points[component.rawValue] }

    /// Adds `amount` points, up to the component's maximum.
    mutating func add(_ amount: Double, to component: ShipComponent) {
        points[component.rawValue] = min(component.maxDamage, points[component.rawValue] + amount)
    }

    /// The sum over the components.
    public var total: Double {
        var sum: Double = 0
        var index = 0
        while index < ShipComponent.count {
            sum += points[index]
            index += 1
        }
        return sum
    }

    public static func == (lhs: InternalDamage, rhs: InternalDamage) -> Bool {
        var index = 0
        while index < ShipComponent.count {
            if lhs.points[index] != rhs.points[index] { return false }
            index += 1
        }
        return true
    }
}

/// Where one hit's damage went.
public struct DamageOutcome: Sendable, Equatable {
    public internal(set) var absorbedByShields: Double = 0
    public internal(set) var absorbedByArmour: Double = 0
    /// Whether the hit went through the armour. Damage past the last of the armour reaches the hull
    /// without being a penetration.
    public internal(set) var penetrated = false
    /// The component it damaged.
    public internal(set) var component: ShipComponent?
    /// The commodity index of the item it destroyed.
    public internal(set) var lostCommodity: Int?
}

extension Ship {
    /// The chance that a penetration damages a component.
    static let internalDamageChance: Double = 0.7

    /// The chance that a penetration destroys an item of cargo: how full the hold is.
    var cargoDamageChance: Double {
        guard hold.used > 0 else { return 0 }
        return hold.free > 0 ? Double(hold.used) / Double(hold.capacity) : 1
    }

    /// One hit: shields, then armour, then the hull. A hit that reaches the armour either goes through
    /// it whole, by `ShipArmour.penetrationChance` before the hit, or wears it, and only what is left when
    /// the armour is used up goes on into the hull. A penetration may also damage a component and,
    /// separately, destroy one item of cargo. An amount that is not a positive finite number does
    /// nothing; neither does what gets past a destroyed ship's shields.
    mutating func takeHit(_ amount: Double, random: inout SimulationRandom) -> DamageOutcome {
        var outcome = DamageOutcome()
        guard amount.isFinite, amount > 0 else { return outcome }
        outcome.absorbedByShields = health.absorb(amount)
        let behindShields = amount - outcome.absorbedByShields
        guard behindShields > 0, !health.isDestroyed else { return outcome }

        outcome.penetrated = random.next() < armour.penetrationChance
        guard outcome.penetrated else {
            outcome.absorbedByArmour = armour.absorb(behindShields)
            health.damageHull(behindShields - outcome.absorbedByArmour)
            return outcome
        }
        health.damageHull(behindShields)
        if random.next() < Self.internalDamageChance {
            let component = ShipComponent.component(at: random.next())
            if random.next() >= component.resistance {
                internalDamage.add(behindShields, to: component)
                outcome.component = component
            }
        }
        if random.next() < cargoDamageChance {
            outcome.lostCommodity = hold.loseItem(at: random.next())
        }
        return outcome
    }
}
