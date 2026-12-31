import Foundation
import Testing

@testable import SwiftSkySimulation

/// Destruction and loot (SKY-64): a ship at zero hull drops credits and its
/// surviving cargo as drifting canisters, pickup by flying over them is
/// atomic against the hold's capacity, canisters expire, and the player's
/// destruction returns to the docked checkpoint whole.
@Suite("Loot")
struct LootTests {
    /// A ship at `position` with the given hold, already at zero hull.
    private func wreck(
        at position: Vector2 = Vector2(x: 500, y: 0),
        velocity: Vector2 = .zero,
        hold: CargoHold = .launch
    ) -> Ship {
        var ship = Ship(
            position: position, velocity: velocity, heading: 0,
            angularVelocity: 0, hold: hold
        )
        ship.health = ShipHealth(
            hull: 0, shields: 0, shieldClass: .continuous,
            rechargeDelayRemaining: 0, shieldsOfflineRemaining: 0,
            resetWaitRemaining: 0, cooldownRemaining: 0
        )
        return ship
    }

    private func hold(_ entries: [(amount: Int, index: Int, size: Int)], capacity: Int = 40) -> CargoHold {
        var hold = CargoHold(capacity: capacity)
        for entry in entries {
            let rejection = hold.add(entry.amount, of: entry.index, size: entry.size)
            #expect(rejection == nil)
        }
        return hold
    }

    @Test("A destroyed ship drops credits and its surviving cargo, then leaves the table")
    func dropContents() {
        var state = SimulationState()
        // Three of commodity 0 loaded; one is destroyed through armour
        // penetration (SKY-121) before the ship dies, so only two can drop.
        var cargo = hold([(3, 0, 2), (4, 1, 1)])
        let lost = cargo.loseItem(at: 0)
        #expect(lost == 0)
        guard case .success(let id) = state.insertShip(wreck(hold: cargo)) else {
            Issue.record("ship was not inserted")
            return
        }
        state = Simulation.advance(state, ticks: 1)
        #expect(state.ship(withID: id) == nil)
        // The explosion is recorded for the renderer, where the ship died.
        #expect(state.explosions.count == 1)
        #expect(state.explosions.explosion(0)?.position == Vector2(x: 500, y: 0))
        #expect(state.explosions.explosion(0)?.tick == state.tickCount)
        // 0.6 s at the tick rate: how long the explosion shows, and how long
        // the platform layer waits before restoring after the player's death.
        #expect(ShipExplosion.durationTicks == 36)
        #expect(state.loot.count == 3)
        #expect(state.loot[0].isCredits)
        #expect(state.loot[0].amount == LootField.shipCredits)
        #expect(state.loot[1].commodityIndex == 0)
        #expect(state.loot[1].amount == 2)
        #expect(state.loot[1].size == 2)
        #expect(state.loot[2].commodityIndex == 1)
        #expect(state.loot[2].amount == 4)
        #expect(state.loot[2].size == 1)
    }

    @Test("A destroyed hostile drops the hostile credit amount")
    func hostileDrop() {
        var state = SimulationState()
        guard case .success = state.spawnHostile(at: Vector2(x: 500, y: 0)) else {
            Issue.record("hostile was not spawned")
            return
        }
        state.ships[1].health = ShipHealth(
            hull: 0, shields: 0, shieldClass: .continuous,
            rechargeDelayRemaining: 0, shieldsOfflineRemaining: 0,
            resetWaitRemaining: 0, cooldownRemaining: 0
        )
        state = Simulation.advance(state, ticks: 1)
        #expect(state.otherShips.count == 0)
        #expect(state.loot.count == 1)
        #expect(state.loot[0].amount == LootField.hostileCredits)
    }

    @Test("Canisters drift with the wreck's velocity and expire")
    func driftAndExpiry() {
        var state = SimulationState()
        _ = state.insertShip(wreck(velocity: Vector2(x: 60, y: -30)))
        state = Simulation.advance(state, ticks: 1)
        #expect(state.loot.count == 1)
        let start = state.loot[0].position
        state = Simulation.advance(state, ticks: 60)
        #expect(state.loot.count == 1)
        #expect(abs(state.loot[0].position.x - (start.x + 60)) < 0.001)
        #expect(abs(state.loot[0].position.y - (start.y - 30)) < 0.001)
        #expect(state.loot[0].velocity == Vector2(x: 60, y: -30))
        state = Simulation.advance(state, ticks: LootField.lifetimeTicks)
        #expect(state.loot.count == 0)
    }

    @Test("Flying over a canister collects its credits and cargo")
    func pickup() {
        var state = SimulationState()
        let creditsBefore = state.credits
        _ = state.insertShip(wreck(at: .zero, hold: hold([(2, 0, 2)])))
        // The drop tick collects nothing; the next tick the player, sitting
        // on the canisters, flies over them.
        state = Simulation.advance(state, ticks: 1)
        #expect(state.loot.count == 2)
        state = Simulation.advance(state, ticks: 1)
        #expect(state.loot.count == 0)
        #expect(state.credits == creditsBefore + LootField.shipCredits)
        #expect(state.playerShip.hold.amount(of: 0) == 2)
        #expect(state.playerShip.hold.used == 4)
    }

    @Test("A cargo canister that does not fit a full hold stays, whole")
    func pickupIntoFullHold() {
        var state = SimulationState()
        state.playerShip.hold = hold([(40, 1, 1)])
        _ = state.insertShip(wreck(at: .zero, hold: hold([(2, 0, 2)])))
        state = Simulation.advance(state, ticks: 2)
        // The credits were taken; the cargo canister is still drifting and
        // the hold is untouched.
        #expect(state.loot.count == 1)
        #expect(state.loot[0].commodityIndex == 0)
        #expect(state.loot[0].amount == 2)
        #expect(state.playerShip.hold.amount(of: 0) == 0)
        #expect(state.playerShip.hold.used == 40)
    }

    @Test("Near-full hold: what fits is taken, what does not stays unpartialed")
    func pickupIntoNearFullHold() {
        var state = SimulationState()
        // 37 of 40 used: 3 free. Two items of size 2 need 4 and stay; one
        // item of size 1 fits and is taken.
        state.playerShip.hold = hold([(37, 2, 1)])
        _ = state.insertShip(wreck(at: .zero, hold: hold([(2, 0, 2), (1, 1, 1)])))
        state = Simulation.advance(state, ticks: 2)
        #expect(state.playerShip.hold.amount(of: 1) == 1)
        #expect(state.playerShip.hold.amount(of: 0) == 0)
        #expect(state.loot.count == 1)
        #expect(state.loot[0].commodityIndex == 0)
        #expect(state.loot[0].amount == 2)
    }

    @Test("The field is bounded: a drop past capacity evicts the oldest")
    func capacityBound() {
        var state = SimulationState()
        // Fill the field with wrecks far away, one canister each, then one
        // more: the count stays at capacity and the oldest canister — the
        // first wreck's, at x 5,000 — is the one evicted.
        var inserted = 0
        while inserted <= LootField.capacity {
            _ = state.insertShip(wreck(at: Vector2(x: 5_000 + Double(inserted) * 100, y: 0)))
            state = Simulation.advance(state, ticks: 1)
            inserted += 1
        }
        #expect(state.loot.count == LootField.capacity)
        #expect(state.loot[0].position == Vector2(x: 5_100, y: 0))
        #expect(state.loot[state.loot.count - 1].position
            == Vector2(x: 5_000 + Double(LootField.capacity) * 100, y: 0))
    }

    @Test("Jump arrival clears the canisters and explosions left behind")
    func jumpArrivalClearsLoot() throws {
        let galaxy = try GalaxyMap.load()
        var state = SimulationState()
        state.playerShip.position = Vector2(x: Jump.jumpRadius + 1, y: 0)
        _ = state.insertShip(wreck(at: Vector2(x: 20_000, y: 20_000)))
        state = Simulation.advance(state, ticks: 1)
        #expect(state.loot.count == 1)
        #expect(state.explosions.count == 1)
        #expect(state.setJumpOrder(to: 1, galaxy: galaxy, reduceMotion: false) == nil)
        state = Simulation.advance(state, ticks: 1_200)
        #expect(state.jump == nil)
        #expect(state.currentSystemIndex == 1)
        #expect(state.loot.count == 0)
        #expect(state.explosions.explosion(0) == nil)
    }

    @Test("Player destruction ends the run and the checkpoint restores whole")
    func playerDestructionReturnsToCheckpoint() {
        var checkpoint = SimulationState(tickCount: 120)
        checkpoint.credits = 777
        checkpoint.playerShip.hold = hold([(5, 0, 1)])
        checkpoint.playerShip.position = Vector2(x: 10, y: 20)

        var state = checkpoint
        state = Simulation.advance(state, ticks: 600)
        state.credits = 5
        state.playerShip.hold = hold([(1, 1, 1)])
        state.setOrder(to: Vector2(x: 1_000, y: 0))
        state.playerShip.health = ShipHealth(
            hull: 0, shields: 0, shieldClass: .continuous,
            rechargeDelayRemaining: 0, shieldsOfflineRemaining: 0,
            resetWaitRemaining: 0, cooldownRemaining: 0
        )
        state = Simulation.advance(state, ticks: 1)
        #expect(state.playerDestroyed)
        #expect(state.autopilot.order == nil)
        // No orders or fire from a destroyed ship.
        let ordered = state.setOrder(to: Vector2(x: 0, y: 0))
        #expect(!ordered)
        let firing = state.setFiring(true)
        #expect(!firing)

        state.restoreCheckpoint(checkpoint)
        #expect(state == checkpoint)
        #expect(state.credits == 777)
        #expect(state.playerShip.hold.amount(of: 0) == 5)
        #expect(!state.playerDestroyed)
    }

    @Test("A destroyed player drops no loot of their own")
    func playerDropsNothing() {
        var state = SimulationState()
        state.playerShip.hold = hold([(5, 0, 1)])
        state.playerShip.health = ShipHealth(
            hull: 0, shields: 0, shieldClass: .continuous,
            rechargeDelayRemaining: 0, shieldsOfflineRemaining: 0,
            resetWaitRemaining: 0, cooldownRemaining: 0
        )
        state = Simulation.advance(state, ticks: 10)
        #expect(state.playerDestroyed)
        #expect(state.loot.count == 0)
        // The player's ship explodes too, once, however long the wreck sits.
        #expect(state.explosions.count == 1)
    }
}
