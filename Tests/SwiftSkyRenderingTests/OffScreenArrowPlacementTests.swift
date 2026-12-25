import Foundation
import SwiftSkySimulation
import Testing

@testable import SwiftSkyRendering

/// A surface of the given size in points, with optional safe-area insets. The
/// pixel counts must come out whole, or the test fails rather than truncating
/// them (the `BodySpritePlacementTests` pattern).
private func surface(
    widthPoints: Double,
    heightPoints: Double,
    scale: Double = 1,
    insets: SurfaceInsets = .zero
) throws -> RenderSurface {
    let (widthPixels, heightPixels) = (widthPoints * scale, heightPoints * scale)
    try #require(
        widthPixels == widthPixels.rounded() && heightPixels == heightPixels.rounded()
            && widthPixels >= 0 && heightPixels >= 0,
        "\(widthPoints) × \(heightPoints) pt at \(scale)× is not a whole pixel size"
    )
    return RenderSurface(
        widthPixels: UInt32(widthPixels), heightPixels: UInt32(heightPixels),
        backingScale: scale, safeAreaInsets: insets
    )
}

/// The placement for the central planet (origin, 200 units) seen through a
/// camera centred on `centre` — the ship has flown to `centre`, so the planet
/// sits opposite it on screen.
private func placement(
    centre: Vector2,
    on surface: RenderSurface
) throws -> OffScreenArrowPlacement? {
    let camera = try #require(Camera(surface: surface, centre: centre))
    return OffScreenArrowPlacement(
        planetPosition: CentralPlanet.position, size: CentralPlanet.size,
        camera: camera, surface: surface
    )
}

private func isNear(_ a: Double, _ b: Double, within tolerance: Double = 1e-9) -> Bool {
    abs(a - b) <= tolerance
}

/// The pure placement of the off-screen arrow (034 FR-003, SKY-40): no arrow
/// while any part of the planet's disc is on screen; with the disc fully off
/// screen in each of the eight directions, the arrow sits on the matching
/// edge, fully inside the surface and its safe area, pointing at the planet —
/// on wide, tall and square surfaces at 1×, 2× and 3×.
@Suite("OffScreenArrowPlacement")
struct OffScreenArrowPlacementTests {
    // MARK: - No arrow while the disc is on screen

    @Test("No placement without a camera")
    func noPlacementWithoutCamera() throws {
        let surface = try surface(widthPoints: 1280, heightPoints: 720)
        #expect(
            OffScreenArrowPlacement(
                planetPosition: .zero, size: 200, camera: nil, surface: surface
            ) == nil
        )
    }

    @Test("No arrow while the planet is centred, partly off, or just touching the edge")
    func noArrowWhileDiscVisible() throws {
        let surface = try surface(widthPoints: 1280, heightPoints: 720)
        // Camera centred on the planet, then flown right so the disc (radius
        // 100) crosses the left edge, then exactly tangent to it: the disc's
        // centre is 100 pt beyond the edge and it still touches.
        for centreX in [0.0, 640, 700, 740] {
            #expect(try placement(centre: Vector2(x: centreX, y: 0), on: surface) == nil)
        }
        // The same at a corner: the disc crossing the corner diagonally.
        #expect(try placement(centre: Vector2(x: 700, y: 420), on: surface) == nil)
        // One point past tangent, the disc has fully left and the arrow shows.
        #expect(try placement(centre: Vector2(x: 741, y: 0), on: surface) != nil)
    }

    // MARK: - The eight directions

    @Test(
        "The arrow sits on the matching edge and points at the planet",
        arguments: [
            // Camera centre (the ship) → the planet's screen direction.
            (Vector2(x: -5000, y: 0), Vector2(x: 1, y: 0)),  // planet right
            (Vector2(x: 5000, y: 0), Vector2(x: -1, y: 0)),  // planet left
            (Vector2(x: 0, y: -5000), Vector2(x: 0, y: -1)),  // planet above
            (Vector2(x: 0, y: 5000), Vector2(x: 0, y: 1)),  // planet below
            (Vector2(x: -5000, y: -5000), Vector2(x: 1, y: -1)),  // above right
            (Vector2(x: 5000, y: -5000), Vector2(x: -1, y: -1)),  // above left
            (Vector2(x: -5000, y: 5000), Vector2(x: 1, y: 1)),  // below right
            (Vector2(x: 5000, y: 5000), Vector2(x: -1, y: 1)),  // below left
        ]
    )
    func eightDirections(centre: Vector2, expectedSign: Vector2) throws {
        let surface = try surface(widthPoints: 1280, heightPoints: 720)
        let arrow = try #require(try placement(centre: centre, on: surface))

        // Points the expected way, as a unit vector.
        #expect(isNear(arrow.direction.x * arrow.direction.x
            + arrow.direction.y * arrow.direction.y, 1))
        if expectedSign.x != 0 {
            #expect((arrow.direction.x > 0) == (expectedSign.x > 0))
        } else {
            #expect(isNear(arrow.direction.x, 0))
        }
        if expectedSign.y != 0 {
            #expect((arrow.direction.y > 0) == (expectedSign.y > 0))
        } else {
            #expect(isNear(arrow.direction.y, 0))
        }

        // The centre is on the inset rectangle's edge, on the planet's side:
        // at least one coordinate sits on its bound.
        let reach = OffScreenArrowPlacement.lengthPoints / 2
            + OffScreenArrowPlacement.edgeInsetPoints
        let onVerticalEdge = isNear(arrow.centrePixels.x, reach)
            || isNear(arrow.centrePixels.x, 1280 - reach)
        let onHorizontalEdge = isNear(arrow.centrePixels.y, reach)
            || isNear(arrow.centrePixels.y, 720 - reach)
        #expect(onVerticalEdge || onHorizontalEdge)
        if expectedSign.x > 0 { #expect(isNear(arrow.centrePixels.x, 1280 - reach) || onHorizontalEdge) }
        if expectedSign.x < 0 { #expect(isNear(arrow.centrePixels.x, reach) || onHorizontalEdge) }
        if expectedSign.y > 0 { #expect(isNear(arrow.centrePixels.y, 720 - reach) || onVerticalEdge) }
        if expectedSign.y < 0 { #expect(isNear(arrow.centrePixels.y, reach) || onVerticalEdge) }

        // Fully inside the surface, tip nearest the planet.
        for vertex in [arrow.tipPixels, arrow.baseLeftPixels, arrow.baseRightPixels] {
            #expect(vertex.x >= 0 && vertex.x <= 1280)
            #expect(vertex.y >= 0 && vertex.y <= 720)
        }
        let tipAlong = arrow.tipPixels.x * arrow.direction.x
            + arrow.tipPixels.y * arrow.direction.y
        let baseAlong = arrow.baseLeftPixels.x * arrow.direction.x
            + arrow.baseLeftPixels.y * arrow.direction.y
        #expect(tipAlong > baseAlong)
    }

    @Test("Flying straight away puts the arrow mid-edge, on the centre line")
    func straightAwayIsMidEdge() throws {
        let surface = try surface(widthPoints: 1280, heightPoints: 720)
        let arrow = try #require(try placement(centre: Vector2(x: 5000, y: 0), on: surface))
        #expect(isNear(arrow.centrePixels.y, 360))
        #expect(isNear(arrow.direction.x, -1))
        #expect(isNear(arrow.direction.y, 0))
    }

    // MARK: - Wide, tall, square; 1×, 2×, 3×; safe area

    @Test(
        "Wide, tall and square surfaces at every scale keep the arrow inside",
        arguments: [
            (1280.0, 720.0), (720.0, 1280.0), (800.0, 800.0),
        ],
        [1.0, 2.0, 3.0]
    )
    func shapesAndScales(size: (Double, Double), scale: Double) throws {
        let surface = try surface(widthPoints: size.0, heightPoints: size.1, scale: scale)
        // Diagonally away, so both edges are in play on every shape.
        let arrow = try #require(
            try placement(centre: Vector2(x: -5000, y: -5000), on: surface)
        )
        for vertex in [arrow.tipPixels, arrow.baseLeftPixels, arrow.baseRightPixels] {
            #expect(vertex.x >= 0 && vertex.x <= size.0 * scale)
            #expect(vertex.y >= 0 && vertex.y <= size.1 * scale)
        }
        // The arrow's size in points is the same at every scale.
        let tipToBase = ((arrow.tipPixels.x - arrow.baseLeftPixels.x)
            * (arrow.tipPixels.x - arrow.baseLeftPixels.x)
            + (arrow.tipPixels.y - arrow.baseLeftPixels.y)
            * (arrow.tipPixels.y - arrow.baseLeftPixels.y)).squareRoot() / scale
        let expected = (OffScreenArrowPlacement.lengthPoints
            * OffScreenArrowPlacement.lengthPoints
            + (OffScreenArrowPlacement.widthPoints / 2)
            * (OffScreenArrowPlacement.widthPoints / 2)).squareRoot()
        #expect(isNear(tipToBase, expected, within: 1e-6))
    }

    @Test("Safe-area insets push the whole arrow clear of the cutout side")
    func safeAreaInsets() throws {
        let insets = SurfaceInsets(top: 0, left: 47, bottom: 21, right: 47)
        let surface = try surface(widthPoints: 1280, heightPoints: 720, insets: insets)
        // Planet to the left: the arrow must clear the 47 pt left inset.
        let arrow = try #require(try placement(centre: Vector2(x: 5000, y: 0), on: surface))
        for vertex in [arrow.tipPixels, arrow.baseLeftPixels, arrow.baseRightPixels] {
            #expect(vertex.x >= insets.left)
            #expect(vertex.y >= insets.top && vertex.y <= 720 - insets.bottom)
        }
    }
}
