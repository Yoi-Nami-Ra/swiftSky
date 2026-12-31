import SwiftSkyRendering
import SwiftSkySimulation
import Testing

@testable import SwiftSkyPlatform

@Suite("Zoom input")
struct ZoomInputTests {
    @Test("Scrolling up zooms in, down zooms out, and the two cancel")
    func scrollFactor() {
        #expect(ScrollZoom.factor(deltaY: 0, isPrecise: true) == 1)
        #expect(ScrollZoom.factor(deltaY: 3, isPrecise: false) > 1)
        #expect(ScrollZoom.factor(deltaY: -3, isPrecise: false) < 1)
        let there = ScrollZoom.factor(deltaY: 40, isPrecise: true)
        #expect(abs(there * ScrollZoom.factor(deltaY: -40, isPrecise: true) - 1) < 1e-12)
    }

    @Test("A tap at a non-default zoom orders the world point drawn under it",
          arguments: [CameraZoom.minimum, CameraZoom.maximum])
    func orderAtZoom(zoom: Double) throws {
        let surface = RenderSurface(widthPixels: 800, heightPixels: 600, backingScale: 1)
        let camera = try #require(Camera(surface: surface, centre: Vector2(x: 10, y: 20), zoom: zoom))
        var state = SimulationState()
        let outcome = MoveOrderRequest(viewPoint: Vector2(x: 500, y: 200))
            .apply(to: &state, camera: camera, system: nil)
        #expect(outcome == .ordered(destination: Vector2(x: 10 + 100 / zoom, y: 20 + 100 / zoom), dockTarget: nil))
    }
}
