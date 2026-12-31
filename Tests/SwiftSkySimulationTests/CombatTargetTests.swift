import Testing

@testable import SwiftSkySimulation

/// Combat target selection (SKY-61): a tap on another ship selects it, a second tap orders
/// fire and a third stops it, a tap on the player's ship clears, and no ship under the tap
/// changes nothing — the move or dock order is the caller's then.
@Suite("Combat target")
struct CombatTargetTests {
    private func stateWithTarget(at position: Vector2 = Vector2(x: 190, y: 0)) -> (SimulationState, ShipID) {
        var state = SimulationState()
        guard case .success(let id) = state.insertShip(
            Ship(position: position, velocity: .zero, heading: 0, angularVelocity: 0)
        ) else { fatalError("target ship was not inserted") }
        return (state, id)
    }

    @Test("A tap on another ship selects it and does not fire")
    func select() {
        var (state, id) = stateWithTarget()
        #expect(state.tapCombatTarget(at: Vector2(x: 190, y: 0)) == .selected(id))
        #expect(state.combatTargetID == id)
        #expect(state.combatTarget?.position == Vector2(x: 190, y: 0))
        #expect(!state.playerShip.gun.isFiring)
    }

    @Test("The tap radius is inclusive, and outside it nothing is hit")
    func radius() {
        var (state, id) = stateWithTarget()
        let edge = Vector2(x: 190 + SimulationState.combatTapRadius, y: 0)
        #expect(state.tapCombatTarget(at: edge) == .selected(id))

        var (other, _) = stateWithTarget()
        let outside = Vector2(x: 190 + SimulationState.combatTapRadius + 1, y: 0)
        #expect(other.tapCombatTarget(at: outside) == nil)
        #expect(other.combatTargetID == nil)
    }

    @Test("Tapping the target again orders fire, and again stops it")
    func fireToggle() {
        var (state, id) = stateWithTarget()
        _ = state.tapCombatTarget(at: Vector2(x: 190, y: 0))
        #expect(state.tapCombatTarget(at: Vector2(x: 190, y: 0)) == .firingStarted(id))
        #expect(state.playerShip.gun.isFiring)
        #expect(state.tapCombatTarget(at: Vector2(x: 190, y: 0)) == .firingStopped(id))
        #expect(!state.playerShip.gun.isFiring)
        #expect(state.combatTargetID == id)
    }

    @Test("Selecting another ship stops firing until it is ordered")
    func reselectStopsFiring() {
        var (state, _) = stateWithTarget()
        let second = state.insertShip(
            Ship(position: Vector2(x: -190, y: 0), velocity: .zero, heading: 0, angularVelocity: 0)
        )
        guard case .success(let secondID) = second else {
            Issue.record("second ship was not inserted")
            return
        }
        _ = state.tapCombatTarget(at: Vector2(x: 190, y: 0))
        _ = state.tapCombatTarget(at: Vector2(x: 190, y: 0))
        #expect(state.playerShip.gun.isFiring)
        #expect(state.tapCombatTarget(at: Vector2(x: -190, y: 0)) == .selected(secondID))
        #expect(!state.playerShip.gun.isFiring)
    }

    @Test("Tapping the player's ship clears the target and stops firing")
    func clear() {
        var (state, id) = stateWithTarget()
        _ = state.tapCombatTarget(at: Vector2(x: 190, y: 0))
        _ = state.tapCombatTarget(at: Vector2(x: 190, y: 0))
        #expect(state.tapCombatTarget(at: .zero) == .cleared(id))
        #expect(state.combatTargetID == nil)
        #expect(!state.playerShip.gun.isFiring)
    }

    @Test("With no target, tapping the player's ship is no combat tap")
    func ownShipWithoutTarget() {
        var state = SimulationState()
        #expect(state.tapCombatTarget(at: .zero) == nil)
    }

    @Test("The nearest ship wins the tap")
    func nearest() {
        var (state, _) = stateWithTarget(at: Vector2(x: 100, y: 0))
        let nearer = state.insertShip(
            Ship(position: Vector2(x: 120, y: 0), velocity: .zero, heading: 0, angularVelocity: 0)
        )
        guard case .success(let nearerID) = nearer else {
            Issue.record("nearer ship was not inserted")
            return
        }
        #expect(state.tapCombatTarget(at: Vector2(x: 118, y: 0)) == .selected(nearerID))
    }

    @Test("A non-finite tap hits nothing and changes nothing")
    func nonFinite() {
        var (state, id) = stateWithTarget()
        _ = state.tapCombatTarget(at: Vector2(x: 190, y: 0))
        #expect(state.tapCombatTarget(at: Vector2(x: .nan, y: 0)) == nil)
        #expect(state.combatTargetID == id)
    }

    @Test("Removing the target clears the selection and stops firing")
    func removalClears() {
        var (state, id) = stateWithTarget()
        _ = state.tapCombatTarget(at: Vector2(x: 190, y: 0))
        _ = state.tapCombatTarget(at: Vector2(x: 190, y: 0))
        #expect(state.removeShip(id) == nil)
        #expect(state.combatTargetID == nil)
        #expect(!state.playerShip.gun.isFiring)
    }

    @Test("Arriving in another system clears the target left behind and stops firing")
    func jumpArrivalClears() {
        var (state, _) = stateWithTarget()
        _ = state.tapCombatTarget(at: Vector2(x: 190, y: 0))
        _ = state.tapCombatTarget(at: Vector2(x: 190, y: 0))
        #expect(state.playerShip.gun.isFiring)
        state.arrive(in: 1, heading: 0)
        #expect(state.combatTargetID == nil)
        #expect(state.combatTarget == nil)
        #expect(!state.playerShip.gun.isFiring)
    }

    @Test("A destroyed target clears on the tick it dies and is not fired on again")
    func destroyedClears() {
        var (state, _) = stateWithTarget()
        _ = state.tapCombatTarget(at: Vector2(x: 190, y: 0))
        _ = state.tapCombatTarget(at: Vector2(x: 190, y: 0))
        #expect(state.playerShip.gun.isFiring)
        // One heavy shot already in flight, not the player's, kills the target this tick.
        state.projectiles.add(Projectile(
            shooter: ShipID(rawValue: 99), position: Vector2(x: 165, y: 0),
            velocity: Vector2(x: 600, y: 0), damage: 1_000,
            damageType: .energy, ticksRemaining: 90
        ))
        state = Simulation.advance(state, ticks: 1)
        #expect(state.combatTargetID == nil)
        #expect(state.combatTarget == nil)
        #expect(!state.playerShip.gun.isFiring)
    }
}
