import Testing

@testable import SwiftSkySimulation

/// The three shield regeneration classes and the undocking delay (SKY-120).
@Suite("Shield classes")
struct ShieldClassTests {
    private let station = DockTarget(bodyIndex: 1, centre: .zero, dockingRadius: 100)

    /// A launch state whose ship has `shieldClass`, after `damage`.
    private func state(_ shieldClass: ShieldClass, damage: Double = 0) -> SimulationState {
        var state = SimulationState(tickCount: 0, ship: Ship(shieldClass: shieldClass))
        state.damage(damage)
        return state
    }

    /// `state` after docking and undocking.
    private func undocked(_ state: SimulationState) -> SimulationState {
        var state = state
        state.dock(at: station)
        state.undock()
        return state
    }

    private func health(_ state: SimulationState, after ticks: Int = 0) -> ShipHealth {
        Simulation.advance(state, ticks: ticks).playerShip.health
    }

    // MARK: Classes

    @Test("The starting ship has the continuous class, which keeps SKY-59's delay and rate")
    func continuous() {
        #expect(Ship().health.shieldClass == .continuous)
        let hit = state(.continuous, damage: 50)
        #expect(health(hit, after: ShipHealth.rechargeDelayTicks).shields == 50)
        #expect(abs(health(hit, after: ShipHealth.rechargeDelayTicks + 60).shields - 60) < 1e-9)
    }

    @Test("Reset shields that still hold points never recover")
    func resetPartial() {
        #expect(health(state(.reset, damage: 99), after: 10_000).shields == 1)
    }

    @Test("Depleted reset shields come back full after the wait")
    func resetRefill() {
        let depleted = state(.reset, damage: 100)
        #expect(depleted.playerShip.health.resetWaitRemaining == ShieldClass.resetWaitTicks)
        #expect(health(depleted, after: ShieldClass.resetWaitTicks).shields == 0)
        #expect(health(depleted, after: ShieldClass.resetWaitTicks + 1).shields == 100)
    }

    @Test("A hit during the reset wait goes past the shields and does not restart the wait")
    func resetHitDuringWait() {
        var state = Simulation.advance(state(.reset, damage: 100), ticks: 200)
        state.damage(10)
        #expect(state.playerShip.armour.current == 90)
        #expect(health(state, after: ShieldClass.resetWaitTicks - 200).shields == 0)
        #expect(health(state, after: ShieldClass.resetWaitTicks - 200 + 1).shields == 100)
    }

    @Test("Each depletion starts its own reset wait")
    func resetAgain() {
        var state = Simulation.advance(state(.reset, damage: 100), ticks: ShieldClass.resetWaitTicks + 1)
        state.damage(100)
        #expect(health(state, after: ShieldClass.resetWaitTicks).shields == 0)
        #expect(health(state, after: ShieldClass.resetWaitTicks + 1).shields == 100)
    }

    @Test("On-demand shields recover only when asked, for energy")
    func onDemand() {
        var state = Simulation.advance(state(.onDemand, damage: 80), ticks: 1_000)
        #expect(state.playerShip.health.shields == 20)
        #expect(state.regenerateShields() == nil)
        #expect(state.playerShip.health.shields == 20 + ShieldClass.onDemandAmount)
        #expect(state.playerShip.energy.charge == 100 - ShieldClass.onDemandCost)
        #expect(state.playerShip.health.cooldownRemaining == ShieldClass.onDemandCooldownTicks)
    }

    @Test("An on-demand regeneration stops at full shields")
    func onDemandStopsAtFull() {
        var state = state(.onDemand, damage: 10)
        #expect(state.regenerateShields() == nil)
        #expect(state.playerShip.health.shields == 100)
    }

    @Test("The cooldown refuses a second regeneration until it has passed")
    func cooldown() {
        var state = state(.onDemand, damage: 100)
        #expect(state.regenerateShields() == nil)
        state = Simulation.advance(state, ticks: ShieldClass.onDemandCooldownTicks - 1)
        expectRefused(state, .coolingDown)
        state = Simulation.advance(state, ticks: 1)
        #expect(state.regenerateShields() == nil)
        #expect(state.playerShip.health.shields == 100)
    }

    /// Asserts that a regeneration is refused with `rejection` and changes no bit of the state.
    private func expectRefused(
        _ state: SimulationState,
        _ rejection: ShieldRegenerationRejection,
        sourceLocation: SourceLocation = #_sourceLocation
    ) {
        var after = state
        #expect(after.regenerateShields() == rejection, sourceLocation: sourceLocation)
        #expect(bits(after) == bits(state), sourceLocation: sourceLocation)
    }

    @Test("Every refusal has its reason and changes nothing")
    func refusals() {
        expectRefused(state(.continuous, damage: 50), .notOnDemand)
        expectRefused(state(.reset, damage: 50), .notOnDemand)
        expectRefused(state(.onDemand), .shieldsFull)
        expectRefused(state(.onDemand, damage: 500), .destroyed)

        var empty = state(.onDemand, damage: 50)
        #expect(empty.playerShip.energy.draw(100 - ShieldClass.onDemandCost + 1) == nil)
        expectRefused(empty, .energy(.insufficientEnergy))

        var docked = state(.onDemand, damage: 50)
        docked.dock(at: station)
        expectRefused(docked, .docked)

        var paused = state(.onDemand, damage: 50)
        paused.togglePause()
        expectRefused(paused, .paused)
    }

    @Test("Only the on-demand class draws energy")
    func energyDraw() {
        for shieldClass in [ShieldClass.continuous, .reset] {
            var state = state(shieldClass, damage: 100)
            #expect(state.playerShip.energy.draw(100) == nil)
            // Six seconds: past both classes' waits, with every generated point still in the battery.
            state = Simulation.advance(state, ticks: 360)
            #expect(state.playerShip.health.shields > 0)
            #expect(abs(state.playerShip.energy.charge - 60) < 1e-9)
        }
    }

    // MARK: Undocking

    @Test("After undocking, shields of every class absorb nothing until they are online", arguments: ShieldClass.allCases)
    func offlineAfterUndocking(shieldClass: ShieldClass) {
        var state = undocked(state(shieldClass))
        #expect(state.playerShip.health.shieldsOfflineRemaining == ShieldClass.onlineDelayTicks)
        state = Simulation.advance(state, ticks: ShieldClass.onlineDelayTicks - 1)
        state.damage(10)
        #expect(state.playerShip.health.shields == 100 && state.playerShip.armour.current == 90)
        state = Simulation.advance(state, ticks: 1)
        state.damage(10)
        #expect(state.playerShip.health.shields == 90 && state.playerShip.armour.current == 90)
    }

    @Test("Continuous shields neither recharge nor count their delay down while offline")
    func continuousOffline() {
        let hit = undocked(state(.continuous, damage: 50))
        let online = ShieldClass.onlineDelayTicks
        #expect(health(hit, after: online).rechargeDelayRemaining == ShipHealth.rechargeDelayTicks)
        #expect(health(hit, after: online + ShipHealth.rechargeDelayTicks).shields == 50)
        #expect(health(hit, after: online + ShipHealth.rechargeDelayTicks + 1).shields > 50)
    }

    @Test("The reset wait starts counting once the shields are online")
    func resetOffline() {
        let depleted = undocked(state(.reset, damage: 100))
        let refill = ShieldClass.onlineDelayTicks + ShieldClass.resetWaitTicks + 1
        #expect(health(depleted, after: refill - 1).shields == 0)
        #expect(health(depleted, after: refill).shields == 100)
    }

    @Test("On-demand regeneration is refused until the shields are online, and its cooldown stands still")
    func onDemandOffline() {
        var state = undocked(state(.onDemand, damage: 50))
        expectRefused(state, .shieldsOffline)
        state = Simulation.advance(state, ticks: ShieldClass.onlineDelayTicks - 1)
        expectRefused(state, .shieldsOffline)
        state = Simulation.advance(state, ticks: 1)
        #expect(state.regenerateShields() == nil)
        state = undocked(state)
        #expect(
            health(state, after: ShieldClass.onlineDelayTicks).cooldownRemaining
                == ShieldClass.onDemandCooldownTicks
        )
    }

    @Test("Every undocking takes the shields offline: leaving and a new order, but no order in flight")
    func whatTakesShieldsOffline() {
        var flying = SimulationState()
        flying.setOrder(to: Vector2(x: 500, y: 0))
        flying.undock()
        #expect(flying.playerShip.health.shieldsOfflineRemaining == 0)

        var ordered = SimulationState()
        ordered.dock(at: station)
        ordered.setOrder(to: Vector2(x: 500, y: 0))
        #expect(ordered.playerShip.health.shieldsOfflineRemaining == ShieldClass.onlineDelayTicks)
    }

    // MARK: Docked, jumping, paused

    @Test("Docked, the reset wait and the cooldown run on")
    func docked() {
        var depleted = state(.reset, damage: 100)
        depleted.dock(at: station)
        #expect(health(depleted, after: ShieldClass.resetWaitTicks + 1).shields == 100)

        var cooling = state(.onDemand, damage: 50)
        #expect(cooling.regenerateShields() == nil)
        cooling.dock(at: station)
        #expect(health(cooling, after: 100).cooldownRemaining == ShieldClass.onDemandCooldownTicks - 100)
    }

    @Test("During a jump the timers run and on-demand regeneration works")
    func jumping() throws {
        let galaxy = try GalaxyMap.load()
        for shieldClass in ShieldClass.allCases {
            var state = state(shieldClass, damage: 100)
            state.playerShip.position = Vector2(x: Jump.jumpRadius + 100, y: 0)
            #expect(state.setJumpOrder(to: 1, galaxy: galaxy, reduceMotion: false) == nil)
            while !state.isJumpTransitioning { state = Simulation.advance(state, ticks: 1) }
            let before = state.playerShip.health
            if shieldClass == .onDemand { #expect(state.regenerateShields() == nil) }
            state = Simulation.advance(state, ticks: 30)
            #expect(state.isJumpTransitioning)
            let after = state.playerShip.health
            switch shieldClass {
            case .continuous: #expect(after.rechargeDelayRemaining == max(0, before.rechargeDelayRemaining - 30))
            case .reset: #expect(after.resetWaitRemaining == before.resetWaitRemaining - 30)
            case .onDemand: #expect(after.cooldownRemaining == ShieldClass.onDemandCooldownTicks - 30)
            }
        }
    }

    @Test("Paused, no shield timer moves", arguments: ShieldClass.allCases)
    func paused(shieldClass: ShieldClass) {
        for start in [state(shieldClass, damage: 100), undocked(state(shieldClass, damage: 100))] {
            var state = start
            state.togglePause()
            #expect(health(state, after: 1_000) == start.playerShip.health)
        }
    }

    // MARK: Determinism

    @Test("One call, tick by tick and explicit input give bit-identical shields", arguments: ShieldClass.allCases)
    func determinism(shieldClass: ShieldClass) {
        let start = undocked(state(shieldClass, damage: 100))
        let once = Simulation.advance(start, ticks: 700)
        var stepped = start
        for _ in 0..<700 { stepped = Simulation.advance(stepped, ticks: 1) }
        #expect(bits(once) == bits(stepped))
        let input = Simulation.advance(start, ticks: 700, input: .neutral)
        #expect(bits(input.playerShip.health) == bits(once.playerShip.health))
    }
}
