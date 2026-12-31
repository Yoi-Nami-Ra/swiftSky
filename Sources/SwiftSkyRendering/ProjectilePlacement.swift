import SwiftSkySimulation

/// What a flash instance shows (SKY-62): a hit, a loot canister or an explosion (SKY-64). The kinds
/// differ in shape as well as colour.
///
/// Raw values are `swiftsky::ProjectileKind`'s in Shaders.metal, where 0 is a shot.
enum HitFlashKind: Float {
    /// The shields took all of it: a blue ring that opens around a faint burst.
    case shield = 1
    /// The armour stopped it (SKY-121): a white half burst thrown back the way the shot came, off a flat
    /// plate.
    case armour = 2
    /// It went through into the ship: the whole amber burst of SKY-87's `hit.png`.
    case penetration = 3
    /// A loot canister drifting in space (SKY-64): SKY-87's `canister.png`, steady until it is
    /// collected or expires.
    case canister = 4
    /// A ship exploding (SKY-64): SKY-87's `explosion.png`, short-lived like a hit flash.
    case explosion = 5

    init(_ hit: ProjectileHit) {
        if hit.outcome.penetrated {
            self = .penetration
        } else {
            self = hit.absorbedByShields >= hit.damage ? .shield : .armour
        }
    }
}

/// Where the frame's shots, hit flashes, canisters and explosions are drawn (SKY-62, SKY-64): the
/// instances of the one batched draw, as stack values, so building one allocates nothing.
///
/// Sizes and directions come from mapping world points through the camera, so they follow whatever scale
/// the camera has. Nothing is rounded to whole pixels: a shot crosses several pixels per frame.
struct ProjectilePlacement {
    /// The side of the square images, in world units. The bolt fills about half its image's length.
    static let shotSize: Double = 32
    static let flashSize: Double = 56
    static let canisterSize: Double = 28
    static let explosionSize: Double = 96

    /// How long a flash shows: 0.2 s, less than `Weapon.lightCannon`'s time between shots.
    static let flashTicks: Double = 12

    /// How long an explosion shows (`ShipExplosion.durationTicks`, 0.6 s): long enough to read as
    /// the ship going, short enough that the canisters it dropped are what the eye follows next.
    static let explosionTicks = Double(ShipExplosion.durationTicks)

    /// Reduce Motion: a flash keeps one smaller size and starts at less than half strength.
    static let reducedFlashScale: Double = 0.6
    static let reducedFlashOpacity: Double = 0.4

    private(set) var shots = InlineArray<256, ShotInstance>(repeating: ShotInstance(centre: .zero, up: .zero))
    private(set) var shotCount = 0

    /// Every canister, every kept hit and every kept explosion at once
    /// (64 + 32 + 32), so none of them crowds another out of the draw.
    private(set) var flashes = InlineArray<128, HitFlashInstance>(
        repeating: HitFlashInstance(centre: .zero, up: .zero, opacity: 0, kind: 0)
    )
    private(set) var flashCount = 0

    /// - Parameter tickFraction: how far the drawn moment is from the tick before the latest to the
    ///   latest, as for the ship's pose: 1 draws the latest tick.
    init(
        projectiles: ProjectilePool,
        loot: LootField? = nil,
        explosions: ExplosionField? = nil,
        tickCount: UInt64,
        tickFraction: Double,
        camera: Camera,
        surface: RenderSurface,
        reduceMotion: Bool
    ) {
        func pixels(_ world: Vector2) -> SIMD2<Float> {
            let view = camera.view(fromWorld: world)
            return SIMD2(Float(view.x * surface.backingScale), Float(view.y * surface.backingScale))
        }

        /// Which way `velocity` points, and up when there is none.
        func direction(_ velocity: Vector2) -> Vector2 {
            let speed = (velocity.x * velocity.x + velocity.y * velocity.y).squareRoot()
            return speed > 0 ? velocity * (1 / speed) : Vector2(x: 0, y: 1)
        }

        let lag = (1 - tickFraction) * FixedTimestep.tickDuration
        while shotCount < min(projectiles.count, shots.count) {
            let shot = projectiles[shotCount]
            let position = shot.position - shot.velocity * lag
            let centre = pixels(position)
            shots[shotCount] = ShotInstance(
                centre: centre, up: pixels(position + direction(shot.velocity) * (Self.shotSize / 2)) - centre
            )
            shotCount += 1
        }

        // The explosions (SKY-64), newest first, until one is over, held by a
        // pause and calmer under Reduce Motion exactly as the hit flashes
        // below are: progress counts ticks, and a paused game advances none.
        // The centre keeps the wreck's velocity, so the burst drifts with the
        // canisters it dropped.
        var explosionNumber = explosions?.count ?? 0
        while explosionNumber > 0, flashCount < flashes.count,
              let explosion = explosions?.explosion(explosionNumber - 1) {
            explosionNumber -= 1
            let progress = (Double(tickCount - explosion.tick) + tickFraction) / Self.explosionTicks
            guard progress < 1 else { break }
            let scale = reduceMotion ? Self.reducedFlashScale : 0.5 + 0.5 * progress
            let strength = reduceMotion ? Self.reducedFlashOpacity : 1
            let position = explosion.position
                + explosion.velocity * (progress * Self.explosionTicks * FixedTimestep.tickDuration)
            let centre = pixels(position)
            flashes[flashCount] = HitFlashInstance(
                centre: centre,
                up: pixels(position + Vector2(x: 0, y: Self.explosionSize / 2 * scale)) - centre,
                opacity: Float(strength * (1 - progress)),
                kind: HitFlashKind.explosion.rawValue
            )
            flashCount += 1
        }

        // Newest first, until one is over. The latest hit is at most a tick old when it first shows.
        var number = projectiles.hitCount
        while number > 0, flashCount < flashes.count, let hit = projectiles.hit(number - 1) {
            number -= 1
            let progress = (Double(tickCount - hit.tick) + tickFraction) / Self.flashTicks
            guard progress < 1 else { break }
            let scale = reduceMotion ? Self.reducedFlashScale : 0.5 + 0.5 * progress
            let strength = reduceMotion ? Self.reducedFlashOpacity : 1
            let centre = pixels(hit.position)
            flashes[flashCount] = HitFlashInstance(
                centre: centre,
                up: pixels(hit.position - direction(hit.velocity) * (Self.flashSize / 2 * scale)) - centre,
                opacity: Float(strength * (1 - progress)),
                kind: HitFlashKind(hit).rawValue
            )
            flashCount += 1
        }

        // The loot canisters (SKY-64) last, over the flashes, drawn from
        // their own image and steady where they drift until collected or
        // expired. Credits and cargo read the same for now.
        var canisterIndex = 0
        while canisterIndex < (loot?.count ?? 0), flashCount < flashes.count {
            let canister = loot![canisterIndex]
            canisterIndex += 1
            let position = canister.position - canister.velocity * lag
            let centre = pixels(position)
            flashes[flashCount] = HitFlashInstance(
                centre: centre,
                up: pixels(position + Vector2(x: 0, y: Self.canisterSize / 2)) - centre,
                opacity: 1,
                kind: HitFlashKind.canister.rawValue
            )
            flashCount += 1
        }
    }
}

/// Mirrors `swiftsky::ShotInstance` in Shaders.metal — 16 bytes, so a full pool is the 4 KB that
/// `setVertexBytes` takes.
struct ShotInstance {
    /// The image's centre, in surface pixels, +y down.
    var centre: SIMD2<Float>
    /// From the centre to the middle of the image's top edge, the way the shot flies.
    var up: SIMD2<Float>
}

/// Mirrors `swiftsky::HitFlashInstance` in Shaders.metal — 24 bytes.
struct HitFlashInstance {
    var centre: SIMD2<Float>
    /// From the centre to the middle of the image's top edge, back the way the shot came.
    var up: SIMD2<Float>
    var opacity: Float
    var kind: Float
}
