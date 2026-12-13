#if SWIFTSKY_INSTRUMENTATION
import Foundation
import SwiftSkySimulation

/// The debug world grid's look, in one place (023 research R8): a thin dark-grey line at every multiple
/// of 100 world units, fainter than the order overlay so the overlay reads over it.
enum WorldGridStyle {
    /// World units between lines. One unit is one point (005).
    static let spacing = 100.0

    /// Line width in points.
    static let lineWidth = 1.0

    /// sRGB grey 0.12 as linear premultiplied RGBA, as the shader writes into the sRGB surface.
    /// Converted once, like `OrderOverlayStyle.colour`.
    static let colour: SIMD4<Float> = {
        let encoded = 0.12
        let linear = Float(encoded <= 0.04045 ? encoded / 12.92 : pow((encoded + 0.055) / 1.055, 2.4))
        return SIMD4(linear, linear, linear, 1)
    }()
}

/// What one frame draws of the debug grid, from the camera, in the units the shader uses (023 contract
/// C8, research R6, R7).
///
/// The camera's centre is reduced modulo the spacing here, in `Double`, so the shader works with small
/// numbers however far the ship is from the origin: the line at world x = `k × spacing` is at view x
/// `halfWidth − phase.x + m × spacing` for some whole `m`. Built every frame, kept by nothing; building
/// one allocates nothing.
struct WorldGrid: Equatable {
    /// The camera centre modulo the spacing, each coordinate in [−50, 50], in points.
    let phase: Vector2

    /// The surface's centre in pixels, unrounded: `(halfWidth × scale, halfHeight × scale)`.
    let centrePixels: Vector2

    /// The backing scale: pixels per point.
    let scale: Double

    init(camera: Camera, surface: RenderSurface) {
        let spacing = WorldGridStyle.spacing
        phase = Vector2(
            x: camera.centre.x.remainder(dividingBy: spacing),
            y: camera.centre.y.remainder(dividingBy: spacing)
        )
        scale = surface.backingScale
        centrePixels = Vector2(x: camera.halfWidth * scale, y: camera.halfHeight * scale)
    }
}
#endif
