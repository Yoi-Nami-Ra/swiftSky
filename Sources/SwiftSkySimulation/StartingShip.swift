// StartingShip.swift — the starting ship as data (SKY-122): every number a Phase1
// mechanic reads about her, written here once, replacing the placeholders
// SKY-116/119/120/121 left in their own files. No new mechanics: the ship the
// player starts in is built from this data and reached through the ship table
// (SKY-99). The cracked drive firmware, the hidden compartment and the
// temperamental jump drive are a Phase2 follow-up, not data here.

/// A starting ship's fixed data: identity, hold, tank, engine limits, generator
/// and battery, shield class and points, hull, armour and the one light weapon.
///
/// The derived stats are computed from the data in one place, so a balance
/// change is a data edit plus a test update (`StartingShipTests` pins them).
public struct StartingShip: Sendable, Equatable {
    /// The ship's name: her story identity, separate from a generic hull.
    public let name: String

    /// Cargo capacity in cargo units (SKY-132's light transport).
    public let cargoCapacity: Int

    /// Jump fuel tank capacity in whole units, and the fuel one map unit of
    /// lane costs (SKY-116).
    public let fuelCapacity: Int
    public let fuelUnitsPerMapUnit: Double

    /// Engine limits: thrust and turn (004).
    public let limits: ShipLimits

    /// Generator output in energy points per second, and battery capacity
    /// (SKY-119).
    public let generatorOutputPerSecond: Double
    public let batteryCapacity: Double

    /// Shield generator class (SKY-120), full shields and full hull (SKY-59),
    /// and full armour (SKY-121), in points.
    public let shieldClass: ShieldClass
    public let maxShields: Double
    public let maxHull: Double
    public let armourPoints: Double

    /// The one light weapon (SKY-60).
    public let weapon: Weapon

    /// Sanitised on construction, like the values it feeds: a negative
    /// capacity becomes 0, a negative or non-finite rate or point value
    /// becomes 0. A zero fuel consumption is kept: it means jumps are free.
    public init(
        name: String,
        cargoCapacity: Int,
        fuelCapacity: Int,
        fuelUnitsPerMapUnit: Double,
        limits: ShipLimits,
        generatorOutputPerSecond: Double,
        batteryCapacity: Double,
        shieldClass: ShieldClass,
        maxShields: Double,
        maxHull: Double,
        armourPoints: Double,
        weapon: Weapon
    ) {
        func sanitised(_ value: Double) -> Double { value.isFinite ? max(0, value) : 0 }
        self.name = name
        self.cargoCapacity = max(0, cargoCapacity)
        self.fuelCapacity = max(0, fuelCapacity)
        self.fuelUnitsPerMapUnit = sanitised(fuelUnitsPerMapUnit)
        self.limits = limits
        self.generatorOutputPerSecond = sanitised(generatorOutputPerSecond)
        self.batteryCapacity = sanitised(batteryCapacity)
        self.shieldClass = shieldClass
        self.maxShields = sanitised(maxShields)
        self.maxHull = sanitised(maxHull)
        self.armourPoints = sanitised(armourPoints)
        self.weapon = weapon
    }

    /// Lisia Łapa, the inherited light transport the player starts in. The
    /// numbers are the ones Phase1 already flew with, now in one place: hold
    /// 40 (SKY-132), tank 120 at 0.2 per map unit (SKY-116), limits 200 / π /
    /// 2π (004), generator 10/s and battery 100 (SKY-119), continuous shields
    /// 100, hull 100 (SKY-59), armour 100 (SKY-121) and the light cannon
    /// (SKY-60).
    public static let lisiaLapa = StartingShip(
        name: "Lisia Łapa",
        cargoCapacity: 40,
        fuelCapacity: 120,
        fuelUnitsPerMapUnit: 0.2,
        limits: ShipLimits(
            maxThrustAcceleration: 200,
            maxAngularSpeed: .pi,
            maxAngularAcceleration: 2 * .pi
        ),
        generatorOutputPerSecond: 10,
        batteryCapacity: 100,
        shieldClass: .continuous,
        maxShields: 100,
        maxHull: 100,
        armourPoints: 100,
        weapon: Weapon(
            fireIntervalTicks: FixedTimestep.tickRate / 4,
            projectileSpeed: 600,
            lifetimeTicks: 3 * FixedTimestep.tickRate / 2,
            damage: 10,
            damageType: .kinetic,
            energyCost: 1
        )
    )

    // MARK: Derived stats

    /// How far a full tank jumps, in map units: capacity over consumption.
    /// Infinite when jumps cost no fuel.
    public var jumpRangeInMapUnits: Double {
        fuelUnitsPerMapUnit > 0 ? Double(fuelCapacity) / fuelUnitsPerMapUnit : .infinity
    }

    /// Seconds for the generator to fill an empty battery with no consumer
    /// drawing. Infinite when the generator makes nothing.
    public var batteryRechargeSeconds: Double {
        generatorOutputPerSecond > 0 ? batteryCapacity / generatorOutputPerSecond : .infinity
    }

    /// How far a shot flies before it is gone, in world units, from a ship at
    /// rest: speed times lifetime.
    public var weaponRange: Double {
        weapon.projectileSpeed * Double(weapon.lifetimeTicks) / Double(FixedTimestep.tickRate)
    }

    /// Shots per second while firing, and the damage they deal per second if
    /// every one hits.
    public var weaponShotsPerSecond: Double {
        Double(FixedTimestep.tickRate) / Double(weapon.fireIntervalTicks)
    }

    public var weaponDamagePerSecond: Double {
        weaponShotsPerSecond * weapon.damage
    }

    /// Battery energy per second sustained fire draws. The generator covers it
    /// when this is no more than `generatorOutputPerSecond`.
    public var weaponEnergyPerSecond: Double {
        weaponShotsPerSecond * weapon.energyCost
    }

    /// The ship at launch, built from this data: at the origin, at rest, hold
    /// empty, tank and battery full, undamaged. `SimulationState` stores her
    /// in the ship table as the player's ship (SKY-99).
    public func makeShip() -> Ship {
        var ship = Ship(
            limits: limits,
            hold: CargoHold(capacity: cargoCapacity),
            shieldClass: shieldClass,
            weapon: weapon
        )
        ship.health = ShipHealth(maxHull: maxHull, maxShields: maxShields, shieldClass: shieldClass)
        ship.armour = ShipArmour(full: armourPoints)
        ship.energy = ShipEnergy(capacity: batteryCapacity, outputPerSecond: generatorOutputPerSecond)
        ship.fuel = JumpFuel(capacity: fuelCapacity, unitsPerMapUnit: fuelUnitsPerMapUnit)
        return ship
    }
}
