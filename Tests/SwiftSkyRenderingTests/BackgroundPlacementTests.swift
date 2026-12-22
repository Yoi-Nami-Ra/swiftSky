import SwiftSkySimulation
import Testing

@testable import SwiftSkyRendering

/// The space background's fill-and-crop maths (SKY-35).
@Suite("BackgroundPlacement")
struct BackgroundPlacementTests {
    /// Wide, tall, square and image-shaped surfaces, in points.
    static let surfaces: [(Double, Double)] = [(1_280, 400), (402, 874), (600, 600), (960, 540)]

    @Test("Covers the surface, keeps the aspect ratio and crops evenly", arguments: surfaces, [1.0, 2.0, 3.0])
    func coversKeepsAspectAndCentres(points: (Double, Double), scale: Double) throws {
        let surface = RenderSurface(
            widthPixels: UInt32(points.0 * scale), heightPixels: UInt32(points.1 * scale), backingScale: scale
        )
        let placement = try #require(BackgroundPlacement(imageWidth: 1_920, imageHeight: 1_080, surface: surface))
        let width = Double(surface.widthPixels)
        let height = Double(surface.heightPixels)

        #expect(placement.size.x >= width - 1e-9)
        #expect(placement.size.y >= height - 1e-9)
        #expect(abs(placement.size.x / placement.size.y - 16.0 / 9.0) < 1e-9)
        // One axis fits exactly: no more is cropped than covering needs.
        #expect(abs(placement.size.x - width) < 1e-9 || abs(placement.size.y - height) < 1e-9)
        // Centred: the same overflow on both sides.
        #expect(abs(-placement.origin.x - (placement.origin.x + placement.size.x - width)) < 1e-9)
        #expect(abs(-placement.origin.y - (placement.origin.y + placement.size.y - height)) < 1e-9)

        let (bottomLeft, _, _, topRight) = placement.clipCorners
        #expect(bottomLeft.x <= -1 + 1e-9 && bottomLeft.y <= -1 + 1e-9)
        #expect(topRight.x >= 1 - 1e-9 && topRight.y >= 1 - 1e-9)
        #expect(abs(bottomLeft.x + topRight.x) < 1e-9)
        #expect(abs(bottomLeft.y + topRight.y) < 1e-9)
    }

    @Test("A zero-area surface has no placement")
    func zeroArea() {
        let surface = RenderSurface(widthPixels: 0, heightPixels: 100, backingScale: 2)
        #expect(BackgroundPlacement(imageWidth: 1_920, imageHeight: 1_080, surface: surface) == nil)
    }

    @Test("The bundled image decodes at its expected size")
    func bundledImageDecodes() throws {
        let url = try #require(BackgroundSprite.bundledURL)
        let bitmap = try ShipImageBitmap(
            contentsOf: url,
            expectedWidth: BackgroundSprite.widthPixels,
            expectedHeight: BackgroundSprite.heightPixels
        )
        #expect(bitmap.bytes.count == 1_920 * 1_080 * 4)
    }
}
