import Foundation
import SwiftSkySimulation
import Testing

@testable import SwiftSkyRendering

/// Where the pause and map buttons and the "Paused" label go (033 FR-006, FR-007, SC-002, 035 SC-003).
@Suite("PauseHUDPlacement")
struct PauseHUDPlacementTests {
    static let insets = SurfaceInsets(top: 59, left: 20, bottom: 34, right: 10)

    /// Wide, tall, square and narrow surfaces in points, at 1×, 2× and 3×, with and without insets.
    static let surfaces: [RenderSurface] = [(1280.0, 720.0), (390.0, 844.0), (600.0, 600.0), (200.0, 800.0)]
        .flatMap { width, height in
            [1.0, 2.0, 3.0].flatMap { scale in
                [SurfaceInsets.zero, insets].map { insets in
                    RenderSurface(
                        widthPixels: UInt32(width * scale), heightPixels: UInt32(height * scale),
                        backingScale: scale, safeAreaInsets: insets
                    )
                }
            }
        }

    /// A label at the standard text size and one at a very large one, with fractional sizes.
    static let labelSizes = [CGSize(width: 103, height: 43), CGSize(width: 260, height: 83)]

    private func wholePixels(_ rect: CGRect, _ surface: RenderSurface) -> Bool {
        let x = Double(rect.minX) * surface.backingScale, y = Double(rect.minY) * surface.backingScale
        return abs(x - x.rounded()) < 1e-9 && abs(y - y.rounded()) < 1e-9
    }

    @Test("The button is in the top-right corner, inside the insets plus the margin", arguments: surfaces)
    func button(surface: RenderSurface) {
        let rect = PauseHUDPlacement.buttonRect(surface: surface)
        let width = Double(surface.widthPixels) / surface.backingScale
        #expect(rect.width == 44 && rect.height == 44)
        #expect(Double(rect.maxX) == width - surface.safeAreaInsets.right - 16)
        #expect(Double(rect.minY) == surface.safeAreaInsets.top + 16)
        #expect(wholePixels(rect, surface))
    }

    @Test("The hit area is the button's rectangle, and only while it is drawn", arguments: surfaces)
    func hitArea(surface: RenderSurface) {
        let rect = PauseHUDPlacement.buttonRect(surface: surface)
        let inside = [(rect.minX, rect.minY), (rect.midX, rect.midY), (rect.maxX - 0.01, rect.maxY - 0.01)]
        let outside = [
            (rect.minX - 0.01, rect.midY), (rect.maxX + 0.01, rect.midY),
            (rect.midX, rect.minY - 0.01), (rect.midX, rect.maxY + 0.01),
        ]
        for (x, y) in inside {
            let point = Vector2(x: x, y: y)
            #expect(PauseHUDPlacement.buttonContains(point, surface: surface, showsButton: true))
            #expect(!PauseHUDPlacement.buttonContains(point, surface: surface, showsButton: false))
        }
        for (x, y) in outside {
            #expect(!PauseHUDPlacement.buttonContains(Vector2(x: x, y: y), surface: surface, showsButton: true))
        }
    }

    @Test("The map button is 8 points left of the pause button, and its hit area is its rectangle", arguments: surfaces)
    func mapButton(surface: RenderSurface) {
        let rect = PauseHUDPlacement.mapButtonRect(surface: surface)
        let pause = PauseHUDPlacement.buttonRect(surface: surface)
        #expect(rect.width == 44 && rect.height == 44 && wholePixels(rect, surface))
        #expect(Double(rect.maxX) == Double(pause.minX) - 8)
        #expect(rect.minY == pause.minY)
        #expect(Double(rect.minX) >= surface.safeAreaInsets.left)
        let centre = Vector2(x: rect.midX, y: rect.midY)
        #expect(PauseHUDPlacement.mapButtonContains(centre, surface: surface, showsButton: true))
        #expect(!PauseHUDPlacement.mapButtonContains(centre, surface: surface, showsButton: false))
        #expect(!PauseHUDPlacement.buttonContains(centre, surface: surface, showsButton: true))
        for outside in [Vector2(x: rect.minX - 0.01, y: rect.midY), Vector2(x: rect.maxX + 0.01, y: rect.midY)] {
            #expect(!PauseHUDPlacement.mapButtonContains(outside, surface: surface, showsButton: true))
        }
    }

    @Test("The boost button is in the bottom-right corner, and its hit area is its rectangle", arguments: surfaces)
    func boostButton(surface: RenderSurface) {
        let rect = PauseHUDPlacement.boostButtonRect(surface: surface)
        let width = Double(surface.widthPixels) / surface.backingScale
        let height = Double(surface.heightPixels) / surface.backingScale
        #expect(rect.width == 44 && rect.height == 44 && wholePixels(rect, surface))
        #expect(Double(rect.maxX) == width - surface.safeAreaInsets.right - 16)
        #expect(Double(rect.maxY) == height - surface.safeAreaInsets.bottom - 16)
        #expect(!rect.intersects(PauseHUDPlacement.buttonRect(surface: surface)))
        let centre = Vector2(x: rect.midX, y: rect.midY)
        #expect(PauseHUDPlacement.boostButtonContains(centre, surface: surface, showsButton: true))
        #expect(!PauseHUDPlacement.boostButtonContains(centre, surface: surface, showsButton: false))
        let outside = Vector2(x: rect.minX - 0.01, y: rect.midY)
        #expect(!PauseHUDPlacement.boostButtonContains(outside, surface: surface, showsButton: true))
    }

    @Test("The label is centred in the safe width and never under a button", arguments: surfaces, labelSizes)
    func label(surface: RenderSurface, size: CGSize) {
        let insets = surface.safeAreaInsets
        let width = Double(surface.widthPixels) / surface.backingScale
        let centre = insets.left + (width - insets.left - insets.right) / 2
        for showsButton in [false, true] {
            let rect = PauseHUDPlacement.labelRect(size: size, surface: surface, showsButton: showsButton)
            #expect(rect.size == size)
            #expect(abs(Double(rect.midX) - centre) <= 0.5 / surface.backingScale + 1e-9)
            #expect(Double(rect.minY) >= insets.top + 16 - 1e-9)
            #expect(wholePixels(rect, surface))
            if showsButton {
                #expect(!rect.intersects(PauseHUDPlacement.buttonRect(surface: surface)))
                #expect(!rect.intersects(PauseHUDPlacement.mapButtonRect(surface: surface)))
            } else {
                #expect(abs(Double(rect.minY) - (insets.top + 16)) <= 0.5 / surface.backingScale + 1e-9)
            }
        }
    }

    @Test("A label that would overlap the button moves 8 points below it")
    func narrowSurface() {
        let surface = RenderSurface(widthPixels: 400, heightPixels: 1600, backingScale: 2)
        let size = CGSize(width: 103, height: 43)
        let rect = PauseHUDPlacement.labelRect(size: size, surface: surface, showsButton: true)
        #expect(Double(rect.minY) == Double(PauseHUDPlacement.buttonRect(surface: surface).maxY) + 8)
    }

    @Test("A label that would overlap only the map button moves below it")
    func underMapButton() {
        // 390 points wide: the pause button starts at 330, the map button at 278, the label ends at 295.
        let surface = RenderSurface(widthPixels: 780, heightPixels: 1688, backingScale: 2)
        let size = CGSize(width: 200, height: 43)
        let rect = PauseHUDPlacement.labelRect(size: size, surface: surface, showsButton: true)
        #expect(Double(rect.minY) == Double(PauseHUDPlacement.mapButtonRect(surface: surface).maxY) + 8)
    }

    @Test("The jump fuel plate sits bottom-left inside the safe area, and shrinks to fit", arguments: surfaces)
    func jumpPlate(surface: RenderSurface) {
        let insets = surface.safeAreaInsets
        let width = Double(surface.widthPixels) / surface.backingScale
        let bottom = Double(surface.heightPixels) / surface.backingScale - insets.bottom - 16
        let small = PauseHUDPlacement.jumpPlateRect(size: CGSize(width: 80, height: 40), surface: surface)
        #expect(small.size == CGSize(width: 80, height: 40))
        #expect(wholePixels(small, surface))
        for size in [CGSize(width: 80, height: 40), CGSize(width: 5_000, height: 100), CGSize(width: 100, height: 5_000)] {
            let rect = PauseHUDPlacement.jumpPlateRect(size: size, surface: surface)
            #expect(abs(Double(rect.minX) - insets.left - 16) <= 0.5 / surface.backingScale + 1e-9)
            #expect(abs(Double(rect.maxY) - bottom) <= 0.5 / surface.backingScale + 1e-9)
            #expect(Double(rect.maxX) <= width - insets.right - 16 + 0.5 / surface.backingScale + 1e-9)
            #expect(Double(rect.minY) >= insets.top + 16 - 0.5 / surface.backingScale - 1e-9)
            #expect(!rect.intersects(PauseHUDPlacement.boostButtonRect(surface: surface)))
        }
    }

    @Test("The corners are in clip space, in strip order")
    func clipCorners() {
        let surface = RenderSurface(widthPixels: 800, heightPixels: 400, backingScale: 2)
        let (a, b, c, d) = PauseHUDPlacement.clipCorners(
            of: CGRect(x: 100, y: 50, width: 100, height: 50), surface: surface
        )
        #expect(a == Vector2(x: -0.5, y: 0))
        #expect(b == Vector2(x: 0, y: 0))
        #expect(c == Vector2(x: -0.5, y: 0.5))
        #expect(d == Vector2(x: 0, y: 0.5))
    }
}
