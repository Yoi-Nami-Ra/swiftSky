// Projectiles.swift — shots in flight and their hits (SKY-60): the fixed-capacity pool, the circle test
// and the per-tick rules `Simulation.advance` runs. The storage is array buffers like `ShipTable`'s, so
// a copy of the state stays small and no shot, hit or tick allocates.

#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

/// One shot in flight.
public struct Projectile: Sendable, Equatable {
    /// The ship that fired it, which it never hits.
    public let shooter: ShipID
    public internal(set) var position: Vector2
    public let velocity: Vector2
    public let damage: Double
    public let damageType: DamageType
    public internal(set) var ticksRemaining: Int
}

/// One shot that hit a ship: what drawing the hit (SKY-62) needs to know.
public struct ProjectileHit: Sendable, Equatable {
    /// The state's tick count after the tick of the hit.
    public let tick: UInt64
    public let shooter: ShipID
    public let target: ShipID
    /// Where the shot was when it touched the target's circle.
    public let position: Vector2
    /// The shot's velocity in the world, not relative to the target.
    public let velocity: Vector2
    public let damage: Double
    public let damageType: DamageType
    /// Where `damage` went: shields, armour, the hull and what is inside (SKY-121).
    public let outcome: DamageOutcome
    /// How much of `damage` the shields absorbed. The rest reached the ship behind them.
    public var absorbedByShields: Double { outcome.absorbedByShields }
}

/// The shots in flight, oldest first, and the latest hits.
public struct ProjectilePool: Sendable, Equatable {
    /// The most shots in flight. `ShipTable.capacity` ships firing `Weapon.lightCannon` without pause
    /// have 192. A gun that finds the pool full does not fire.
    public static let capacity = 256

    /// How many of the latest hits are kept.
    public static let hitCapacity = 32

    /// Always `capacity` long, and `nil` from `count` on, so equality is exact.
    private var shots: [Projectile?] = Array(repeating: nil, count: capacity)

    /// Hit number n is at n modulo `hitCapacity`, which is the array's length.
    private var hits: [ProjectileHit?] = Array(repeating: nil, count: hitCapacity)

    /// How many shots are in flight.
    public private(set) var count = 0

    /// How many hits there have been. Never goes down, so a reader that remembers it finds the new ones.
    public private(set) var hitCount: UInt64 = 0

    init() {}

    /// The shot at `index`, which must be in `0..<count`.
    public subscript(index: Int) -> Projectile { shots[index]! }

    /// Hit number `number`, counted from 0, or `nil` once it is no longer kept.
    public func hit(_ number: UInt64) -> ProjectileHit? {
        let kept = UInt64(Self.hitCapacity)
        guard number < hitCount, hitCount - number <= kept else { return nil }
        return hits[Int(number % kept)]
    }

    /// Whether another shot would not fit.
    var isFull: Bool { count == Self.capacity }

    /// Adds a shot to a pool that is not full.
    mutating func add(_ shot: Projectile) {
        precondition(!isFull)
        shots[count] = shot
        count += 1
    }

    /// Puts `shot` at `index`, at or before the shot it was read from: how a tick closes the gaps.
    mutating func keep(_ shot: Projectile, at index: Int) {
        shots[index] = shot
    }

    /// Drops every shot from `newCount` on.
    mutating func truncate(to newCount: Int) {
        while count > newCount {
            count -= 1
            shots[count] = nil
        }
    }

    mutating func record(_ hit: ProjectileHit) {
        hits[Int(hitCount % UInt64(Self.hitCapacity))] = hit
        hitCount += 1
    }

    /// Drops the shots and the kept hits: their positions belong to a system the player has left.
    mutating func clear() {
        truncate(to: 0)
        guard hitCount > 0 else { return }
        var index = 0
        while index < Self.hitCapacity {
            hits[index] = nil
            index += 1
        }
    }

    /// Makes the buffers this pool's own.
    mutating func unshare() {
        shots.withUnsafeMutableBufferPointer { _ in }
        hits.withUnsafeMutableBufferPointer { _ in }
    }
}

extension Ship {
    /// The circle shots are tested against, in world units: half the drawn ship's length. A gun's muzzle
    /// is on it, straight ahead.
    public static let hitRadius: Double = 20
}

extension SimulationState {
    /// Starts or stops firing the player's gun. Refused while docked or in a jump's transition, both of
    /// which also stop it; accepted while paused, for the ticks after the pause.
    ///
    /// - Returns: whether the gun is now as asked.
    @discardableResult
    public mutating func setFiring(_ firing: Bool) -> Bool {
        guard !firing || (docked == nil && !isJumpTransitioning && !playerDestroyed) else { return false }
        ships[playerShipSlot].gun.isFiring = firing
        return true
    }

    /// The rest of a tick, once every ship has moved or held still: the tick count, combat, then the shields
    /// and battery, which recharge docked or not (SKY-59, SKY-95, SKY-119), after the tick's draws. Shots
    /// move before the guns fire, so a new one is at the muzzle at the end of its tick. Every active
    /// ship's gun and systems tick, the player's and the others' alike (SKY-63); a docked or jumping
    /// player's gun is already stopped by those transitions, so ticking it here fires nothing.
    mutating func finishTick() {
        tickCount += 1
        moveProjectiles()
        // Loot drifts, expires and is collected, then ships at zero hull are
        // destroyed and drop theirs (SKY-64): a fresh drop is not collected
        // or aged on the tick it appears.
        tickLoot()
        processDestruction()
        // A target the shots just killed clears before the gun can fire again (SKY-61).
        clearDeadCombatTarget()
        var slot = 0
        var unseen = ships.count
        while unseen > 0 {
            defer { slot += 1 }
            guard ships.id(inSlot: slot) != nil else { continue }
            unseen -= 1
            tickGun(slot: slot)
            ships[slot].tickSystems()
        }
    }

    private mutating func tickGun(slot: Int) {
        ships[slot].gun.tick()
        guard ships[slot].gun.isFiring, ships[slot].gun.cooldownRemaining == 0 else { return }
        let ship = ships[slot]
        let weapon = ship.gun.weapon
        guard !ship.health.isDestroyed, let shooter = ships.id(inSlot: slot),
              // The pool before the battery: a shot that is not fired costs nothing.
              !projectiles.isFull,
              ships[slot].energy.draw(weapon.energyCost) == nil
        else { return }
        let forward = Vector2(x: cos(ship.heading), y: sin(ship.heading))
        projectiles.add(Projectile(
            shooter: shooter,
            position: ship.position + forward * Ship.hitRadius,
            velocity: ship.velocity + forward * weapon.projectileSpeed,
            damage: weapon.damage,
            damageType: weapon.damageType,
            ticksRemaining: weapon.lifetimeTicks
        ))
        ships[slot].gun.fired()
    }

    private mutating func moveProjectiles() {
        var kept = 0
        var index = 0
        while index < projectiles.count {
            var shot = projectiles[index]
            index += 1
            let step = shot.velocity * FixedTimestep.tickDuration
            if let hit = firstHit(of: shot, step: step) {
                let outcome = damage(shot.damage, slot: hit.slot)
                projectiles.record(ProjectileHit(
                    tick: tickCount,
                    shooter: shot.shooter,
                    target: hit.id,
                    position: shot.position + step * hit.fraction,
                    velocity: shot.velocity,
                    damage: shot.damage,
                    damageType: shot.damageType,
                    outcome: outcome
                ))
                continue
            }
            shot.ticksRemaining -= 1
            guard shot.ticksRemaining > 0 else { continue }
            shot.position += step
            projectiles.keep(shot, at: kept)
            kept += 1
        }
        projectiles.truncate(to: kept)
    }

    /// The first ship `shot` touches while it moves by `step`, and how far along the step; the earlier
    /// slot at a tie. The whole step is tested, not only its end, because ships have no top speed and a
    /// fast one would otherwise pass through shots. Shots pass through their shooter, a docked ship
    /// (SKY-95) and a destroyed one.
    private func firstHit(of shot: Projectile, step: Vector2) -> (slot: Int, id: ShipID, fraction: Double)? {
        var first: (slot: Int, id: ShipID, fraction: Double)?
        var slot = 0
        var unseen = ships.count
        while unseen > 0 {
            defer { slot += 1 }
            guard let id = ships.id(inSlot: slot) else { continue }
            unseen -= 1
            guard id != shot.shooter, !isDocked(slot: slot), !ships[slot].health.isDestroyed else { continue }
            // Every ship has already moved this tick (SKY-63): the test starts from
            // where it was at the tick's start and moves with it.
            let shipStep = ships[slot].velocity * FixedTimestep.tickDuration
            let start = ships[slot].position - shipStep
            if let fraction = Self.contact(
                from: shot.position - start, moving: step - shipStep, radius: Ship.hitRadius
            ), fraction < first?.fraction ?? .infinity {
                first = (slot, id, fraction)
            }
        }
        return first
    }

    /// How far along `step`, in `0...1`, a point starting at `start` first touches the circle of `radius`
    /// around the origin, or `nil` when it does not. Touching the edge counts.
    static func contact(from start: Vector2, moving step: Vector2, radius: Double) -> Double? {
        let outside = start.x * start.x + start.y * start.y - radius * radius
        if outside <= 0 { return 0 }
        let approach = start.x * step.x + start.y * step.y
        guard approach < 0 else { return nil }
        let lengthSquared = step.x * step.x + step.y * step.y
        let discriminant = approach * approach - lengthSquared * outside
        guard discriminant >= 0 else { return nil }
        let fraction = (-approach - discriminant.squareRoot()) / lengthSquared
        return fraction <= 1 ? fraction : nil
    }
}
