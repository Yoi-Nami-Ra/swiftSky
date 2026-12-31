import Testing

@testable import SwiftSkySimulation

/// Generator and battery (SKY-119): production, overflow, shared draws, rejections and determinism.
@Suite("Ship energy")
struct ShipEnergyTests {
    private let station = DockTarget(bodyIndex: 1, centre: .zero, dockingRadius: 100)

    /// A launch state whose battery holds `charge`.
    private func state(charge: Double) -> SimulationState {
        var state = SimulationState()
        state.playerShip.energy = ShipEnergy(charge: charge)
        return state
    }

    private func charge(_ state: SimulationState) -> Double { state.playerShip.energy.charge }

    @Test("The launch ship has a full battery")
    func launch() {
        let energy = Ship().energy
        #expect(energy.capacity == 100 && energy.outputPerSecond == 10 && energy.charge == 100)
    }

    @Test("Unusable capacities and outputs become zero, and the charge fits the battery")
    func sanitising() {
        for bad in [-1, .infinity, .nan] as [Double] {
            let energy = ShipEnergy(capacity: bad, outputPerSecond: bad)
            #expect(energy.capacity == 0 && energy.outputPerSecond == 0 && energy.charge == 0)
        }
        #expect(ShipEnergy(capacity: 50, charge: 80).charge == 50)
        #expect(ShipEnergy(capacity: 50, charge: -1).charge == 0)
    }

    @Test("The generator charges the battery at its output per second")
    func production() {
        let after = Simulation.advance(state(charge: 0), ticks: FixedTimestep.tickRate)
        #expect(abs(charge(after) - 10) < 1e-9)
    }

    @Test("The battery charges to its capacity and the overflow is lost")
    func overflow() {
        let full = Simulation.advance(state(charge: 95), ticks: 2 * FixedTimestep.tickRate)
        #expect(charge(full) == 100)
    }

    @Test("Two consumers share the battery, and only the surplus charges it")
    func sharing() {
        // 10 generated per second against 4 + 3 drawn: 3 left over.
        var energy = ShipEnergy(charge: 20)
        for _ in 0..<FixedTimestep.tickRate {
            #expect(energy.draw(4 * FixedTimestep.tickDuration) == nil)
            #expect(energy.draw(3 * FixedTimestep.tickDuration) == nil)
            energy.tick()
        }
        #expect(abs(energy.charge - 23) < 1e-9)
    }

    @Test("When the battery cannot serve both consumers, the first to draw is served")
    func firstServed() {
        var energy = ShipEnergy(charge: 10)
        #expect(energy.draw(8) == nil)
        #expect(energy.draw(8) == .insufficientEnergy)
        #expect(energy.charge == 2)
        // The refused draw took nothing, so a smaller one still fits, down to exactly empty.
        #expect(energy.draw(2) == nil)
        #expect(energy.charge == 0)
    }

    @Test("A draw that is negative or not finite is refused", arguments: [-1, .infinity, -.infinity, Double.nan])
    func invalidDraw(amount: Double) {
        var energy = ShipEnergy(charge: 10)
        #expect(energy.draw(amount) == .invalidAmount)
        #expect(energy.charge == 10)
    }

    @Test("A consumer that needs more than the generator makes drains the battery, never below zero")
    func draining() {
        var energy = ShipEnergy(charge: 1)
        var refused = 0
        for _ in 0..<600 {
            if energy.draw(0.5) == .insufficientEnergy { refused += 1 }
            #expect(energy.charge >= 0)
            energy.tick()
        }
        #expect(refused > 0 && refused < 600)
    }

    @Test("Long runs are bit-identical, in one call or tick by tick, whoever flies the ship")
    func determinism() {
        // One run: ten minutes with an uneven draw on every tick.
        func run() -> [UInt64] {
            var state = state(charge: 37.3)
            state.setOrder(to: Vector2(x: 900, y: -350))
            var pose = ShipPose(state.playerShip)
            for tick in 0..<36_000 {
                _ = state.playerShip.energy.draw(Double(tick % 7) * 0.07)
                Simulation.advance(&state, ticks: 1, previousPose: &pose)
            }
            return bits(state)
        }
        #expect(run() == run())

        let start = state(charge: 0.1)
        let once = Simulation.advance(start, ticks: 500)
        var stepped = start
        for _ in 0..<500 { stepped = Simulation.advance(stepped, ticks: 1) }
        #expect(bits(once) == bits(stepped))
        let input = Simulation.advance(start, ticks: 500, input: .neutral)
        #expect(bits(input.playerShip.energy) == bits(once.playerShip.energy))
    }

    @Test("The battery charges while docked and through a jump")
    func dockedAndJumping() throws {
        var docked = state(charge: 0)
        docked.dock(at: station)
        #expect(charge(Simulation.advance(docked, ticks: 2_000)) == 100)
        #expect(charge(Simulation.advance(docked, ticks: 2_000, input: .neutral)) == 100)

        var jumping = state(charge: 0)
        jumping.playerShip.position = Vector2(x: Jump.jumpRadius + 100, y: 0)
        #expect(jumping.setJumpOrder(to: 1, galaxy: try GalaxyMap.load(), reduceMotion: false) == nil)
        while !jumping.isJumpTransitioning { jumping = Simulation.advance(jumping, ticks: 1) }
        let before = charge(jumping)
        jumping = Simulation.advance(jumping, ticks: 30)
        #expect(jumping.isJumpTransitioning)
        #expect(abs(charge(jumping) - before - 5) < 1e-9)
    }

    @Test("Nothing is generated while paused, or by a destroyed ship")
    func pausedAndDestroyed() {
        var paused = state(charge: 5)
        paused.togglePause()
        #expect(charge(Simulation.advance(paused, ticks: 100)) == 5)
        #expect(charge(Simulation.advance(paused, ticks: 100, input: .neutral)) == 5)

        var destroyed = state(charge: 5)
        destroyed.damage(500)
        #expect(charge(Simulation.advance(destroyed, ticks: 100)) == 5)
    }

    @Test("Every ship generates, the player's and the others (SKY-63)")
    func otherShips() throws {
        var state = SimulationState()
        var other = Ship()
        other.energy = ShipEnergy(charge: 5)
        let id = try state.insertShip(other).get()
        // 100 ticks at 10 units per second, on top of the stored 5.
        let charge = Simulation.advance(state, ticks: 100).ship(withID: id)?.energy.charge ?? 0
        #expect(abs(charge - (5 + 100 * 10.0 / 60)) < 1e-9)
    }
}
