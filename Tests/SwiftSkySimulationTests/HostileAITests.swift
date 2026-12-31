import Foundation
import Testing

@testable import SwiftSkySimulation

/// The hostile lone raider (SKY-63): patrol, approach, attack and flee as explicit
/// deterministic transitions, the docked player left alone, other ships stepped and
/// their guns ticked, and no hostile in a loaded game.
@Suite("Hostile AI")
struct HostileAITests {
    private func stateWithHostile(
        at position: Vector2 = Vector2(x: 900, y: 0)
    ) -> (SimulationState, ShipID) {
        var state = SimulationState()
        guard case .success(let id) = state.spawnHostile(at: position) else {
            fatalError("hostile was not spawned")
        }
        return (state, id)
    }

    /// A ship with the given health, armour and internal damage, for the flee edges.
    private func ship(
        hull: Double, shields: Double, armour: Double, internalDamage: Double = 0
    ) -> Ship {
        var ship = Ship()
        ship.health = ShipHealth(
            hull: hull, shields: shields, shieldClass: .continuous,
            rechargeDelayRemaining: 0, shieldsOfflineRemaining: 0,
            resetWaitRemaining: 0, cooldownRemaining: 0
        )
        ship.armour = ShipArmour(current: armour)
        ship.internalDamage.add(internalDamage, to: .engine)
        return ship
    }

    @Test("A spawned hostile patrols, is the only other ship and faces the player")
    func spawn() {
        let (state, id) = stateWithHostile(at: Vector2(x: 5_000, y: 0))
        #expect(state.hostileState(of: id) == .patrol)
        #expect(state.otherShips.count == 1)
        #expect(state.otherShips[0].id == id)
        #expect(state.otherShips[0].isHostile)
        #expect(state.ship(withID: id)?.heading == .pi)

        let flown = Simulation.advance(state, ticks: 600)
        #expect(flown.hostileState(of: id) == .patrol)
        #expect(flown.ship(withID: id)?.position != Vector2(x: 5_000, y: 0))
        #expect(flown.playerShip.health == .launch)
        #expect(flown.projectiles.count == 0)
    }

    @Test("Within detection range the hostile approaches, then attacks and hits the player")
    func approachAndAttack() {
        var (state, id) = stateWithHostile()
        state = Simulation.advance(state, ticks: 1)
        #expect(state.hostileState(of: id) == .approach)

        state = Simulation.advance(state, ticks: 600)
        #expect(state.hostileState(of: id) == .attack)
        #expect(state.projectiles.hitCount > 0)
        #expect(state.playerShip.health.shields < ShipHealth.defaultShields
            || state.playerShip.health.hull < ShipHealth.defaultHull)
    }

    @Test("Spawned at firing distance, the hostile attacks and its shots land")
    func attackAtFiringDistance() {
        var (state, id) = stateWithHostile(at: Vector2(x: HostilePilot.firingDistance, y: 0))
        state = Simulation.advance(state, ticks: 180)
        #expect(state.hostileState(of: id) == .attack)
        #expect(state.projectiles.hitCount > 0)
    }

    @Test("A minute into the fight the raider still holds firing distance and fires")
    func attackSustained() {
        var (state, id) = stateWithHostile()
        // A player who cannot be destroyed inside the minute, so the fight runs its
        // full length instead of ending with the target.
        state.playerShip.health = ShipHealth(
            hull: 100_000, shields: 100_000, shieldClass: .continuous,
            rechargeDelayRemaining: 0, shieldsOfflineRemaining: 0,
            resetWaitRemaining: 0, cooldownRemaining: 0
        )
        state = Simulation.advance(state, ticks: 3_300)
        #expect(state.hostileState(of: id) == .attack)
        let hitsBefore = state.projectiles.hitCount
        var firingTicks = 0
        for _ in 0..<300 {
            state = Simulation.advance(state, ticks: 1)
            // The hostile is the first insert, in slot 1 beside the player in slot 0.
            if state.ships[1].gun.isFiring { firingTicks += 1 }
        }
        #expect(state.hostileState(of: id) == .attack)
        #expect(firingTicks > 150)
        #expect(state.projectiles.hitCount > hitsBefore)
    }

    @Test("Against a player flying a gentle curve the raider keeps firing")
    func attackMovingPlayer() {
        var (state, id) = stateWithHostile()
        // A player who cannot be destroyed inside the run, so the fight runs its
        // full length instead of ending with the target.
        state.playerShip.health = ShipHealth(
            hull: 100_000, shields: 100_000, shieldClass: .continuous,
            rechargeDelayRemaining: 0, shieldsOfflineRemaining: 0,
            resetWaitRemaining: 0, cooldownRemaining: 0
        )
        // The player flies at 150 units per second, turning at 0.05 rad/s: heading
        // and velocity rotate together each tick. The small acceleration the raider
        // needs to keep up must not hold it in correction, facing away from its aim:
        // with correction thresholds of 20/5 it almost never fired in this run.
        var heading = 0.0
        var firingTicks = 0
        var hitsBefore: UInt64 = 0
        for tick in 0..<5_400 {
            heading += 0.05 * FixedTimestep.tickDuration
            state.playerShip.heading = heading
            state.playerShip.velocity = Vector2(x: cos(heading) * 150, y: sin(heading) * 150)
            if tick == 1_200 { hitsBefore = state.projectiles.hitCount }
            state = Simulation.advance(state, ticks: 1)
            // The hostile is the first insert, in slot 1 beside the player in slot 0.
            if tick >= 4_800, state.ships[1].gun.isFiring { firingTicks += 1 }
        }
        #expect(state.hostileState(of: id) == .attack)
        #expect(firingTicks > 300)
        #expect(state.projectiles.hitCount > hitsBefore)
    }

    @Test("Losing the player beyond the lose range returns the hostile to patrol")
    func loseTarget() {
        var (state, id) = stateWithHostile()
        state = Simulation.advance(state, ticks: 1)
        #expect(state.hostileState(of: id) == .approach)
        state.playerShip.position = Vector2(x: 10_000, y: 0)
        state = Simulation.advance(state, ticks: 1)
        #expect(state.hostileState(of: id) == .patrol)
    }

    @Test("A docked player is neither targeted nor attacked")
    func dockedPlayer() {
        var (state, id) = stateWithHostile(at: Vector2(x: 400, y: 0))
        state.docked = DockTarget(bodyIndex: 0, centre: .zero, dockingRadius: 100)
        state = Simulation.advance(state, ticks: 600)
        #expect(state.hostileState(of: id) == .patrol)
        #expect(state.projectiles.count == 0)
        #expect(state.playerShip.health == .launch)
    }

    @Test("Flee needs shields down and hull, armour or internal damage past its threshold")
    func fleeThresholds() {
        let hullEdge = HostilePilot.fleeHullFraction * ShipHealth.defaultHull
        let armourEdge = HostilePilot.fleeArmourFraction * ShipArmour.defaultFull
        // Shields still holding: never flee, however low the hull.
        #expect(!HostilePilot.shouldFlee(ship(hull: 1, shields: 1, armour: 0)))
        // Shields down, everything else sound: no flee.
        #expect(!HostilePilot.shouldFlee(ship(hull: hullEdge + 1, shields: 0, armour: armourEdge + 1)))
        // Each threshold, exactly at it, with shields down.
        #expect(HostilePilot.shouldFlee(ship(hull: hullEdge, shields: 0, armour: ShipArmour.defaultFull)))
        #expect(HostilePilot.shouldFlee(ship(hull: ShipHealth.defaultHull, shields: 0, armour: armourEdge)))
        #expect(HostilePilot.shouldFlee(ship(
            hull: ShipHealth.defaultHull, shields: 0, armour: ShipArmour.defaultFull,
            internalDamage: HostilePilot.fleeInternalDamage
        )))
    }

    @Test("A fleeing hostile burns away, leaves the table and its ID is not reused")
    func fleeAndDespawn() {
        var (state, id) = stateWithHostile(at: Vector2(x: 400, y: 0))
        // The hostile is the first insert, in slot 1 beside the player in slot 0.
        state.ships[1].health = ShipHealth(
            hull: 10, shields: 0, shieldClass: .continuous,
            rechargeDelayRemaining: 0, shieldsOfflineRemaining: 0,
            resetWaitRemaining: 0, cooldownRemaining: 0
        )
        state = Simulation.advance(state, ticks: 1)
        #expect(state.hostileState(of: id) == .flee)

        state = Simulation.advance(state, ticks: 3_600)
        #expect(state.ship(withID: id) == nil)
        #expect(state.otherShips.count == 0)
        guard case .success(let next) = state.spawnHostile(at: Vector2(x: 5_000, y: 0)) else {
            Issue.record("second hostile was not spawned")
            return
        }
        #expect(next != id)
    }

    @Test("The same spawn and inputs replay bit-identically")
    func determinism() {
        let (state, _) = stateWithHostile()
        let first = Simulation.advance(state, ticks: 900)
        let second = Simulation.advance(state, ticks: 900)
        #expect(first == second)
    }

    @Test("A plain other ship drifts, recharges and fires its gun")
    func otherShipStepping() {
        var state = SimulationState()
        guard case .success(let id) = state.insertShip(Ship(
            position: Vector2(x: 300, y: 0), velocity: Vector2(x: 60, y: 0),
            heading: 0, angularVelocity: 0
        )) else {
            Issue.record("plain ship was not inserted")
            return
        }
        state.ships[1].health = ShipHealth(
            hull: 100, shields: 50, shieldClass: .continuous,
            rechargeDelayRemaining: 0, shieldsOfflineRemaining: 0,
            resetWaitRemaining: 0, cooldownRemaining: 0
        )
        state.ships[1].energy = ShipEnergy(charge: 50)
        state.ships[1].gun.isFiring = true

        state = Simulation.advance(state, ticks: 60)
        let ship = state.ship(withID: id)
        #expect(abs((ship?.position.x ?? 0) - 360) < 0.001)
        #expect(ship?.position.y == 0)
        #expect((ship?.health.shields ?? 0) > 50)
        #expect((ship?.energy.charge ?? 0) > 50)
        #expect(state.projectiles.count > 0)
    }

    @Test("A destroyed hostile does not fire")
    func destroyedHostile() {
        var (state, _) = stateWithHostile(at: Vector2(x: 400, y: 0))
        state.ships[1].health = ShipHealth(
            hull: 0, shields: 0, shieldClass: .continuous,
            rechargeDelayRemaining: 0, shieldsOfflineRemaining: 0,
            resetWaitRemaining: 0, cooldownRemaining: 0
        )
        state.ships[1].gun.isFiring = true
        state = Simulation.advance(state, ticks: 120)
        #expect(state.projectiles.count == 0)
    }

    @Test("Jump arrival leaves the hostile behind in the old system")
    func jumpArrival() {
        var (state, id) = stateWithHostile()
        state.arrive(in: 1, heading: 0)
        #expect(state.ship(withID: id) == nil)
        #expect(state.otherShips.count == 0)
    }

    @Test("Selecting the hostile's ship stands its pilot down")
    func selectHostileShip() {
        var (state, id) = stateWithHostile()
        let selected = state.selectPlayerShip(id)
        #expect(selected)
        #expect(state.playerShip.hostile == nil)
        #expect(state.hostileState(of: id) == nil)
    }

    @Test("A loaded game has no hostile, and the next ID is preserved")
    func hostileNotSaved() throws {
        let galaxy = try GalaxyMap.load()
        let commodities = try CommodityList.load()
        var (state, _) = stateWithHostile()
        state = Simulation.advance(state, ticks: 120)
        let data = try SavedGame(state, galaxy: galaxy, commodities: commodities).encoded()
        let loaded = try SavedGame.decode(data).state(galaxy: galaxy, commodities: commodities)
        #expect(loaded.otherShips.count == 0)
        #expect(loaded.nextShipID == state.nextShipID)
    }
}
