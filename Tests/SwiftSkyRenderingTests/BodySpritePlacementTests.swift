import Foundation
import SwiftSkySimulation
import Testing

@testable import SwiftSkyRendering

/// A surface of the given size in points. The pixel counts must come out whole, or the test fails
/// rather than truncating them (as in `CameraTests`).
private func surface(widthPoints: Double, heightPoints: Double, scale: Double = 2) throws -> RenderSurface {
    let (widthPixels, heightPixels) = (widthPoints * scale, heightPoints * scale)
    try #require(
        widthPixels == widthPixels.rounded() && heightPixels == heightPixels.rounded()
            && widthPixels >= 0 && heightPixels >= 0,
        "\(widthPoints) × \(heightPoints) pt at \(scale)× is not a whole pixel size"
    )
    return RenderSurface(widthPixels: UInt32(widthPixels), heightPixels: UInt32(heightPixels), backingScale: scale)
}

/// The placement for a body of `size` world units at `position` on `surface`, through the camera
/// centred on `centre` — every test names its centre (the `ShipSpritePlacementTests` pattern).
private func placement(
    at position: Vector2 = .zero,
    size: Double,
    on surface: RenderSurface,
    centre: Vector2
) throws -> BodySpritePlacement {
    let camera = try #require(Camera(surface: surface, centre: centre))
    return try #require(BodySpritePlacement(position: position, size: size, camera: camera, surface: surface))
}

private func distance(_ a: Vector2, _ b: Vector2) -> Double {
    ((a.x - b.x) * (a.x - b.x) + (a.y - b.y) * (a.y - b.y)).squareRoot()
}

private func isNear(_ a: Vector2, _ b: Vector2, within tolerance: Double) -> Bool {
    abs(a.x - b.x) <= tolerance && abs(a.y - b.y) <= tolerance
}

/// The pure placement of a body's sprite (024 FR-010, contracts C22–C24, quickstart check 9) —
/// the `ShipSpritePlacementTests` pattern with the size as the variable and no heading: the quad is
/// a square of exactly the body's size in points at 1×, centred on the camera's view position for
/// the body's world position, snapped to a whole pixel, axis-aligned at any position; no camera,
/// no placement (contract C23).
@Suite("BodySpritePlacement")
struct BodySpritePlacementTests {
    // MARK: - No camera, no placement (C23)

    @Test("No placement without a camera, whatever the surface")
    func noPlacementWithoutCamera() {
        let good = RenderSurface(widthPixels: 2560, heightPixels: 1440, backingScale: 2)
        let unusable = RenderSurface(widthPixels: 0, heightPixels: 0, backingScale: 2)
        #expect(BodySpritePlacement(position: .zero, size: 600, camera: nil, surface: good) == nil)
        #expect(BodySpritePlacement(position: .zero, size: 600, camera: nil, surface: unusable) == nil)
    }

    @Test("A placement for every surface that has a camera")
    func placementWithCamera() throws {
        let surface = try surface(widthPoints: 1280, heightPoints: 720)
        let camera = try #require(Camera(surface: surface, centre: .zero))
        #expect(BodySpritePlacement(position: .zero, size: 200, camera: camera, surface: surface) != nil)
    }

    // MARK: - A square of exactly the size in points at 1× (C22, C24)

    @Test(
        "At launch the star is a 600 pt square centred on the surface centre, axis-aligned",
        arguments: [1.0, 2.0, 3.0]
    )
    func launchStarAtEveryScale(scale: Double) throws {
        let surface = try surface(widthPoints: 1280, heightPoints: 720, scale: scale)
        let star = try placement(at: .zero, size: 600, on: surface, centre: .zero)
        #expect(star.centrePixels == Vector2(x: 640 * scale, y: 360 * scale))
        let tolerance = 1e-9
        #expect(abs(distance(star.topLeft, star.topRight) / scale - 600) <= tolerance)
        #expect(abs(distance(star.topLeft, star.bottomLeft) / scale - 600) <= tolerance)
        // Axis-aligned: the top edge is horizontal and the left edge vertical, at any position.
        #expect(abs(star.topLeft.y - star.topRight.y) <= tolerance)
        #expect(abs(star.topLeft.x - star.bottomLeft.x) <= tolerance)
        // The image's top-left is the screen's top-left: above the centre, left of it.
        #expect(star.topLeft.x < star.centrePixels.x && star.topLeft.y < star.centrePixels.y)
    }

    @Test(
        "A square of exactly the body's size in points at 1×, for every shipped size at every scale",
        arguments: [60.0, 150.0, 200.0, 600.0] as [Double],
        [1.0, 2.0, 3.0] as [Double]
    )
    func squareOfTheSizeAtEveryScale(size: Double, scale: Double) throws {
        let surface = try surface(widthPoints: 1280, heightPoints: 720, scale: scale)
        let body = try placement(
            at: Vector2(x: 13, y: -7),
            size: size,
            on: surface,
            centre: .zero
        )
        let tolerance = 1e-9
        #expect(abs(distance(body.topLeft, body.topRight) / scale - size) <= tolerance)
        #expect(abs(distance(body.topRight, body.bottomRight) / scale - size) <= tolerance)
        #expect(abs(distance(body.bottomRight, body.bottomLeft) / scale - size) <= tolerance)
        #expect(abs(distance(body.bottomLeft, body.topLeft) / scale - size) <= tolerance)
        // Axis-aligned at any position: horizontal top edge, vertical left edge, square not rotated.
        #expect(abs(body.topLeft.y - body.topRight.y) <= tolerance)
        #expect(abs(body.topLeft.x - body.bottomLeft.x) <= tolerance)
    }

    // MARK: - Centred on the camera's view position, snapped to a whole pixel (C22)

    @Test(
        "The centre is the whole pixel nearest the camera's view position, and the corners' mean",
        arguments: [
            (Vector2(x: 0, y: 0), 1280.0, 720.0, 2.0),
            (Vector2(x: 0.3, y: -0.2), 1280, 720, 2),
            (Vector2(x: 12.25, y: 7.75), 1001, 667, 1),
            (Vector2(x: -3.4, y: 101.6), 390, 844, 3),
            (Vector2(x: 400, y: 0), 1280, 720, 2),
        ] as [(Vector2, Double, Double, Double)]
    )
    func centreIsSnapped(position: Vector2, widthPoints: Double, heightPoints: Double, scale: Double) throws {
        let surface = try surface(widthPoints: widthPoints, heightPoints: heightPoints, scale: scale)
        let body = try placement(at: position, size: 150, on: surface, centre: .zero)
        let view = try #require(Camera(surface: surface, centre: .zero)).view(fromWorld: position)

        #expect(body.centrePixels.x == body.centrePixels.x.rounded())
        #expect(body.centrePixels.y == body.centrePixels.y.rounded())
        #expect(abs(body.centrePixels.x - view.x * scale) <= 0.5)
        #expect(abs(body.centrePixels.y - view.y * scale) <= 0.5)

        let mean = Vector2(
            x: (body.topLeft.x + body.topRight.x + body.bottomLeft.x + body.bottomRight.x) / 4,
            y: (body.topLeft.y + body.topRight.y + body.bottomLeft.y + body.bottomRight.y) / 4
        )
        #expect(isNear(mean, body.centrePixels, within: 1e-9))
    }

    @Test(
        "Centred on the body: the sprite's centre is the surface centre across and beyond any screen",
        arguments: [
            Vector2.zero,
            Vector2(x: 500, y: -250),
            Vector2(x: 2000, y: 0),  // beyond the right edge of a 1280 × 720 screen
            Vector2(x: -1280, y: 720),  // beyond its top-left corner
            Vector2(x: 123_456.789, y: -987_654.321),
            Vector2(x: 1e6, y: -1e6),
            Vector2(x: -1e6, y: 1e6),
        ] as [Vector2]
    )
    func centredOnTheBody(position: Vector2) throws {
        let surface = try surface(widthPoints: 1280, heightPoints: 720)
        let body = try placement(at: position, size: 200, on: surface, centre: position)
        #expect(body.centrePixels == Vector2(x: 1280, y: 720))  // the surface centre, in pixels at 2×
    }

    @Test(
        "Centred on the body on every surface shape and scale, a square of exactly the size in points",
        arguments: [
            (1280.0, 720.0, 1.0),
            (1280.0, 720.0, 2.0),
            (1280.0, 720.0, 3.0),
            (390.0, 844.0, 2.0),  // portrait
            (1001.0, 667.0, 2.0),  // odd point size
        ] as [(Double, Double, Double)]
    )
    func centredOnEveryShape(widthPoints: Double, heightPoints: Double, scale: Double) throws {
        let surface = try surface(widthPoints: widthPoints, heightPoints: heightPoints, scale: scale)
        let position = Vector2(x: 123_456.789, y: -987_654.321)
        let body = try placement(at: position, size: 60, on: surface, centre: position)
        #expect(body.centrePixels == Vector2(x: widthPoints * scale / 2, y: heightPoints * scale / 2))
        #expect(abs(distance(body.topLeft, body.topRight) / scale - 60) <= 1e-9)
        #expect(abs(distance(body.topLeft, body.bottomLeft) / scale - 60) <= 1e-9)
    }

    @Test("On an odd-width surface the centre is the whole pixel nearest the surface centre")
    func oddPixelSurface() throws {
        let surface = try surface(widthPoints: 1000.5, heightPoints: 600)  // 2,001 × 1,200 px
        let position = Vector2(x: 123_456.789, y: -987_654.321)
        let body = try placement(at: position, size: 60, on: surface, centre: position)
        #expect(body.centrePixels.x == body.centrePixels.x.rounded())
        #expect(body.centrePixels.y == body.centrePixels.y.rounded())
        #expect(abs(body.centrePixels.x - 1000.5) <= 0.5)
        #expect(abs(body.centrePixels.y - 600) <= 0.5)
        // Axis-aligned with a whole-pixel centre and a whole half-size: every corner is a whole
        // pixel too, so the sprite never shimmers on any surface size.
        for corner in [body.topLeft, body.topRight, body.bottomLeft, body.bottomRight] {
            #expect(abs(corner.x - corner.x.rounded()) <= 1e-9)
            #expect(abs(corner.y - corner.y.rounded()) <= 1e-9)
        }
    }

    @Test(
        "Far from the origin the centre is still the whole pixel nearest the camera's position",
        arguments: [
            Vector2(x: 1e6, y: 0), Vector2(x: -1e6, y: 0), Vector2(x: 0, y: 1e6), Vector2(x: 0, y: -1e6),
            Vector2(x: 1e6, y: -1e6), Vector2(x: 123_456.789, y: -987_654.321),
        ]
    )
    func farFromOrigin(position: Vector2) throws {
        let surface = try surface(widthPoints: 1280, heightPoints: 720)
        let body = try placement(at: position, size: 600, on: surface, centre: .zero)
        let view = try #require(Camera(surface: surface, centre: .zero)).view(fromWorld: position)
        #expect(body.centrePixels.x == body.centrePixels.x.rounded())
        #expect(body.centrePixels.y == body.centrePixels.y.rounded())
        #expect(abs(body.centrePixels.x - view.x * 2) <= 0.5)
        #expect(abs(body.centrePixels.y - view.y * 2) <= 0.5)
    }

    @Test("A body away from the origin is centred on the camera's view position")
    func awayFromOrigin() throws {
        let surface = try surface(widthPoints: 1280, heightPoints: 720)
        let station = try placement(at: Vector2(x: 400, y: 0), size: 60, on: surface, centre: .zero)
        let view = try #require(Camera(surface: surface, centre: .zero)).view(fromWorld: Vector2(x: 400, y: 0))
        #expect(station.centrePixels == Vector2(x: view.x * 2, y: view.y * 2))  // (2080, 720): already whole
        #expect(station.centrePixels == Vector2(x: 2080, y: 720))
    }

    // MARK: - Clip conversion (C22, the ShipSpritePlacement shape)

    @Test("At the origin the clip-space corners are symmetric about the centre of clip space")
    func clipCornersSymmetric() throws {
        let body = try placement(
            size: 150,
            on: surface(widthPoints: 1280, heightPoints: 720),
            centre: .zero
        )
        let (bottomLeft, bottomRight, topLeft, topRight) = body.clipCorners
        #expect(isNear(Vector2(x: bottomLeft.x + topRight.x, y: bottomLeft.y + topRight.y), .zero, within: 1e-12))
        #expect(isNear(Vector2(x: bottomRight.x + topLeft.x, y: bottomRight.y + topLeft.y), .zero, within: 1e-12))
        // And they are the pixel corners, converted.
        #expect(isNear(topLeft, body.clip(body.topLeft), within: 0))
    }
}
