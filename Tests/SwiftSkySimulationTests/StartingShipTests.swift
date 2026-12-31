import Testing

@testable import SwiftSkySimulation

/// The starting ship as data (SKY-122): the numbers Phase1 already flew with,
/// written once in `StartingShip.lisiaLapa`, the derived stats computed from
/// them, and the launch ship built from the data. A balance change is a data
/// edit plus an update here.
@Suite("Starting ship")
struct StartingShipTests {
    private let data = StartingShip.lisiaLapa

    @Test("Lisia Łapa's data, as Phase1 already flew with it")
    func shipData() {
        #expect(data.name == "Lisia Łapa")
        #expect(data.cargoCapacity == 40)
        #expect(data.fuelCapacity == 120)
        #expect(data.fuelUnitsPerMapUnit == 0.2)
        #expect(data.limits.maxThrustAcceleration == 200)
        #expect(data.limits.maxAngularSpeed == .pi)
        #expect(data.limits.maxAngularAcceleration == 2 * .pi)
        #expect(data.generatorOutputPerSecond == 10)
        #expect(data.batteryCapacity == 100)
        #expect(data.shieldClass == .continuous)
        #expect(data.maxShields == 100)
        #expect(data.maxHull == 100)
        #expect(data.armourPoints == 100)
        #expect(data.weapon.fireIntervalTicks == FixedTimestep.tickRate / 4)
        #expect(data.weapon.projectileSpeed == 600)
        #expect(data.weapon.lifetimeTicks == 3 * FixedTimestep.tickRate / 2)
        #expect(data.weapon.damage == 10)
        #expect(data.weapon.damageType == .kinetic)
        #expect(data.weapon.energyCost == 1)
    }

    @Test("The derived stats follow from the data")
    func derivedStats() {
        // A full tank jumps 600 map units: to the farthest shipped system and back.
        #expect(data.jumpRangeInMapUnits == 600)
        // The generator fills an empty battery in 10 s with nothing drawing.
        #expect(data.batteryRechargeSeconds == 10)
        // A shot flies 900 units; 4 a second deal 40 damage a second for
        // 4 energy a second, which the generator alone covers.
        #expect(data.weaponRange == 900)
        #expect(data.weaponShotsPerSecond == 4)
        #expect(data.weaponDamagePerSecond == 40)
        #expect(data.weaponEnergyPerSecond == 4)
        #expect(data.weaponEnergyPerSecond <= data.generatorOutputPerSecond)
    }

    @Test("Derived stats move with the data, not with constants beside it")
    func derivedStatsFromData() {
        let bigger = StartingShip(
            name: "Test",
            cargoCapacity: 80,
            fuelCapacity: 240,
            fuelUnitsPerMapUnit: 0.2,
            limits: data.limits,
            generatorOutputPerSecond: 20,
            batteryCapacity: 100,
            shieldClass: .reset,
            maxShields: 50,
            maxHull: 50,
            armourPoints: 50,
            weapon: Weapon(
                fireIntervalTicks: FixedTimestep.tickRate / 2,
                projectileSpeed: 300,
                lifetimeTicks: FixedTimestep.tickRate,
                damage: 5,
                damageType: .energy,
                energyCost: 3
            )
        )
        #expect(bigger.jumpRangeInMapUnits == 1_200)
        #expect(bigger.batteryRechargeSeconds == 5)
        #expect(bigger.weaponRange == 300)
        #expect(bigger.weaponShotsPerSecond == 2)
        #expect(bigger.weaponDamagePerSecond == 10)
        #expect(bigger.weaponEnergyPerSecond == 6)

        let free = StartingShip(
            name: "Test",
            cargoCapacity: -1,
            fuelCapacity: 10,
            fuelUnitsPerMapUnit: 0,
            limits: data.limits,
            generatorOutputPerSecond: 0,
            batteryCapacity: 100,
            shieldClass: .continuous,
            maxShields: -1,
            maxHull: .nan,
            armourPoints: .infinity,
            weapon: data.weapon
        )
        #expect(free.cargoCapacity == 0)
        #expect(free.maxShields == 0)
        #expect(free.maxHull == 0)
        #expect(free.armourPoints == 0)
        #expect(free.jumpRangeInMapUnits == .infinity)
        #expect(free.batteryRechargeSeconds == .infinity)
    }

    @Test("The launch ship is built from the data")
    func launchShip() {
        let ship = data.makeShip()
        #expect(ship == Ship())
        #expect(ship.hold.capacity == data.cargoCapacity)
        #expect(ship.hold.used == 0)
        #expect(ship.fuel.capacity == data.fuelCapacity)
        #expect(ship.fuel.amount == data.fuelCapacity)
        #expect(ship.fuel.unitsPerMapUnit == data.fuelUnitsPerMapUnit)
        #expect(ship.limits == data.limits)
        #expect(ship.energy.capacity == data.batteryCapacity)
        #expect(ship.energy.charge == data.batteryCapacity)
        #expect(ship.energy.outputPerSecond == data.generatorOutputPerSecond)
        #expect(ship.health.shieldClass == data.shieldClass)
        #expect(ship.health.maxShields == data.maxShields)
        #expect(ship.health.shields == data.maxShields)
        #expect(ship.health.maxHull == data.maxHull)
        #expect(ship.health.hull == data.maxHull)
        #expect(ship.armour.full == data.armourPoints)
        #expect(ship.armour.current == data.armourPoints)
        #expect(ship.gun.weapon == data.weapon)
    }

    @Test("A new game starts in her, through the ship table")
    func newGame() {
        let state = SimulationState()
        #expect(state.playerShipID.rawValue == 1)
        #expect(state.playerShip == data.makeShip())
        #expect(state.ship(withID: state.playerShipID) == data.makeShip())
    }

    @Test("The old defaults are the data, not second copies of the numbers")
    func defaultsAreData() {
        #expect(CargoHold.defaultCapacity == data.cargoCapacity)
        #expect(JumpFuel.defaultCapacity == data.fuelCapacity)
        #expect(JumpFuel.defaultUnitsPerMapUnit == data.fuelUnitsPerMapUnit)
        #expect(ShipLimits.default == data.limits)
        #expect(ShipEnergy.defaultCapacity == data.batteryCapacity)
        #expect(ShipEnergy.defaultOutputPerSecond == data.generatorOutputPerSecond)
        #expect(ShipHealth.defaultHull == data.maxHull)
        #expect(ShipHealth.defaultShields == data.maxShields)
        #expect(ShipArmour.defaultFull == data.armourPoints)
        #expect(Weapon.lightCannon == data.weapon)
    }
}
