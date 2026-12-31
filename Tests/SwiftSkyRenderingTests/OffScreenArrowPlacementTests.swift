import Foundation
import SwiftSkySimulation
import Testing

@testable import SwiftSkyRendering

/// The launch system's star: fixed at the origin, 600 world units across
/// (024). The arrow aims at the current system's star, so the tests use its
/// real position and size.
private let starPosition = Vector2.zero
private let starSize: Double = 600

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

/// The placement for the star seen through a camera centred on `centre` — the
/// ship has flown to `centre`, so the star sits opposite it on screen.
private func placement(
    centre: Vector2,
    on surface: RenderSurface
) throws -> OffScreenArrowPlacement? {
    let camera = try #require(Camera(surface: surface, centre: centre))
    return OffScreenArrowPlacement(
        targetPosition: starPosition, size: starSize,
        camera: camera, surface: surface
    )
}

private func isNear(_ a: Double, _ b: Double, within tolerance: Double = 1e-9) -> Bool {
    abs(a - b) <= tolerance
}

/// The pure placement of the off-screen arrow (034 FR-001, SKY-40): no arrow
/// while any part of the star's disc is on screen; with the disc fully off
/// screen in each of the eight directions, on wide, tall and square surfaces
/// at 1×, 2× and 3×, the arrow sits on the matching edge, fully inside the
/// surface and its safe area, on the line from the surface centre to the
/// star, pointing along it.
@Suite("OffScreenArrowPlacement")
struct OffScreenArrowPlacementTests {
    // MARK: - No arrow while the disc is on screen

    @Test("No placement without a camera")
    func noPlacementWithoutCamera() throws {
        let surface = try surface(widthPoints: 1280, heightPoints: 720)
        #expect(
            OffScreenArrowPlacement(
                targetPosition: starPosition, size: starSize, camera: nil, surface: surface
            ) == nil
        )
    }

    @Test("No arrow while the star is centred, partly off, or just touching the edge")
    func noArrowWhileDiscVisible() throws {
        let surface = try surface(widthPoints: 1280, heightPoints: 720)
        // Camera centred on the star, then flown right so the disc (radius
        // 300) crosses the left edge, then exactly tangent to it: the disc's
        // centre is 300 pt beyond the edge and it still touches.
        for centreX in [0.0, 640, 900, 940] {
            #expect(try placement(centre: Vector2(x: centreX, y: 0), on: surface) == nil)
        }
        // The same at a corner: the disc crossing the corner diagonally.
        #expect(try placement(centre: Vector2(x: 800, y: 560), on: surface) == nil)
        // One point past tangent, the disc has fully left and the arrow shows.
        #expect(try placement(centre: Vector2(x: 941, y: 0), on: surface) != nil)
    }

    // MARK: - Eight directions × wide/tall/square × 1×/2×/3×

    @Test(
        "The arrow is on the matching edge, collinear with centre and star, pointing at it",
        arguments: [
            // Camera centre (the ship) → the star's screen direction.
            (Vector2(x: -5000, y: 0), Vector2(x: 1, y: 0)),  // star right
            (Vector2(x: 5000, y: 0), Vector2(x: -1, y: 0)),  // star left
            (Vector2(x: 0, y: -5000), Vector2(x: 0, y: -1)),  // star above
            (Vector2(x: 0, y: 5000), Vector2(x: 0, y: 1)),  // star below
            (Vector2(x: -5000, y: -5000), Vector2(x: 1, y: -1)),  // above right
            (Vector2(x: 5000, y: -5000), Vector2(x: -1, y: -1)),  // above left
            (Vector2(x: -5000, y: 5000), Vector2(x: 1, y: 1)),  // below right
            (Vector2(x: 5000, y: 5000), Vector2(x: -1, y: 1)),  // below left
            // Off-axis: not an axis or a 45-degree diagonal, so a direction
            // snapped to eight octants fails the bearing assertion below.
            (Vector2(x: -5000, y: -1234), Vector2(x: 1, y: -1)),  // above right, shallow
        ],
        // Shapes and scales in one collection: `@Test` takes at most two
        // argument collections.
        [
            (1280.0, 720.0, 1.0), (1280.0, 720.0, 2.0), (1280.0, 720.0, 3.0),
            (720.0, 1280.0, 1.0), (720.0, 1280.0, 2.0), (720.0, 1280.0, 3.0),
            (800.0, 800.0, 1.0), (800.0, 800.0, 2.0), (800.0, 800.0, 3.0),
        ]
    )
    func eightDirectionsEveryShapeAndScale(
        directionCase: (centre: Vector2, sign: Vector2),
        shape: (width: Double, height: Double, scale: Double)
    ) throws {
        let size = (width: shape.width, height: shape.height)
        let scale = shape.scale
        let surface = try surface(widthPoints: size.width, heightPoints: size.height, scale: scale)
        let arrow = try #require(try placement(centre: directionCase.centre, on: surface))
        let sign = directionCase.sign

        // Points the expected way, as a unit vector.
        #expect(isNear(arrow.direction.x * arrow.direction.x
            + arrow.direction.y * arrow.direction.y, 1))
        if sign.x != 0 {
            #expect((arrow.direction.x > 0) == (sign.x > 0))
        } else {
            #expect(isNear(arrow.direction.x, 0))
        }
        if sign.y != 0 {
            #expect((arrow.direction.y > 0) == (sign.y > 0))
        } else {
            #expect(isNear(arrow.direction.y, 0))
        }

        // On the line from the surface centre to the star: the arrow's centre
        // is collinear with the surface centre and the direction (cross
        // product zero), on the star's side of the centre (dot product
        // positive), and the direction is the star's own bearing.
        let surfaceCentre = Vector2(x: size.width * scale / 2, y: size.height * scale / 2)
        let offset = Vector2(
            x: arrow.centrePixels.x - surfaceCentre.x,
            y: arrow.centrePixels.y - surfaceCentre.y
        )
        let offsetLength = (offset.x * offset.x + offset.y * offset.y).squareRoot()
        #expect(offsetLength > 0)
        #expect(isNear(
            (offset.x * arrow.direction.y - offset.y * arrow.direction.x) / offsetLength,
            0, within: 1e-6
        ))
        #expect(offset.x * arrow.direction.x + offset.y * arrow.direction.y > 0)

        // The direction is the star's own bearing: the normalised vector from
        // the surface centre to the star's view position. The star sits at the
        // world origin and the camera is centred on `centre`, so in view
        // coordinates (+y down) that vector is (-centre.x, centre.y).
        let bearing = Vector2(x: -directionCase.centre.x, y: directionCase.centre.y)
        let bearingLength = (bearing.x * bearing.x + bearing.y * bearing.y).squareRoot()
        #expect(isNear(arrow.direction.x, bearing.x / bearingLength, within: 1e-9))
        #expect(isNear(arrow.direction.y, bearing.y / bearingLength, within: 1e-9))

        // The centre is on the inset rectangle's edge, on the star's side: at
        // least one coordinate sits on its bound.
        let halfLength = OffScreenArrowPlacement.lengthPoints / 2
        let halfWidth = OffScreenArrowPlacement.widthPoints / 2
        let reach = ((halfLength * halfLength + halfWidth * halfWidth).squareRoot()
            + OffScreenArrowPlacement.edgeInsetPoints) * scale
        let onVerticalEdge = isNear(arrow.centrePixels.x, reach, within: 1e-6)
            || isNear(arrow.centrePixels.x, size.width * scale - reach, within: 1e-6)
        let onHorizontalEdge = isNear(arrow.centrePixels.y, reach, within: 1e-6)
            || isNear(arrow.centrePixels.y, size.height * scale - reach, within: 1e-6)
        #expect(onVerticalEdge || onHorizontalEdge)
        if sign.x > 0 {
            #expect(isNear(arrow.centrePixels.x, size.width * scale - reach, within: 1e-6)
                || onHorizontalEdge)
        }
        if sign.x < 0 {
            #expect(isNear(arrow.centrePixels.x, reach, within: 1e-6) || onHorizontalEdge)
        }
        if sign.y > 0 {
            #expect(isNear(arrow.centrePixels.y, size.height * scale - reach, within: 1e-6)
                || onVerticalEdge)
        }
        if sign.y < 0 {
            #expect(isNear(arrow.centrePixels.y, reach, within: 1e-6) || onVerticalEdge)
        }

        // Fully inside the surface, tip nearest the star, and the arrow's
        // size in points is the same at every scale.
        for vertex in [arrow.tipPixels, arrow.baseLeftPixels, arrow.baseRightPixels] {
            #expect(vertex.x >= 0 && vertex.x <= size.width * scale)
            #expect(vertex.y >= 0 && vertex.y <= size.height * scale)
        }
        let tipAlong = arrow.tipPixels.x * arrow.direction.x
            + arrow.tipPixels.y * arrow.direction.y
        let baseAlong = arrow.baseLeftPixels.x * arrow.direction.x
            + arrow.baseLeftPixels.y * arrow.direction.y
        #expect(tipAlong > baseAlong)
        let tipToBase = ((arrow.tipPixels.x - arrow.baseLeftPixels.x)
            * (arrow.tipPixels.x - arrow.baseLeftPixels.x)
            + (arrow.tipPixels.y - arrow.baseLeftPixels.y)
            * (arrow.tipPixels.y - arrow.baseLeftPixels.y)).squareRoot() / scale
        #expect(isNear(tipToBase, (halfLength * 2 * halfLength * 2
            + halfWidth * halfWidth).squareRoot(), within: 1e-6))
    }

    @Test("Flying straight away puts the arrow mid-edge, on the centre line")
    func straightAwayIsMidEdge() throws {
        let surface = try surface(widthPoints: 1280, heightPoints: 720)
        let arrow = try #require(try placement(centre: Vector2(x: 5000, y: 0), on: surface))
        #expect(isNear(arrow.centrePixels.y, 360))
        #expect(isNear(arrow.direction.x, -1))
        #expect(isNear(arrow.direction.y, 0))
    }

    @Test("Safe-area insets push the whole arrow clear of the cutout side")
    func safeAreaInsets() throws {
        let insets = SurfaceInsets(top: 0, left: 47, bottom: 21, right: 47)
        let surface = try surface(widthPoints: 1280, heightPoints: 720, insets: insets)
        // Star to the left: the arrow must clear the 47 pt left inset.
        let arrow = try #require(try placement(centre: Vector2(x: 5000, y: 0), on: surface))
        for vertex in [arrow.tipPixels, arrow.baseLeftPixels, arrow.baseRightPixels] {
            #expect(vertex.x >= insets.left)
            #expect(vertex.y >= insets.top && vertex.y <= 720 - insets.bottom)
        }
    }
}
