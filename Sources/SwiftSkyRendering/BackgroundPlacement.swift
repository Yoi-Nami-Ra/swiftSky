import SwiftSkySimulation

/// Where the space background is drawn on one surface (SKY-35): scaled to cover the surface with its
/// aspect ratio kept, and centred, so the overflow is cropped evenly on both sides. Fixed to the screen:
/// no camera. Like `ShipSpritePlacement`, a plain value whose corners are drawn as they are.
struct BackgroundPlacement: Sendable, Equatable {
    /// The image's rectangle in surface pixels, from the top-left corner, +y down. It reaches beyond the
    /// surface on one axis, and the rasteriser crops it.
    let origin: Vector2
    let size: Vector2

    let surfaceWidthPixels: Double
    let surfaceHeightPixels: Double

    /// `nil` for a zero-area surface or image.
    init?(imageWidth: Int, imageHeight: Int, surface: RenderSurface) {
        guard surface.isRenderable, imageWidth > 0, imageHeight > 0 else { return nil }
        let width = Double(surface.widthPixels)
        let height = Double(surface.heightPixels)
        let scale = max(width / Double(imageWidth), height / Double(imageHeight))
        size = Vector2(x: Double(imageWidth) * scale, y: Double(imageHeight) * scale)
        origin = Vector2(x: (width - size.x) / 2, y: (height - size.y) / 2)
        surfaceWidthPixels = width
        surfaceHeightPixels = height
    }

    /// The corners in clip space, in triangle-strip order: bottom-left, bottom-right, top-left,
    /// top-right, as `swiftsky_sprite_vertex` expects them.
    var clipCorners: (Vector2, Vector2, Vector2, Vector2) {
        let left = origin.x / surfaceWidthPixels * 2 - 1
        let right = (origin.x + size.x) / surfaceWidthPixels * 2 - 1
        let top = 1 - origin.y / surfaceHeightPixels * 2
        let bottom = 1 - (origin.y + size.y) / surfaceHeightPixels * 2
        return (
            Vector2(x: left, y: bottom), Vector2(x: right, y: bottom),
            Vector2(x: left, y: top), Vector2(x: right, y: top)
        )
    }
}
