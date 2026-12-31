import Foundation
import SwiftSkySimulation

/// Where the pause HUD is drawn on one surface (033 FR-006, FR-007): the "Paused" label and the iOS
/// pause button, with the galaxy map button beside it (SKY-56). Pure, in view points from the top-left corner, +y down — the space taps arrive in — so
/// the drawn button and its hit area are one rectangle. Building one allocates nothing.
public enum PauseHUDPlacement {
    /// The button's side and hit target, and the gap to the safe area's edges, in points.
    public static let buttonSide = 44.0
    public static let margin = 16.0

    /// The gap under the button when the label has to move below it, between the map and pause buttons,
    /// and between the jump fuel plate and the boost button, in points.
    private static let gap = 8.0

    /// The top-right corner, inside the safe-area insets plus the margin.
    public static func buttonRect(surface: RenderSurface) -> CGRect {
        let x = Double(surface.widthPixels) / surface.backingScale
            - surface.safeAreaInsets.right - margin - buttonSide
        return snapped(x: x, y: surface.safeAreaInsets.top + margin, width: buttonSide, height: buttonSide, surface: surface)
    }

    /// The galaxy map button (SKY-56): left of the pause button.
    public static func mapButtonRect(surface: RenderSurface) -> CGRect {
        let pause = buttonRect(surface: surface)
        return snapped(
            x: pause.minX - gap - buttonSide, y: pause.minY, width: buttonSide, height: buttonSide, surface: surface
        )
    }

    /// Whether a tap at `viewPoint` is the map button's; never while it is not drawn.
    public static func mapButtonContains(_ viewPoint: Vector2, surface: RenderSurface, showsButton: Bool) -> Bool {
        showsButton && mapButtonRect(surface: surface).contains(CGPoint(x: viewPoint.x, y: viewPoint.y))
    }

    /// The boost button (SKY-126): the bottom-right corner, by the pause button's rules. Away from the
    /// pause button, so the label never has to make room for it.
    public static func boostButtonRect(surface: RenderSurface) -> CGRect {
        let y = Double(surface.heightPixels) / surface.backingScale
            - surface.safeAreaInsets.bottom - margin - buttonSide
        let x = Double(surface.widthPixels) / surface.backingScale
            - surface.safeAreaInsets.right - margin - buttonSide
        return snapped(x: x, y: y, width: buttonSide, height: buttonSide, surface: surface)
    }

    /// Whether a tap at `viewPoint` is the boost button's; never while it is not drawn.
    public static func boostButtonContains(_ viewPoint: Vector2, surface: RenderSurface, showsButton: Bool) -> Bool {
        showsButton && boostButtonRect(surface: surface).contains(CGPoint(x: viewPoint.x, y: viewPoint.y))
    }

    /// Whether a tap at `viewPoint` is the button's; never while the button is not drawn.
    public static func buttonContains(_ viewPoint: Vector2, surface: RenderSurface, showsButton: Bool) -> Bool {
        showsButton && buttonRect(surface: surface).contains(CGPoint(x: viewPoint.x, y: viewPoint.y))
    }

    /// Centred in the safe width at the top margin; below the top buttons if it would overlap one (large
    /// text, a narrow window).
    public static func labelRect(size: CGSize, surface: RenderSurface, showsButton: Bool) -> CGRect {
        let insets = surface.safeAreaInsets
        let safeWidth = Double(surface.widthPixels) / surface.backingScale - insets.left - insets.right
        let x = insets.left + (safeWidth - size.width) / 2
        let rect = snapped(x: x, y: insets.top + margin, width: size.width, height: size.height, surface: surface)
        let button = buttonRect(surface: surface)
        guard showsButton, rect.intersects(button) || rect.intersects(mapButtonRect(surface: surface))
        else { return rect }
        return snapped(x: x, y: button.maxY + gap, width: size.width, height: size.height, surface: surface)
    }

    /// The jump fuel plate (SKY-116): the bottom-left corner of the safe area inside the margin, scaled
    /// down when it is wider or taller than the room there. The boost button's corner is always left free
    /// (SKY-126), so the plate does not change size when the button comes and goes.
    public static func jumpPlateRect(size: CGSize, surface: RenderSurface) -> CGRect {
        let insets = surface.safeAreaInsets
        let bottom = Double(surface.heightPixels) / surface.backingScale - insets.bottom - margin
        let room = CGSize(
            width: Double(surface.widthPixels) / surface.backingScale - insets.left - insets.right - 2 * margin
                - buttonSide - gap,
            height: bottom - insets.top - margin
        )
        let scale = max(0, min(1, room.width / size.width, room.height / size.height))
        let height = size.height * scale
        return snapped(
            x: insets.left + margin, y: bottom - height, width: size.width * scale, height: height,
            surface: surface
        )
    }

    /// The rectangle with its origin on a whole surface pixel.
    private static func snapped(
        x: Double, y: Double, width: Double, height: Double, surface: RenderSurface
    ) -> CGRect {
        let scale = surface.backingScale
        return CGRect(x: (x * scale).rounded() / scale, y: (y * scale).rounded() / scale, width: width, height: height)
    }

    /// The corners in clip space (edges at ±1, +y up), in triangle-strip order: bottom-left,
    /// bottom-right, top-left, top-right, as `swiftsky_sprite_vertex` expects them.
    static func clipCorners(of rect: CGRect, surface: RenderSurface) -> (Vector2, Vector2, Vector2, Vector2) {
        let x = 2 * surface.backingScale / Double(surface.widthPixels)
        let y = 2 * surface.backingScale / Double(surface.heightPixels)
        let left = rect.minX * x - 1
        let right = rect.maxX * x - 1
        let top = 1 - rect.minY * y
        let bottom = 1 - rect.maxY * y
        return (
            Vector2(x: left, y: bottom), Vector2(x: right, y: bottom),
            Vector2(x: left, y: top), Vector2(x: right, y: top)
        )
    }
}
