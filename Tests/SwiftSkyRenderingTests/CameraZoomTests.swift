import Testing

@testable import SwiftSkyRendering
@testable import SwiftSkySimulation

@Suite("CameraZoom")
struct CameraZoomTests {
    @Test("World, view and clip conversions agree at the minimum, default and maximum zoom",
          arguments: [CameraZoom.minimum, CameraZoom.standard, CameraZoom.maximum])
    func conversions(zoom: Double) throws {
        let surface = RenderSurface(widthPixels: 1600, heightPixels: 1200, backingScale: 2)
        let camera = try #require(Camera(surface: surface, centre: Vector2(x: 100, y: -50), zoom: zoom))
        let world = Vector2(x: 200, y: 0)
        let view = camera.view(fromWorld: world)
        #expect(view == Vector2(x: 400 + 100 * zoom, y: 300 - 50 * zoom))
        #expect(camera.world(fromView: view) == world)
        #expect(camera.clip(fromWorld: world) == Vector2(x: 100 * zoom / 400, y: 50 * zoom / 300))
        let ship = try #require(ShipSpritePlacement(position: camera.centre, heading: .pi / 2, camera: camera, surface: surface))
        #expect(ship.topRight.x - ship.topLeft.x == GameSpace.shipLength * zoom * 2)
        let body = try #require(BodySpritePlacement(position: camera.centre, size: 60, camera: camera, surface: surface))
        #expect(body.topRight.x - body.topLeft.x == 60 * zoom * 2)
    }

    @Test("A camera with an unusable zoom does not exist", arguments: [0, -1, Double.nan, .infinity])
    func unusableZoom(zoom: Double) {
        let surface = RenderSurface(widthPixels: 100, heightPixels: 100, backingScale: 1)
        #expect(Camera(surface: surface, centre: .zero, zoom: zoom) == nil)
    }

    @Test("Zooming past a limit clamps, and bad factors change nothing")
    func clamping() {
        var zoom = CameraZoom()
        #expect(zoom.current == 1)
        zoom.zoom(by: 100)
        #expect(zoom.target == CameraZoom.maximum)
        zoom.zoom(by: 1e-9)
        #expect(zoom.target == CameraZoom.minimum)
        for factor in [0, -2, Double.nan, .infinity] { zoom.zoom(by: factor) }
        #expect(zoom.target == CameraZoom.minimum)
    }

    @Test("The drawn scale approaches the target and settles on it")
    func smoothing() {
        var zoom = CameraZoom()
        zoom.zoom(by: 2)
        zoom.advance(seconds: 1.0 / 60, reduceMotion: false)
        #expect(zoom.current > 1 && zoom.current < 2)
        for _ in 0..<60 { zoom.advance(seconds: 1.0 / 60, reduceMotion: false) }
        #expect(zoom.current == 2)
    }

    @Test("Reduce Motion steps to the target at once")
    func reduceMotion() {
        var zoom = CameraZoom()
        zoom.zoom(by: 0.5)
        zoom.advance(seconds: 1.0 / 60, reduceMotion: true)
        #expect(zoom.current == 0.5)
    }

    @Test("Shots are placed and sized through the zoomed camera", arguments: [CameraZoom.minimum, CameraZoom.maximum])
    func shots(zoom: Double) throws {
        let surface = RenderSurface(widthPixels: 800, heightPixels: 600, backingScale: 1)
        let camera = try #require(Camera(surface: surface, centre: .zero, zoom: zoom))
        var projectiles = ProjectilePool()
        projectiles.add(Projectile(
            shooter: ShipID(rawValue: 1), position: Vector2(x: 100, y: 0), velocity: Vector2(x: 0, y: 10),
            damage: 10, damageType: .kinetic, ticksRemaining: 10
        ))
        let placement = ProjectilePlacement(
            projectiles: projectiles, tickCount: 1, tickFraction: 1,
            camera: camera, surface: surface, reduceMotion: false
        )
        #expect(placement.shots[0].centre == SIMD2(Float(400 + 100 * zoom), 300))
        #expect(placement.shots[0].up == SIMD2(0, -Float(ProjectilePlacement.shotSize / 2 * zoom)))
    }
}
