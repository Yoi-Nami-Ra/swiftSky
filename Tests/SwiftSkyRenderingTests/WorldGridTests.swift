#if SWIFTSKY_INSTRUMENTATION
import SwiftSkySimulation
import Testing

@testable import SwiftSkyRendering

/// The debug grid's placement maths (023 contract C8, FR-016). No Metal device: what the tests check is
/// what the uniforms carry.
@Suite("WorldGrid")
struct WorldGridTests {
    private static let centres: [Vector2] = [
        Vector2(x: 0, y: 0), Vector2(x: 1_000_000, y: -1_000_000), Vector2(x: -999_999.75, y: 123_456.125),
        Vector2(x: 49.5, y: -50.5), Vector2(x: -0.001, y: 0.001), Vector2(x: 150.25, y: -250.75),
        Vector2(x: 1e5 + 0.3, y: -7e5 - 0.7),
    ]

    private static let sizes: [(w: UInt32, h: UInt32, scale: Double)] = [
        (874, 402, 1), (1748, 804, 2), (2622, 1206, 3), (1001, 667, 1), (2003, 1335, 2),
    ]

    private func make(_ centre: Vector2, _ size: (w: UInt32, h: UInt32, scale: Double)) throws
        -> (WorldGrid, Camera)
    {
        let surface = RenderSurface(widthPixels: size.w, heightPixels: size.h, backingScale: size.scale)
        let camera = try #require(Camera(surface: surface, centre: centre))
        return (WorldGrid(camera: camera, surface: surface), camera)
    }

    @Test("The phase is within [−50, 50] for every tested centre")
    func phaseRange() throws {
        for centre in Self.centres {
            let (grid, _) = try make(centre, Self.sizes[0])
            #expect(abs(grid.phase.x) <= 50)
            #expect(abs(grid.phase.y) <= 50)
        }
    }

    @Test("The lines the shader puts at halfWidth − phase + m × spacing are where the camera puts world multiples")
    func linesAgreeWithTheCamera() throws {
        let spacing = WorldGridStyle.spacing
        for centre in Self.centres {
            for size in Self.sizes {
                let (grid, camera) = try make(centre, size)
                // The multiples of the spacing nearest the centre, a few either side.
                let kx = (centre.x / spacing).rounded()
                let ky = (centre.y / spacing).rounded()
                for offset in -4...4 {
                    let k = Double(offset)
                    let view = camera.view(fromWorld: Vector2(x: (kx + k) * spacing, y: (ky + k) * spacing))

                    // The shader's vertical line: view x = halfWidth − phase.x + m × spacing.
                    let mx = ((view.x - (camera.halfWidth - grid.phase.x)) / spacing).rounded()
                    let shaderX = camera.halfWidth - grid.phase.x + mx * spacing
                    #expect(abs(shaderX - view.x) < 1e-4)

                    // The horizontal line: the view's y axis points down, so the sign flips.
                    let my = ((view.y - (camera.halfHeight + grid.phase.y)) / spacing).rounded()
                    let shaderY = camera.halfHeight + grid.phase.y + my * spacing
                    #expect(abs(shaderY - view.y) < 1e-4)
                }
            }
        }
    }

    @Test("centrePixels is the unrounded surface centre, and scale the backing scale")
    func centrePixels() throws {
        for size in Self.sizes {
            let (grid, _) = try make(.zero, size)
            #expect(grid.centrePixels == Vector2(x: Double(size.w) / 2, y: Double(size.h) / 2))
            #expect(grid.scale == size.scale)
        }
        let (odd, _) = try make(.zero, (1001, 667, 1))
        #expect(odd.centrePixels == Vector2(x: 500.5, y: 333.5))
    }

    @Test("A centre exactly on a line has phase 0")
    func centreOnALine() throws {
        for centre in [Vector2(x: 0, y: 0), Vector2(x: 300, y: -700), Vector2(x: -1_000_000, y: 1_000_000)] {
            let (grid, _) = try make(centre, Self.sizes[0])
            #expect(grid.phase.x == 0)
            #expect(grid.phase.y == 0)
        }
    }

    @Test("The style is 100 units, 1 pt, grey no brighter than sRGB 0.15")
    func style() {
        #expect(WorldGridStyle.spacing == 100)
        #expect(WorldGridStyle.lineWidth == 1)
        let colour = WorldGridStyle.colour
        #expect(colour.w == 1)
        // sRGB 0.15 is 0.0194 in linear light.
        #expect(colour.x > 0 && colour.x <= 0.0194 && colour.x == colour.y && colour.y == colour.z)
    }

    @Test("The uniforms are 48 bytes, as the shader's")
    func uniformsSize() {
        #expect(MemoryLayout<WorldGridUniforms>.size == 48)
        #expect(MemoryLayout<WorldGridUniforms>.offset(of: \.pixelsPerPoint) == 16)
        #expect(MemoryLayout<WorldGridUniforms>.offset(of: \.colour) == 32)
    }
}
#endif
