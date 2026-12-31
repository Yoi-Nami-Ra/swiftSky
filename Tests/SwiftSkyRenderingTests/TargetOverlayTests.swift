import SwiftSkySimulation
import Testing

@testable import SwiftSkyRendering

/// The combat target overlay's placement (SKY-61): no target, no overlay; on screen, the ring
/// centre and the shield, armour and hull fractions with their bars under the ring; off screen,
/// the SKY-40 arrow aimed at the target.
@Suite("TargetOverlay")
struct TargetOverlayTests {
    private let surface = RenderSurface(widthPixels: 800, heightPixels: 600, backingScale: 2)

    private func state(targetAt position: Vector2) -> SimulationState {
        var state = SimulationState()
        state.insertShip(Ship(position: position, velocity: .zero, heading: 0, angularVelocity: 0))
        _ = state.tapCombatTarget(at: position)
        return state
    }

    @Test("No target, no overlay")
    func noTarget() throws {
        let camera = try #require(Camera(surface: surface, centre: .zero))
        #expect(TargetOverlay(state: SimulationState(), camera: camera, surface: surface, tickFraction: 1) == nil)
    }

    @Test("On screen: centre in pixels, full fractions, no arrow")
    func onScreen() throws {
        let camera = try #require(Camera(surface: surface, centre: .zero))
        let overlay = try #require(
            TargetOverlay(
                state: state(targetAt: Vector2(x: 100, y: 50)), camera: camera,
                surface: surface, tickFraction: 1
            )
        )
        // 400×300 pt surface, centre (200, 150); the target is 100 right and 50 up, at 2×.
        #expect(overlay.centrePixels == Vector2(x: 600, y: 200))
        #expect(overlay.shieldFraction == 1)
        #expect(overlay.armourFraction == 1)
        #expect(overlay.hullFraction == 1)
        #expect(overlay.arrow == nil)
    }

    @Test("Bars sit centred under the ring, shields over armour over hull")
    func bars() throws {
        let camera = try #require(Camera(surface: surface, centre: .zero))
        let overlay = try #require(
            TargetOverlay(
                state: state(targetAt: Vector2(x: 0, y: 100)), camera: camera,
                surface: surface, tickFraction: 1
            )
        )
        let shields = overlay.bar(0)
        let armour = overlay.bar(1)
        let hull = overlay.bar(2)
        #expect(shields.start.x < overlay.centrePixels.x)
        #expect(shields.trackEnd.x > overlay.centrePixels.x)
        #expect(shields.start.y > overlay.centrePixels.y)
        #expect(armour.start.y > shields.start.y)
        #expect(hull.start.y > armour.start.y)
        // Full fractions fill the whole track.
        #expect(shields.fillEnd == shields.trackEnd)
    }

    @Test("Off screen: the arrow points back to the target")
    func offScreen() throws {
        let camera = try #require(Camera(surface: surface, centre: .zero))
        let overlay = try #require(
            TargetOverlay(
                state: state(targetAt: Vector2(x: 2_000, y: 0)), camera: camera,
                surface: surface, tickFraction: 1
            )
        )
        let arrow = try #require(overlay.arrow)
        #expect(arrow.direction.x > 0.99)
        #expect(abs(arrow.direction.y) < 0.01)
    }

    @Test("No camera, no overlay")
    func noCamera() {
        #expect(
            TargetOverlay(
                state: state(targetAt: Vector2(x: 0, y: 100)), camera: nil,
                surface: surface, tickFraction: 1
            ) == nil
        )
    }
}

extension TargetOverlayTests {
    @Test("Zoom scales the ring and bars with the world, the centre stays put")
    func zoomScalesSizes() throws {
        let target = state(targetAt: Vector2(x: 0, y: 100))
        let standard = try #require(
            TargetOverlay(
                state: target,
                camera: Camera(surface: surface, centre: .zero),
                surface: surface,
                tickFraction: 1
            )
        )
        let zoomedIn = try #require(
            TargetOverlay(
                state: target,
                camera: Camera(surface: surface, centre: .zero, zoom: 2),
                surface: surface,
                tickFraction: 1
            )
        )
        // The centre follows the camera mapping; every size doubles with the zoom.
        #expect(zoomedIn.scale == standard.scale * 2)
        let standardBar = standard.bar(0)
        let zoomedBar = zoomedIn.bar(0)
        #expect(zoomedBar.trackEnd.x - zoomedBar.start.x
            == (standardBar.trackEnd.x - standardBar.start.x) * 2)
        #expect(zoomedBar.start.y - zoomedIn.centrePixels.y
            == (standardBar.start.y - standard.centrePixels.y) * 2)
    }
}

extension TargetOverlayTests {
    @Test("A moving target's ring sits between ticks, on the drawn ship")
    func movingTargetBetweenTicks() throws {
        var state = SimulationState()
        // 60 units per second is one unit per tick; at tickFraction 0 the ship is
        // drawn one unit behind its latest tick, and the ring with it.
        let position = Vector2(x: 100, y: 50)
        state.insertShip(Ship(
            position: position, velocity: Vector2(x: 60, y: 0), heading: 0, angularVelocity: 0
        ))
        _ = state.tapCombatTarget(at: position)
        let camera = try #require(Camera(surface: surface, centre: .zero))
        let latest = try #require(
            TargetOverlay(state: state, camera: camera, surface: surface, tickFraction: 1)
        )
        let between = try #require(
            TargetOverlay(state: state, camera: camera, surface: surface, tickFraction: 0)
        )
        #expect(latest.centrePixels == Vector2(x: 600, y: 200))
        // One world unit back at 2x backing scale: two pixels left, same height.
        #expect(between.centrePixels == Vector2(x: 598, y: 200))
        #expect(between.bar(0).start.x == latest.bar(0).start.x - 2)
    }
}
