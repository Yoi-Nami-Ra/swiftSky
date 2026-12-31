import CoreGraphics
import SwiftSkySimulation

/// Where the galaxy map's systems are drawn (SKY-56, research R10).
enum GalaxyMapLayout {
    /// Fits map positions into `size` less `inset` on every side: +y up, the aspect kept, centred. Positions
    /// with no extent along an axis sit in its middle.
    static func points(for positions: [Vector2], in size: CGSize, inset: CGFloat) -> [CGPoint] {
        let xs = positions.map(\.x)
        let ys = positions.map(\.y)
        guard let minX = xs.min(), let maxX = xs.max(), let minY = ys.min(), let maxY = ys.max() else { return [] }
        let width = maxX - minX
        let height = maxY - minY
        let scales = [
            width > 0 ? Double(max(0, size.width - 2 * inset)) / width : nil,
            height > 0 ? Double(max(0, size.height - 2 * inset)) / height : nil,
        ]
        let scale = scales.compactMap(\.self).min() ?? 0
        return positions.map { position in
            CGPoint(
                x: size.width / 2 + (position.x - (minX + maxX) / 2) * scale,
                y: size.height / 2 - (position.y - (minY + maxY) / 2) * scale
            )
        }
    }
}
