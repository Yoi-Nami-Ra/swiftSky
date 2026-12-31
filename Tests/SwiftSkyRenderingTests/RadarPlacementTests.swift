import CoreGraphics
import SwiftSkySimulation
import Testing

@testable import SwiftSkyRendering

private let phone = RenderSurface(
    widthPixels: 1170, heightPixels: 2532, backingScale: 3,
    safeAreaInsets: SurfaceInsets(top: 47, left: 0, bottom: 34, right: 0)
)

private func indicator(
    at position: Vector2, size: Double = 60, kind: BodyKind = .station,
    surface: RenderSurface = phone, zoom: Double = 1
) -> OffScreenArrowPlacement? {
    OffScreenArrowPlacement(
        targetPosition: position, size: size, kind: kind,
        camera: Camera(surface: surface, centre: .zero, zoom: zoom), surface: surface
    )
}

private func distance(_ a: Vector2, _ b: Vector2) -> Double {
    ((a.x - b.x) * (a.x - b.x) + (a.y - b.y) * (a.y - b.y)).squareRoot()
}

/// Every vertex inside the surface and its safe area, and every pair apart.
private func checkLayout(_ radar: RadarPlacement, button: CGRect?) throws {
    for index in 0..<radar.count {
        let item = try #require(radar.indicators[index])
        let vertices = [item.tipPixels, item.baseLeftPixels, item.baseRightPixels, item.backPixels ?? item.tipPixels]
        for vertex in vertices {
            #expect(vertex.x >= 0 && vertex.x <= 1170)
            #expect(vertex.y >= 47 * 3 && vertex.y <= 2532 - 34 * 3)
            if let button {
                #expect(!button.contains(CGPoint(x: vertex.x / 3, y: vertex.y / 3)))
            }
        }
        for other in 0..<index {
            let earlier = try #require(radar.indicators[other])
            #expect(distance(item.centre, earlier.centre) >= item.radius + earlier.radius)
        }
    }
}

/// SKY-44: the radar layer's pure placement.
@Suite("RadarPlacement")
struct RadarPlacementTests {
    @Test("A body on screen shows nothing; an off-screen planet and station each show their own shape")
    func onAndOffScreen() throws {
        #expect(indicator(at: .zero) == nil)
        let planet = try #require(indicator(at: Vector2(x: 3000, y: 0), size: 200, kind: .planet))
        let station = try #require(indicator(at: Vector2(x: -3000, y: 0)))
        #expect(planet.backPixels == nil)
        #expect(station.backPixels != nil)
        #expect(planet.tipPixels.x > planet.baseLeftPixels.x)
        #expect(station.tipPixels.x < station.backPixels!.x)
    }

    @Test("The indicator stays until the drawn pixels reach the screen, at every zoom",
          arguments: [BodyKind.star, .planet, .station], [CameraZoom.minimum, 1, CameraZoom.maximum])
    func noGap(kind: BodyKind, zoom: Double) {
        // The screen's right edge is 195 pt from the centre.
        let drawn = 300 * zoom * OffScreenArrowPlacement.solidFraction(of: kind)
        let shown = indicator(at: Vector2(x: (195 + drawn + 1) / zoom, y: 0), size: 600, kind: kind, zoom: zoom)
        let hidden = indicator(at: Vector2(x: (195 + drawn - 1) / zoom, y: 0), size: 600, kind: kind, zoom: zoom)
        #expect(shown != nil)
        #expect(hidden == nil)
    }

    @Test("Objects in one direction stack along the edge, the first keeping its place")
    func stacking() throws {
        var radar = RadarPlacement()
        let first = try #require(indicator(at: Vector2(x: 3000, y: 100)))
        for step in 0..<3 {
            radar.add(try #require(indicator(at: Vector2(x: 3000 + Double(step), y: 100))), distance: Double(step))
        }
        radar.arrange(avoiding: nil)
        #expect(radar.indicators[0]?.centre == first.centre)
        for index in 1..<3 {
            #expect(radar.indicators[index]?.centre.x == first.centre.x)
        }
        try checkLayout(radar, button: nil)
    }

    @Test("Sixteen in one direction all fit; a seventeenth replaces the farthest only if nearer")
    func capacity() throws {
        var radar = RadarPlacement()
        let item = try #require(indicator(at: Vector2(x: 0, y: 3000)))
        for step in 0..<RadarPlacement.capacity { radar.add(item, distance: Double(10 + step)) }
        let near = try #require(indicator(at: Vector2(x: 3000, y: 0), size: 200, kind: .planet))
        radar.add(near, distance: 100)
        #expect(radar.count == 16)
        #expect(radar.indicators[15] == item)
        radar.add(near, distance: 1)
        #expect(radar.count == 16)
        #expect(radar.indicators[15] == near)
        radar.arrange(avoiding: nil)
        try checkLayout(radar, button: nil)
    }

    @Test("Indicators keep clear of the pause button")
    func pauseButton() throws {
        let button = PauseHUDPlacement.buttonRect(surface: phone)
        // Aim straight at the button's centre.
        let target = Vector2(x: (button.midX - 195) * 40, y: (422 - button.midY) * 40)
        var radar = RadarPlacement()
        let item = try #require(indicator(at: target, size: 600, kind: .star))
        #expect(button.insetBy(dx: -item.radius, dy: -item.radius).contains(CGPoint(x: item.centre.x, y: item.centre.y)))
        radar.add(item, distance: 1)
        radar.add(try #require(indicator(at: target)), distance: 2)
        radar.arrange(avoiding: button)
        try checkLayout(radar, button: button)
    }

    @Test("Indicators keep clear of the map button, given as one rectangle with the pause button")
    func mapButton() throws {
        let map = PauseHUDPlacement.mapButtonRect(surface: phone)
        let both = PauseHUDPlacement.buttonRect(surface: phone).union(map)
        // Aim straight at the map button's centre.
        let target = Vector2(x: (map.midX - 195) * 40, y: (422 - map.midY) * 40)
        var radar = RadarPlacement()
        let item = try #require(indicator(at: target, size: 600, kind: .star))
        #expect(map.insetBy(dx: -item.radius, dy: -item.radius).contains(CGPoint(x: item.centre.x, y: item.centre.y)))
        radar.add(item, distance: 1)
        radar.add(try #require(indicator(at: target)), distance: 2)
        radar.arrange(avoiding: both)
        try checkLayout(radar, button: both)
    }

    /// The plate's usual size, and one that spans the phone's whole width at large text sizes.
    @Test("Indicators keep clear of the jump fuel plate", arguments: [
        CGSize(width: 240, height: 60), CGSize(width: 600, height: 300),
    ])
    func jumpPlate(size: CGSize) throws {
        let plate = PauseHUDPlacement.jumpPlateRect(size: size, surface: phone)
        // Aim straight at the plate's centre, and at its corner of the screen.
        for aim in [Vector2(x: plate.midX, y: plate.midY), Vector2(x: plate.minX, y: plate.maxY)] {
            let target = Vector2(x: (aim.x - 195) * 40, y: (422 - aim.y) * 40)
            var radar = RadarPlacement()
            let item = try #require(indicator(at: target, size: 600, kind: .star))
            #expect(plate.contains(CGPoint(x: item.centre.x, y: item.centre.y)))
            radar.add(item, distance: 1)
            radar.add(try #require(indicator(at: target)), distance: 2)
            radar.arrange(avoiding: PauseHUDPlacement.buttonRect(surface: phone), plate: plate)
            try checkLayout(radar, button: plate)
        }
    }

    @Test("Indicators keep clear of the boost button, beside the widest fuel plate")
    func boostButton() throws {
        let boost = PauseHUDPlacement.boostButtonRect(surface: phone)
        let plate = PauseHUDPlacement.jumpPlateRect(size: CGSize(width: 600, height: 60), surface: phone)
        let pause = PauseHUDPlacement.buttonRect(surface: phone)
        let target = Vector2(x: (boost.midX - 195) * 40, y: (422 - boost.midY) * 40)
        var radar = RadarPlacement()
        let item = try #require(indicator(at: target, size: 600, kind: .star))
        #expect(boost.insetBy(dx: -item.radius, dy: -item.radius).contains(CGPoint(x: item.centre.x, y: item.centre.y)))
        radar.add(item, distance: 1)
        radar.add(try #require(indicator(at: target)), distance: 2)
        radar.arrange(avoiding: pause, plate: plate, boost: boost)
        for rect in [boost, plate, pause] { try checkLayout(radar, button: rect) }
    }
}
