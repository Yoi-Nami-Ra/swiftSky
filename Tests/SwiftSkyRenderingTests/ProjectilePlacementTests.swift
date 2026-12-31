import Testing

@testable import SwiftSkyRendering
@testable import SwiftSkySimulation

/// Where shots and hit flashes are drawn (SKY-62), on an 800 × 600 pt surface at 2×: the world origin is
/// at pixel (800, 600), +y down.
@Suite("ProjectilePlacement")
struct ProjectilePlacementTests {
    private func placement(
        _ projectiles: ProjectilePool, tickCount: UInt64 = 0, tickFraction: Double = 1, reduceMotion: Bool = false
    ) throws -> ProjectilePlacement {
        let surface = RenderSurface(widthPixels: 1600, heightPixels: 1200, backingScale: 2)
        return ProjectilePlacement(
            projectiles: projectiles, tickCount: tickCount, tickFraction: tickFraction,
            camera: try #require(Camera(surface: surface, centre: .zero)), surface: surface,
            reduceMotion: reduceMotion
        )
    }

    private func shot(_ position: Vector2, velocity: Vector2) -> Projectile {
        Projectile(
            shooter: ShipID(rawValue: 1), position: position, velocity: velocity, damage: 10,
            damageType: .kinetic, ticksRemaining: 10
        )
    }

    private func hit(tick: UInt64, absorbed: Double, penetrated: Bool = false) -> ProjectileHit {
        var outcome = DamageOutcome(absorbedByShields: absorbed)
        outcome.penetrated = penetrated
        return ProjectileHit(
            tick: tick, shooter: ShipID(rawValue: 1), target: ShipID(rawValue: 2), position: Vector2(x: 100, y: 0),
            velocity: Vector2(x: 600, y: 0), damage: 10, damageType: .kinetic, outcome: outcome
        )
    }

    @Test("An empty pool has nothing to draw")
    func empty() throws {
        let placed = try placement(ProjectilePool())
        #expect(placed.shotCount == 0 && placed.flashCount == 0)
    }

    @Test("A shot points the way it flies, and up when it stands still")
    func direction() throws {
        var pool = ProjectilePool()
        pool.add(shot(Vector2(x: 100, y: 50), velocity: Vector2(x: 600, y: 0)))
        pool.add(shot(.zero, velocity: Vector2(x: 0, y: -600)))
        pool.add(shot(.zero, velocity: .zero))
        let placed = try placement(pool)
        #expect(placed.shotCount == 3)
        #expect(placed.shots[0].centre == SIMD2(1000, 500))
        #expect(placed.shots[0].up == SIMD2(32, 0))
        #expect(placed.shots[1].up == SIMD2(0, 32))
        #expect(placed.shots[2].up == SIMD2(0, -32))
    }

    @Test("Between two ticks a shot is that part of a tick behind")
    func interpolation() throws {
        var pool = ProjectilePool()
        pool.add(shot(Vector2(x: 100, y: 0), velocity: Vector2(x: 600, y: 0)))
        #expect(try placement(pool, tickFraction: 0).shots[0].centre == SIMD2(980, 600))
        #expect(try placement(pool, tickFraction: 0.5).shots[0].centre == SIMD2(990, 600))
    }

    @Test("A full pool and all kept hits fit")
    func full() throws {
        var pool = ProjectilePool()
        while !pool.isFull { pool.add(shot(.zero, velocity: Vector2(x: 1, y: 0))) }
        for _ in 0..<40 { pool.record(hit(tick: 5, absorbed: 10)) }
        let placed = try placement(pool, tickCount: 5)
        #expect(placed.shotCount == ProjectilePool.capacity)
        #expect(placed.flashCount == ProjectilePool.hitCapacity)
        #expect(MemoryLayout.size(ofValue: placed.shots) == 4096)
        #expect(MemoryLayout<HitFlashInstance>.stride == 24)
    }

    @Test("A flash tells shield hits, armour hits and penetrations apart")
    func kinds() {
        #expect(HitFlashKind(hit(tick: 1, absorbed: 10)) == .shield)
        #expect(HitFlashKind(hit(tick: 1, absorbed: 4)) == .armour)
        #expect(HitFlashKind(hit(tick: 1, absorbed: 0)) == .armour)
        #expect(HitFlashKind(hit(tick: 1, absorbed: 0, penetrated: true)) == .penetration)
        #expect(HitFlashKind(hit(tick: 1, absorbed: 4, penetrated: true)) == .penetration)
    }

    @Test("A flash grows and fades, then is gone, and only the recent ones are drawn")
    func fading() throws {
        var pool = ProjectilePool()
        pool.record(hit(tick: 1, absorbed: 0))
        pool.record(hit(tick: 20, absorbed: 10))
        let start = try placement(pool, tickCount: 20, tickFraction: 0)
        #expect(start.flashCount == 1)
        #expect(start.flashes[0].centre == SIMD2(1000, 600))
        #expect(start.flashes[0].opacity == 1)
        #expect(start.flashes[0].kind == HitFlashKind.shield.rawValue)
        let half = try placement(pool, tickCount: 26, tickFraction: 0)
        #expect(half.flashes[0].opacity == 0.5)
        #expect(start.flashes[0].up == SIMD2(-28, 0) && half.flashes[0].up == SIMD2(-42, 0))
        #expect(try placement(pool, tickCount: 32, tickFraction: 0).flashCount == 0)
    }

    @Test("Under Reduce Motion a flash is dimmer and does not grow")
    func reduceMotion() throws {
        var pool = ProjectilePool()
        pool.record(hit(tick: 20, absorbed: 0))
        let start = try placement(pool, tickCount: 20, tickFraction: 0, reduceMotion: true)
        let later = try placement(pool, tickCount: 26, tickFraction: 0, reduceMotion: true)
        #expect(start.flashes[0].opacity == 0.4)
        #expect(later.flashes[0].opacity == 0.2)
        #expect(start.flashes[0].up == later.flashes[0].up)
    }
}
