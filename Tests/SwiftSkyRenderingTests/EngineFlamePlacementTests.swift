import Foundation
import SwiftSkySimulation
import Testing

@testable import SwiftSkyRendering

/// SKY-41 (031): thruster pair by sign and flame placement maths at 1×, 2×, 3×
/// (contract C4, C5). Heading zero faces +x: forward is screen-right, left is
/// screen-up, the centre of an 800×600 pt surface is (400, 300) pt.
@Suite("EngineFlamePlacement")
struct EngineFlamePlacementTests {
    private func placement(
        scale: Double,
        heading: Double = 0,
        activity: EngineActivity
    ) throws -> EngineFlamePlacement {
        let surface = RenderSurface(
            widthPixels: UInt32(800 * scale), heightPixels: UInt32(600 * scale),
            backingScale: scale
        )
        let camera = try #require(Camera(surface: surface, centre: .zero))
        return try #require(EngineFlamePlacement(
            position: .zero, heading: heading, camera: camera, surface: surface,
            activity: activity, maxAngularAcceleration: 2 * .pi
        ))
    }

    @Test("Nothing firing places no flames, and no camera places nothing")
    func quiet() throws {
        let placed = try placement(scale: 2, activity: .zero)
        #expect(placed.count == 0)
        let surface = RenderSurface(widthPixels: 1600, heightPixels: 1200, backingScale: 2)
        #expect(EngineFlamePlacement(
            position: .zero, heading: 0, camera: nil, surface: surface,
            activity: EngineActivity(thrust: 1, angularAcceleration: 1),
            maxAngularAcceleration: 2 * .pi
        ) == nil)
    }

    @Test(
        "Main plume at the tail, pointing backwards, scaled by backing scale",
        arguments: [1.0, 2.0, 3.0]
    )
    func mainPlume(scale: Double) throws {
        let placed = try placement(
            scale: scale, activity: EngineActivity(thrust: 1, angularAcceleration: 0)
        )
        #expect(placed.count == 1)
        let flame = try #require(placed.flames[0])
        #expect(flame.kind == .main)
        // Centre (400, 300) pt; nozzle 0.40 ship lengths (16 pt) behind it.
        #expect(abs(flame.origin.x - 384 * scale) < 1e-9)
        #expect(abs(flame.origin.y - 300 * scale) < 1e-9)
        #expect(flame.direction == Vector2(x: -1, y: 0))
        #expect(abs(flame.lengthPixels - 40 * scale) < 1e-9)
        #expect(flame.intensity == 1)
    }

    @Test("Half thrust shortens and dims the main plume")
    func halfThrust() throws {
        let placed = try placement(
            scale: 2, activity: EngineActivity(thrust: 0.5, angularAcceleration: 0)
        )
        let flame = try #require(placed.flames[0])
        // Intensity is rescaled from the 0.02 deadband: (0.5 - 0.02) / 0.98.
        let intensity = 0.48 / 0.98
        #expect(abs(flame.lengthPixels - 80 * (0.30 + 0.70 * intensity)) < 1e-9)
        #expect(abs(flame.intensity - intensity) < 1e-12)
    }

    @Test("Activity at or below the deadbands places no flames")
    func deadband() throws {
        // Rounding noise and tiny corrections stay dark (031 FR-004).
        let noise = try placement(
            scale: 2,
            activity: EngineActivity(thrust: 0.001, angularAcceleration: 1e-12)
        )
        #expect(noise.count == 0)
        let atThreshold = try placement(
            scale: 2,
            activity: EngineActivity(
                thrust: EngineFlamePlacement.thrustDeadband,
                angularAcceleration: 2 * .pi
                    * EngineFlamePlacement.angularDeadbandFraction
            )
        )
        #expect(atThreshold.count == 0)
        // Just above either deadband, the matching flame appears.
        let thrust = try placement(
            scale: 2, activity: EngineActivity(thrust: 0.03, angularAcceleration: 0)
        )
        #expect(thrust.count == 1)
        let turn = try placement(
            scale: 2,
            activity: EngineActivity(thrust: 0, angularAcceleration: 0.03 * 2 * .pi)
        )
        #expect(turn.count == 2)
    }

    @Test(
        "Counter-clockwise acceleration fires nose-right and tail-left, jets outward",
        arguments: [1.0, 2.0, 3.0]
    )
    func counterClockwisePair(scale: Double) throws {
        // Exhaust outward, reaction inward: the nose-right jet pushes the nose
        // left and the tail-left jet pushes the tail right — counter-clockwise.
        let placed = try placement(
            scale: scale, activity: EngineActivity(thrust: 0, angularAcceleration: 2 * .pi)
        )
        #expect(placed.count == 2)
        let nose = try #require(placed.flames[0])
        let tail = try #require(placed.flames[1])
        #expect(nose.kind == .noseRight)
        #expect(tail.kind == .tailLeft)
        // Nose: 0.28 lengths forward, 0.14 right (screen-down at heading zero),
        // on the hull there rather than in empty space beside it.
        #expect(abs(nose.origin.x - (400 + 11.2) * scale) < 1e-9)
        #expect(abs(nose.origin.y - (300 + 5.6) * scale) < 1e-9)
        #expect(nose.direction == Vector2(x: 0, y: 1))
        // Tail: 0.30 lengths back, 0.36 left (screen-up).
        #expect(abs(tail.origin.x - (400 - 12) * scale) < 1e-9)
        #expect(abs(tail.origin.y - (300 - 14.4) * scale) < 1e-9)
        #expect(tail.direction == Vector2(x: 0, y: -1))
        #expect(nose.intensity == 1)
    }

    @Test("Clockwise acceleration fires the mirrored pair")
    func clockwisePair() throws {
        let placed = try placement(
            scale: 2, activity: EngineActivity(thrust: 0, angularAcceleration: -2 * .pi)
        )
        #expect(placed.count == 2)
        #expect(placed.flames[0]?.kind == .noseLeft)
        #expect(placed.flames[1]?.kind == .tailRight)
        #expect(placed.flames[0]?.direction == Vector2(x: 0, y: -1))
        #expect(placed.flames[1]?.direction == Vector2(x: 0, y: 1))
    }

    @Test("Main plume and a thruster pair together place three flames")
    func threeFlames() throws {
        let placed = try placement(
            scale: 2, activity: EngineActivity(thrust: 0.5, angularAcceleration: .pi)
        )
        #expect(placed.count == 3)
        #expect(placed.flames[0]?.kind == .main)
        #expect(abs((placed.flames[1]?.intensity ?? 0) - 0.48 / 0.98) < 1e-12)
    }

    @Test("At heading π/2 the ship faces screen-up and the plume points down")
    func headingQuarterTurn() throws {
        let placed = try placement(
            scale: 2, heading: .pi / 2,
            activity: EngineActivity(thrust: 1, angularAcceleration: 0)
        )
        let flame = try #require(placed.flames[0])
        #expect(abs(flame.origin.x - 800) < 1e-9)
        #expect(abs(flame.origin.y - (600 + 32)) < 1e-9)
        #expect(abs(flame.direction.x) < 1e-9)
        #expect(abs(flame.direction.y - 1) < 1e-9)
    }
}
