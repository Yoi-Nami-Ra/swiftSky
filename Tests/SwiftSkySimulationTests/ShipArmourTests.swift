import Testing

@testable import SwiftSkySimulation

/// Armour, internal damage, cargo damage and the simulation's random numbers (SKY-121).
@Suite("Ship armour")
struct ShipArmourTests {
    /// A launch state with the shields gone, `armour` points left and `items` one-unit items in the hold.
    private func state(armour: Double, items: Int = 0, seed: UInt64 = 1) -> SimulationState {
        var state = SimulationState(seed: seed)
        state.damage(100)
        state.playerShip.armour = ShipArmour(current: armour)
        _ = state.playerShip.hold.add(items, of: 2, size: 1)
        return state
    }

    /// The outcomes of 10,000 hits, each on a fresh copy of `start`'s ship, with one sequence of numbers.
    private func outcomes(_ start: SimulationState) -> [DamageOutcome] {
        var random = SimulationRandom(seed: 42)
        return (0..<10_000).map { _ in
            var ship = start.playerShip
            return ship.takeHit(1, random: &random)
        }
    }

    /// The part of `outcomes` for which `condition` holds.
    private func share(_ outcomes: [DamageOutcome], _ condition: (DamageOutcome) -> Bool) -> Double {
        Double(outcomes.count(where: condition)) / Double(outcomes.count)
    }

    // MARK: Penetration

    @Test("The curve: 0 at full armour, a quarter at three quarters, half at half, 1 at none",
          arguments: [(100.0, 0.0), (75, 0.25), (50, 0.5), (0, 1)])
    func curve(armour: Double, chance: Double) {
        #expect(ShipArmour(current: armour).penetrationChance == chance)
        let penetrated = share(outcomes(state(armour: armour))) { $0.penetrated }
        // Exact at both ends.
        #expect(abs(penetrated - chance) <= (chance == 0 || chance == 1 ? 0 : 0.02))
    }

    @Test("A ship without armour is always penetrated", arguments: [0, -1, Double.nan, .infinity])
    func noArmour(full: Double) {
        #expect(ShipArmour(full: full).full == 0)
        #expect(ShipArmour(full: full).penetrationChance == 1)
    }

    @Test("Shields come first: a hit they absorb touches nothing else and draws no number")
    func shieldsFirst() {
        var state = SimulationState()
        let outcome = state.damage(100)
        #expect(outcome.absorbedByShields == 100 && outcome.absorbedByArmour == 0 && !outcome.penetrated)
        #expect(state.playerShip.armour == ShipArmour())
        #expect(state.random.drawCount == 0)
    }

    @Test("Full armour stops the whole hit and wears by it; what is more than its points goes into the hull")
    func stopped() {
        var state = state(armour: 100)
        let outcome = state.damage(30)
        #expect(outcome.absorbedByArmour == 30 && !outcome.penetrated)
        #expect(state.playerShip.armour.current == 70 && state.playerShip.health.hull == 100)

        var weak = self.state(armour: 100)
        let through = weak.damage(130)
        #expect(through.absorbedByArmour == 100 && !through.penetrated)
        #expect(weak.playerShip.armour.current == 0 && weak.playerShip.health.hull == 70)
        #expect(weak.playerShip.internalDamage == InternalDamage())
    }

    @Test("A penetration goes into the hull whole and leaves the armour as it was")
    func penetration() {
        var state = state(armour: 0.001)
        let outcome = state.damage(30)
        #expect(outcome.penetrated && outcome.absorbedByArmour == 0)
        #expect(state.playerShip.health.hull == 70 && state.playerShip.armour.current == 0.001)
    }

    @Test("Armour does not come back")
    func noRecovery() {
        #expect(Simulation.advance(state(armour: 40), ticks: 1000).playerShip.armour.current == 40)
    }

    @Test("Nothing happens to a docked ship, nor behind a destroyed one's shields")
    func dockedAndDestroyed() {
        var docked = state(armour: 0, items: 20)
        docked.dock(at: DockTarget(bodyIndex: 1, centre: .zero, dockingRadius: 100))
        let before = bits(docked)
        #expect(docked.damage(50) == DamageOutcome())
        #expect(bits(docked) == before && docked.playerShip.hold.used == 20)

        var destroyed = state(armour: 0, items: 20)
        destroyed.damage(100)
        #expect(destroyed.playerShip.health.isDestroyed)
        let wreck = bits(destroyed)
        let cargo = destroyed.playerShip.hold
        destroyed.damage(50)
        #expect(bits(destroyed) == wreck && destroyed.playerShip.hold == cargo)
    }

    // MARK: Components

    @Test("The component table: sizes, resistance and the shares of the roll")
    func table() {
        #expect(ShipComponent.allCases.count == ShipComponent.count)
        #expect(Set(ShipComponent.allCases.map(\.id)).count == ShipComponent.count)
        #expect(ShipComponent.allCases.map(\.size) == [4, 2, 3, 2, 1])
        #expect(ShipComponent.allCases.map(\.resistance) == [0, 0, 0.5, 0, 0])
        // Each unit of size is a twelfth of the range.
        let expected: [ShipComponent] = [
            .engine, .engine, .engine, .engine, .thrusters, .thrusters, .generator, .generator, .generator,
            .shieldGenerator, .shieldGenerator, .gun,
        ]
        for (unit, component) in expected.enumerated() {
            #expect(ShipComponent.component(at: (Double(unit) + 0.5) / 12) == component)
        }
        #expect(ShipComponent.component(at: 0) == .engine)
        #expect(ShipComponent.component(at: 1.0.nextDown) == .gun)
    }

    @Test("70% of penetrations reach a component, by size, and the resistant generator shrugs off half")
    func components() {
        let results = outcomes(state(armour: 0))
        for component in ShipComponent.allCases {
            let expected = 0.7 * component.size / 12 * (1 - component.resistance)
            #expect(abs(share(results) { $0.component == component } - expected) < 0.02, "\(component)")
        }
        // 70%, less the generator's resisted half of its quarter.
        #expect(abs(share(results) { $0.component != nil } - 0.7 * 0.875) < 0.02)
    }

    @Test("Only a penetration damages a component")
    func stoppedHitsStayOutside() {
        #expect(outcomes(state(armour: 50, items: 20)).allSatisfy {
            $0.penetrated || ($0.component == nil && $0.lostCommodity == nil)
        })
    }

    @Test("A component takes the points that came through, up to its maximum")
    func componentDamage() throws {
        var random = SimulationRandom(seed: 7)
        var ship = state(armour: 0).playerShip
        var outcome = DamageOutcome()
        while outcome.component == nil {
            ship = state(armour: 0).playerShip
            outcome = ship.takeHit(3, random: &random)
        }
        #expect(ship.internalDamage[try #require(outcome.component)] == 3)
        #expect(ship.internalDamage.total == 3)

        var damage = InternalDamage()
        damage.add(8, to: .gun)
        damage.add(8, to: .gun)
        #expect(damage[.gun] == 10 && damage[.engine] == 0)
    }

    // MARK: Cargo

    @Test("Cargo is lost as often as the hold is full, and never from an empty one",
          arguments: [(0, 0.0), (10, 0.25), (20, 0.5), (40, 1)])
    func cargoChance(items: Int, chance: Double) {
        let lost = share(outcomes(state(armour: 0, items: items))) { $0.lostCommodity != nil }
        #expect(abs(lost - chance) <= (chance == 0 || chance == 1 ? 0 : 0.02))
    }

    @Test("Lost cargo is removed, one item a hit")
    func cargoIsRemoved() {
        var state = state(armour: 0, items: 40)
        #expect(state.damage(1).lostCommodity == 2)
        #expect(state.playerShip.hold.amount(of: 2) == 39 && state.playerShip.hold.used == 39)
    }

    @Test("Items are chosen by the space they take, and take it with them")
    func cargoByUnits() {
        func hold() -> CargoHold {
            var hold = CargoHold.launch
            _ = hold.add(4, of: 0, size: 1)
            _ = hold.add(2, of: 5, size: 3)
            return hold
        }
        for unit in 0..<10 {
            var hold = hold()
            let index = hold.loseItem(at: (Double(unit) + 0.5) / 10)
            #expect(index == (unit < 4 ? 0 : 5))
            #expect(hold.used == (unit < 4 ? 9 : 7))
        }
        var last = hold()
        #expect(last.loseItem(at: 1.0.nextDown) == 5)
        var empty = CargoHold.launch
        #expect(empty.loseItem(at: 0.5) == nil && empty == .launch)
    }

    @Test("An over-full hold always loses an item, whatever its load")
    func overfullHold() throws {
        var amounts = InlineArray<16, Int>(repeating: 0)
        amounts[1] = .max
        var ship = state(armour: 0).playerShip
        ship.hold = try #require(CargoHold(capacity: 0, restoring: amounts, sizes: InlineArray(repeating: 1)))
        #expect(ship.cargoDamageChance == 1)
        #expect(ship.hold.loseItem(at: 1.0.nextDown) == 1)
        #expect(ship.hold.used == .max - 1)
    }

    // MARK: Chance

    @Test("The same seed gives the same numbers, a count continues them, another seed gives others")
    func sequence() {
        func numbers(_ random: SimulationRandom, _ count: Int) -> [Double] {
            var random = random
            return (0..<count).map { _ in random.next() }
        }
        let all = numbers(SimulationRandom(seed: 5), 100)
        #expect(all.allSatisfy { (0..<1).contains($0) })
        #expect(numbers(SimulationRandom(seed: 5), 100) == all)
        #expect(numbers(SimulationRandom(seed: 5, drawCount: 40), 60) == Array(all[40...]))
        #expect(numbers(SimulationRandom(seed: 6), 100) != all)
        // SplitMix64's published first output for seed 0, 0xE220A8397B1DCDAF.
        #expect(numbers(SimulationRandom(seed: 0), 1) == [Double(0xE220_A839_7B1D_CDAF >> 11 as UInt64) * 0x1p-53])
    }

    @Test("A fight with the same seed ends the same, tick by tick or at once, and another seed's differs")
    func determinism() {
        func fight(seed: UInt64, tickByTick: Bool) -> SimulationState {
            var state = state(armour: 100, seed: seed)
            state.insertShip(Ship(
                position: Vector2(x: 300, y: 0), velocity: .zero, heading: 0, angularVelocity: 0
            ))
            state.setFiring(true)
            // Until about 15 hits: 10 for the shields, the rest behind them.
            guard tickByTick else { return Simulation.advance(state, ticks: 240) }
            for _ in 0..<240 { state = Simulation.advance(state, ticks: 1) }
            return state
        }
        let once = fight(seed: 3, tickByTick: false)
        #expect(once.random.drawCount > 0)
        #expect(fight(seed: 3, tickByTick: true) == once)
        #expect(fight(seed: 3, tickByTick: false) == once)
        #expect((4..<20).contains { fight(seed: $0, tickByTick: false).ships != once.ships })
    }
}
