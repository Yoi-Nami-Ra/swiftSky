import Testing

@testable import SwiftSkySimulation

/// Hull and shields (SKY-59): absorbing, overflow, recharge, and no damage while docked.
@Suite("Ship health")
struct ShipHealthTests {
    private let station = DockTarget(bodyIndex: 1, centre: .zero, dockingRadius: 100)

    @Test("The launch ship is undamaged")
    func launch() {
        let health = Ship().health
        #expect(health.hull == 100 && health.shields == 100 && !health.isDestroyed)
    }

    @Test("Shields absorb damage and the hull is untouched")
    func absorbing() {
        var state = SimulationState()
        state.damage(30)
        #expect(state.playerShip.health.shields == 70)
        #expect(state.playerShip.health.hull == 100)
    }

    @Test("Damage past the shields and the armour goes into the hull, which stops at zero")
    func overflow() {
        var state = SimulationState()
        state.damage(230)
        #expect(state.playerShip.health.shields == 0)
        #expect(state.playerShip.health.hull == 70)
        #expect(!state.playerShip.health.isDestroyed)
        state.damage(500)
        #expect(state.playerShip.health.hull == 0)
        #expect(state.playerShip.health.isDestroyed)
    }

    @Test("Damage that is not a positive finite number does nothing", arguments: [0, -5, .infinity, Double.nan])
    func badAmount(amount: Double) {
        var state = SimulationState()
        state.damage(amount)
        #expect(state.playerShip.health == .launch)
    }

    @Test("Shields wait out the delay, then recharge at the rate up to the maximum")
    func recharge() {
        var state = SimulationState()
        state.damage(50)
        state = Simulation.advance(state, ticks: ShipHealth.rechargeDelayTicks)
        #expect(state.playerShip.health.shields == 50)
        state = Simulation.advance(state, ticks: FixedTimestep.tickRate)
        #expect(abs(state.playerShip.health.shields - 60) < 1e-9)
        state = Simulation.advance(state, ticks: 10 * FixedTimestep.tickRate)
        #expect(state.playerShip.health.shields == 100)
    }

    @Test("New damage restarts the delay")
    func delayRestarts() {
        var state = SimulationState()
        state.damage(50)
        state = Simulation.advance(state, ticks: ShipHealth.rechargeDelayTicks - 1)
        state.damage(10)
        state = Simulation.advance(state, ticks: ShipHealth.rechargeDelayTicks)
        #expect(state.playerShip.health.shields == 40)
    }

    @Test("The hull does not recharge, and a destroyed ship's shields do not either")
    func noHullRecovery() {
        var damaged = SimulationState()
        damaged.damage(230)
        #expect(Simulation.advance(damaged, ticks: 1000).playerShip.health.hull == 70)
        var destroyed = SimulationState()
        destroyed.damage(500)
        #expect(Simulation.advance(destroyed, ticks: 1000).playerShip.health.shields == 0)
    }

    @Test("Explicit-input advances recharge the same as autopilot ones, in one call or tick by tick")
    func everyAdvance() {
        var state = SimulationState()
        state.damage(50)
        let once = Simulation.advance(state, ticks: 300, input: .neutral)
        var stepped = state
        for _ in 0..<300 {
            stepped = Simulation.advance(stepped, ticks: 1)
        }
        #expect(once.playerShip.health == stepped.playerShip.health)
        #expect(once.playerShip.health.shields > 50)
    }

    @Test("A docked ship takes no damage, and can again after undocking")
    func docked() {
        var state = SimulationState()
        state.dock(at: station)
        state.damage(500)
        #expect(state.playerShip.health == .launch)
        state.undock()
        state = Simulation.advance(state, ticks: ShieldClass.onlineDelayTicks)
        state.damage(10)
        #expect(state.playerShip.health.shields == 90)
    }

    @Test("Shields keep recharging while docked")
    func rechargeWhileDocked() {
        var state = SimulationState()
        state.damage(50)
        state.dock(at: station)
        #expect(Simulation.advance(state, ticks: 2000).playerShip.health.shields == 100)
        #expect(Simulation.advance(state, ticks: 2000, input: .neutral).playerShip.health.shields == 100)
    }
}
