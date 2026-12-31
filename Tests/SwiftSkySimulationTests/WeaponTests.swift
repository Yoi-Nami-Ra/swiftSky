import Testing

@testable import SwiftSkySimulation

/// The gun, the shots in flight and their hits (SKY-60).
@Suite("Weapons and projectiles")
struct WeaponTests {
    private let station = DockTarget(bodyIndex: 1, centre: .zero, dockingRadius: 100)
    private let player = ShipID(rawValue: 1)

    private func ship(
        at position: Vector2 = .zero, velocity: Vector2 = .zero, heading: Double = 0, weapon: Weapon = .lightCannon
    ) -> Ship {
        var ship = Ship(position: position, velocity: velocity, heading: heading, angularVelocity: 0)
        ship.gun = Gun(weapon: weapon)
        return ship
    }

    private func firing(_ ship: Ship) -> SimulationState {
        var state = SimulationState(tickCount: 0, ship: ship)
        #expect(state.setFiring(true) == true)
        return state
    }

    /// A state with one shot of `damage` in flight, not the player's, and a target ship at `target`.
    private func shot(
        from position: Vector2, velocity: Vector2, damage: Double = 10, target: Vector2, ticks: Int = 90
    ) -> SimulationState {
        var state = SimulationState(tickCount: 0, ship: ship(at: Vector2(x: 0, y: 50_000)))
        state.insertShip(ship(at: target))
        state.projectiles.add(Projectile(
            shooter: ShipID(rawValue: 99), position: position, velocity: velocity, damage: damage,
            damageType: .energy, ticksRemaining: ticks
        ))
        return state
    }

    private func weapon(interval: Int = 1, lifetime: Int = 1_000, cost: Double = 0) -> Weapon {
        Weapon(
            fireIntervalTicks: interval, projectileSpeed: 600, lifetimeTicks: lifetime, damage: 10,
            damageType: .energy, energyCost: cost
        )
    }

    private func health(_ state: SimulationState, ship id: UInt64 = 2) -> ShipHealth? {
        state.ship(withID: ShipID(rawValue: id))?.health
    }

    // MARK: Data

    @Test("The launch ship's gun")
    func launchGun() {
        let gun = Ship().gun
        #expect(gun.weapon == .lightCannon && !gun.isFiring && gun.cooldownRemaining == 0)
        #expect(gun.weapon.fireIntervalTicks == 15 && gun.weapon.lifetimeTicks == 90)
        #expect(gun.weapon.projectileSpeed == 600 && gun.weapon.damage == 10)
        #expect(gun.weapon.energyCost == 1 && gun.weapon.damageType == .kinetic)
    }

    @Test("Unusable weapon values become zero, and an interval or lifetime at least one tick")
    func sanitising() {
        for bad in [-1, .infinity, .nan] as [Double] {
            let weapon = Weapon(
                fireIntervalTicks: -3, projectileSpeed: bad, lifetimeTicks: 0, damage: bad,
                damageType: .kinetic, energyCost: bad
            )
            #expect(weapon.fireIntervalTicks == 1 && weapon.lifetimeTicks == 1)
            #expect(weapon.projectileSpeed == 0 && weapon.damage == 0 && weapon.energyCost == 0)
        }
    }

    // MARK: Firing

    @Test("The gun fires on the first tick and then once per interval")
    func fireRate() {
        var state = firing(ship())
        var shotTicks: [Int] = []
        for tick in 1...60 {
            let before = state.projectiles.count
            state = Simulation.advance(state, ticks: 1)
            if state.projectiles.count > before { shotTicks.append(tick) }
        }
        #expect(shotTicks == [1, 16, 31, 46])
    }

    @Test("Releasing and pulling the trigger again does not beat the fire rate")
    func triggerDoesNotResetTheInterval() {
        var state = Simulation.advance(firing(ship()), ticks: 1)
        state.setFiring(false)
        state = Simulation.advance(state, ticks: 5)
        state.setFiring(true)
        #expect(Simulation.advance(state, ticks: 9).projectiles.count == 1)
        #expect(Simulation.advance(state, ticks: 10).projectiles.count == 2)
    }

    @Test("A gun that is not firing makes no shots")
    func notFiring() {
        #expect(Simulation.advance(SimulationState(), ticks: 100).projectiles.count == 0)
    }

    @Test("A shot starts at the muzzle, along the heading, with the ship's velocity added")
    func shotMotion() {
        let start = ship(at: Vector2(x: 100, y: 50), velocity: Vector2(x: 60, y: -30), heading: .pi / 2)
        let fired = Simulation.advance(firing(start), ticks: 1)
        let shot = fired.projectiles[0]
        #expect(shot.shooter == player)
        #expect(abs(shot.position.x - 101) < 1e-9 && abs(shot.position.y - 69.5) < 1e-9)
        #expect(abs(shot.velocity.x - 60) < 1e-9 && abs(shot.velocity.y - 570) < 1e-9)

        // Straight on, whatever the ship does next.
        let later = Simulation.advance(fired, ticks: 30, input: ControlInput(thrust: 1, turn: 1)).projectiles[0]
        #expect(later.velocity == shot.velocity)
        #expect(abs(later.position.x - 131) < 1e-6 && abs(later.position.y - 354.5) < 1e-6)
    }

    @Test("A shot is gone after its lifetime")
    func lifetime() {
        var state = Simulation.advance(firing(ship()), ticks: 1)
        state.setFiring(false)
        let last = Simulation.advance(state, ticks: 89)
        #expect(last.projectiles.count == 1)
        #expect(abs(last.projectiles[0].position.x - 910) < 1e-6)
        let gone = Simulation.advance(state, ticks: 90)
        #expect(gone.projectiles == ProjectilePool())
    }

    @Test("Every shot costs its energy, and without enough of it none is fired")
    func energyCost() {
        var start = ship(weapon: weapon(interval: 15, cost: 40))
        start.energy = ShipEnergy(outputPerSecond: 0, charge: 100)
        let state = Simulation.advance(firing(start), ticks: 100)
        #expect(state.projectiles.count == 2)
        #expect(state.playerShip.energy.charge == 20)
        #expect(state.playerShip.gun.isFiring)

        // The generator catches up, and the gun fires again by itself.
        var charging = start
        charging.energy = ShipEnergy(outputPerSecond: 40, charge: 0)
        #expect(Simulation.advance(firing(charging), ticks: 59).projectiles.count == 0)
        #expect(Simulation.advance(firing(charging), ticks: 62).projectiles.count == 1)
    }

    @Test("The starting ship can fire without pause")
    func sustainedFire() {
        let state = Simulation.advance(firing(ship()), ticks: 6_000)
        #expect(state.projectiles.count == 6)
        #expect(state.playerShip.energy.charge > 99)
    }

    @Test("A full pool fires nothing, costs nothing and fires again once there is room")
    func poolLimit() {
        let state = Simulation.advance(firing(ship(weapon: weapon(lifetime: 300, cost: 0.25))), ticks: 256)
        #expect(state.projectiles.count == ProjectilePool.capacity)
        #expect(state.playerShip.gun.cooldownRemaining == 1)

        var full = state
        full.playerShip.energy = ShipEnergy(outputPerSecond: 0, charge: 50)
        full = Simulation.advance(full, ticks: 40)
        #expect(full.projectiles.count == ProjectilePool.capacity)
        #expect(full.playerShip.energy.charge == 50)

        // The first shot, fired on tick 1, is gone on tick 301.
        full = Simulation.advance(full, ticks: 5)
        #expect(full.projectiles.count == ProjectilePool.capacity)
        #expect(full.playerShip.energy.charge == 49.75)
    }

    @Test("The pool can hold 200 shots, and a full ship table firing the launch gun fits")
    func capacity() {
        let perShip = Weapon.lightCannon.lifetimeTicks / Weapon.lightCannon.fireIntervalTicks
        #expect(ProjectilePool.capacity >= max(200, ShipTable.capacity * perShip))
    }

    @Test("A destroyed ship does not fire")
    func destroyedShooter() {
        var state = firing(ship())
        state.damage(500)
        #expect(Simulation.advance(state, ticks: 60).projectiles.count == 0)
    }

    // MARK: Hits

    @Test("The player's shots hit a ship ahead: shields first, then armour and hull, with every hit recorded")
    func hits() throws {
        var state = firing(ship())
        state.insertShip(ship(at: Vector2(x: 300, y: 0)))
        // The first shot flies 260 units from the muzzle to the circle, 26 ticks after tick 1.
        #expect(Simulation.advance(state, ticks: 26).projectiles.hitCount == 0)
        state = Simulation.advance(state, ticks: 27)
        #expect(state.projectiles.hitCount == 1)
        let hit = try #require(state.projectiles.hit(0))
        #expect(hit.tick == 27 && hit.shooter == player && hit.target == ShipID(rawValue: 2))
        #expect(abs(hit.position.x - 280) < 1e-6 && hit.position.y == 0)
        #expect(hit.velocity == Vector2(x: 600, y: 0))
        #expect(hit.damage == 10 && hit.damageType == .kinetic && hit.absorbedByShields == 10)
        #expect(health(state)?.shields == 90 && health(state)?.hull == 100)

        // Between 20 and 30 hits destroy it, by how many the armour stops (SKY-121); the wreck
        // leaves the table and drops its loot (SKY-64), and later shots pass through both.
        state = Simulation.advance(state, ticks: 600)
        #expect(health(state) == nil)
        #expect(state.loot.count == 1)
        #expect(state.loot[0].isCredits)
        #expect((20...30).contains(state.projectiles.hitCount))
        #expect(state.projectiles.count == 6)
        let last = try #require(state.projectiles.hit(state.projectiles.hitCount - 1)?.outcome)
        #expect(last.absorbedByShields == 0 && last.absorbedByArmour < 10)
        #expect(state.playerShip.health == .launch)
    }

    @Test("A hit tells how much the shields absorbed when it goes through them")
    func partlyAbsorbed() {
        var state = shot(from: .zero, velocity: Vector2(x: 600, y: 0), damage: 230, target: Vector2(x: 25, y: 0))
        state = Simulation.advance(state, ticks: 1)
        #expect(state.projectiles.hit(0)?.absorbedByShields == 100)
        #expect(state.projectiles.hit(0)?.outcome.absorbedByArmour == 100)
        #expect(state.projectiles.hit(0)?.damageType == .energy)
        #expect(health(state)?.shields == 0 && health(state)?.hull == 70)
    }

    @Test("The circle's edge counts, just outside it does not", arguments: [(20.0, 1), (20.001, 0), (-20, 1), (-20.001, 0)])
    func circleEdge(y: Double, hits: UInt64) {
        let state = shot(from: Vector2(x: -100, y: y), velocity: Vector2(x: 600, y: 0), target: .zero)
        #expect(Simulation.advance(state, ticks: 30).projectiles.hitCount == hits)
    }

    @Test("A shot too fast to stop inside the circle still hits, and hits the nearer of two ships")
    func fastShot() {
        var state = shot(from: .zero, velocity: Vector2(x: 60_000, y: 0), target: Vector2(x: 700, y: 0))
        state.insertShip(ship(at: Vector2(x: 300, y: 0)))
        state = Simulation.advance(state, ticks: 1)
        #expect(state.projectiles.hitCount == 1)
        #expect(state.projectiles.hit(0)?.target == ShipID(rawValue: 3))
        #expect(health(state)?.shields == 100)
    }

    @Test("A ship flying fast through a shot is hit")
    func fastShip() {
        var state = shot(from: .zero, velocity: .zero, target: Vector2(x: 0, y: 9_000))
        state.playerShip = ship(at: Vector2(x: -300, y: 0), velocity: Vector2(x: 36_000, y: 0))
        state = Simulation.advance(state, ticks: 1)
        #expect(state.playerShip.position.x == 300)
        #expect(state.projectiles.hit(0)?.target == player)
        #expect(state.playerShip.health.shields == 90)
    }

    @Test("A shot hits on its last tick, and not after it")
    func hitOnTheLastTick() {
        func hits(ticks: Int) -> UInt64 {
            let state = shot(from: .zero, velocity: Vector2(x: 600, y: 0), target: Vector2(x: 115, y: 0), ticks: ticks)
            return Simulation.advance(state, ticks: 30).projectiles.hitCount
        }
        #expect(hits(ticks: 9) == 0)
        #expect(hits(ticks: 10) == 1)
    }

    @Test("A ship is never hit by its own shot, even when it overtakes it")
    func ownShot() {
        var state = Simulation.advance(firing(ship()), ticks: 1)
        state.setFiring(false)
        state.playerShip.velocity = Vector2(x: 2_000, y: 0)
        state = Simulation.advance(state, ticks: 60)
        #expect(state.projectiles.hitCount == 0 && state.projectiles.count == 1)
    }

    @Test("Only the latest hits are kept, under numbers that never change")
    func hitHistory() {
        var pool = ProjectilePool()
        for number in 0..<40 {
            pool.record(ProjectileHit(
                tick: UInt64(number), shooter: player, target: player, position: .zero, velocity: .zero,
                damage: 1, damageType: .kinetic, outcome: DamageOutcome()
            ))
        }
        #expect(pool.hitCount == 40)
        #expect(pool.hit(7) == nil && pool.hit(40) == nil)
        #expect(pool.hit(8)?.tick == 8 && pool.hit(39)?.tick == 39)
    }

    // MARK: Docked, jumping, paused

    @Test("Docking stops the gun, which cannot fire again until after undocking")
    func dockedGun() {
        var state = Simulation.advance(firing(ship()), ticks: 20)
        state.dock(at: station)
        #expect(!state.playerShip.gun.isFiring)
        #expect(state.setFiring(true) == false)
        #expect(state.setFiring(false) == true)
        // The shots in flight fly on and expire.
        #expect(Simulation.advance(state, ticks: 20).projectiles.count == 2)
        #expect(Simulation.advance(state, ticks: 100).projectiles.count == 0)
        #expect(Simulation.advance(state, ticks: 100, input: .neutral).projectiles.count == 0)
        state.undock()
        #expect(!state.playerShip.gun.isFiring)
        #expect(state.setFiring(true) == true)
    }

    @Test("Shots pass through a docked ship and can hit another behind it")
    func dockedTarget() {
        var state = shot(from: Vector2(x: -100, y: 0), velocity: Vector2(x: 600, y: 0), target: Vector2(x: 60, y: 0))
        state.playerShip = ship()
        state.dock(at: station)
        state = Simulation.advance(state, ticks: 60)
        #expect(state.playerShip.health == .launch)
        #expect(state.projectiles.hitCount == 1 && health(state)?.shields == 90)
    }

    @Test("After undocking a hit goes past the offline shields")
    func undockedTarget() {
        var state = SimulationState(tickCount: 0, ship: ship())
        state.dock(at: station)
        state.undock()
        state.projectiles.add(Projectile(
            shooter: ShipID(rawValue: 99), position: state.playerShip.position, velocity: .zero, damage: 10,
            damageType: .kinetic, ticksRemaining: 5
        ))
        state = Simulation.advance(state, ticks: 1)
        #expect(state.projectiles.hit(0)?.absorbedByShields == 0)
        #expect(state.playerShip.armour.current == 90 && state.playerShip.health.shields == 100)
    }

    @Test("A jump: the gun fires while aligning, stops for the transition, and no shot arrives")
    func jump() throws {
        var state = firing(ship(at: Vector2(x: Jump.jumpRadius + 100, y: 0), heading: 3))
        // On the ship from the start, so it hits in the transition, which protects nobody.
        #expect(state.setJumpOrder(to: 1, galaxy: try GalaxyMap.load(), reduceMotion: false) == nil)
        state = Simulation.advance(state, ticks: 1)
        #expect(state.projectiles.count == 1)
        while !state.isJumpTransitioning { state = Simulation.advance(state, ticks: 1) }
        #expect(!state.playerShip.gun.isFiring)
        #expect(state.setFiring(true) == false)
        let shots = state.projectiles.count
        #expect(shots > 0)
        state.projectiles.add(Projectile(
            shooter: ShipID(rawValue: 99), position: state.playerShip.position, velocity: .zero, damage: 10,
            damageType: .kinetic, ticksRemaining: 5
        ))
        state = Simulation.advance(state, ticks: 1)
        #expect(state.projectiles.count == shots)
        #expect(state.projectiles.hitCount == 1 && state.playerShip.health.shields == 90)

        while state.isJumpTransitioning { state = Simulation.advance(state, ticks: 1) }
        #expect(state.currentSystemIndex == 1)
        #expect(state.projectiles.count == 0)
        #expect(state.projectiles.hitCount == 1 && state.projectiles.hit(0) == nil)
        #expect(state.setFiring(true) == true)
    }

    @Test("Paused, shots and the gun hold; a trigger change is kept for the resume")
    func paused() {
        var state = Simulation.advance(firing(ship()), ticks: 20)
        state.togglePause()
        let held = state
        state = Simulation.advance(state, ticks: 500)
        state = Simulation.advance(state, ticks: 500, input: .neutral)
        #expect(state == held)
        #expect(state.setFiring(false) == true)
        state.togglePause()
        #expect(Simulation.advance(state, ticks: 30).projectiles.count == 2)
    }

    @Test("Selecting another ship stops the old one's gun")
    func selectingAnotherShip() throws {
        var state = firing(ship())
        let other = try state.insertShip(ship(at: Vector2(x: 0, y: 500))).get()
        #expect(state.selectPlayerShip(other) == true)
        #expect(state.ship(withID: player)?.gun.isFiring == false)
        #expect(Simulation.advance(state, ticks: 30).projectiles.count == 0)
    }

    // MARK: Determinism and storage

    /// A fight on the move: the player fires at a ship while another shot is under way to the player.
    private func fight() -> SimulationState {
        var state = firing(ship(velocity: Vector2(x: 13.7, y: -4.1), heading: 0.1))
        state.insertShip(ship(at: Vector2(x: 400, y: 30)))
        state.setOrder(to: Vector2(x: 900, y: 120))
        state.projectiles.add(Projectile(
            shooter: ShipID(rawValue: 2), position: Vector2(x: 400, y: 30), velocity: Vector2(x: -300, y: -23),
            damage: 7.3, damageType: .energy, ticksRemaining: 200
        ))
        return state
    }

    @Test("One call and tick by tick give the same fight bit for bit")
    func determinism() {
        let once = Simulation.advance(fight(), ticks: 700)
        #expect(once.projectiles.hitCount > 0)
        var stepped = fight()
        for _ in 0..<700 { stepped = Simulation.advance(stepped, ticks: 1) }
        #expect(once == stepped && bits(once) == bits(stepped))

        let input = ControlInput(thrust: 0.4, turn: 0.2)
        let held = Simulation.advance(fight(), ticks: 300, input: input)
        var heldStepped = fight()
        for _ in 0..<300 { heldStepped = Simulation.advance(heldStepped, ticks: 1, input: input) }
        #expect(held == heldStepped && bits(held) == bits(heldStepped))
    }

    @Test("A copy of the state keeps its own shots")
    func copies() {
        let start = Simulation.advance(fight(), ticks: 20)
        let copy = start
        var state = start
        state.unshareStorage()
        #expect(state == start)
        var pose = ShipPose(state.playerShip)
        Simulation.advance(&state, ticks: 200, previousPose: &pose)
        #expect(start == copy && state != start)
    }
}
