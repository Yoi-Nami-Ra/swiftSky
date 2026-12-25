import Metal
import SwiftSkySimulation

/// The three body textures and their encode — the GPU side of the feature's drawing (024 FR-010,
/// FR-011, contracts C25, C27, research R8).
///
/// No pipeline state, shader function or sampler of its own exists anywhere here (contract C27):
/// the encode draws through **the ship's** `pipelineState` — `swiftsky_sprite_vertex` /
/// `swiftsky_sprite_fragment` — and the fragment function's own `constexpr sampler trilinear`
/// (`Shaders.metal`) samples the textures smoothly (FR-011, 007 FR-010). Three 1,024 × 1,024
/// `rgba8Unorm_srgb` textures with full mip chains, one per kind, built once in `Renderer.init`
/// through the texture-creation helper shared with the ship (`SpriteTexture.make`).
///
/// Every failure mode is in `init` (FR-012, contract C28): a missing, undecodable or wrong-sized
/// image, or a texture that could not be created, fails renderer initialisation with
/// `RendererError.bodyImageUnavailable(reason:)`. Afterwards encoding allocates nothing (FR-017,
/// contract C29).
struct BodySprites {
    /// Four corners, one triangle strip — the ship's shape.
    static let vertexCount = 4

    /// SKY-87's sprites are 1,024 × 1,024 (FR-011).
    static let sizePixels = 1_024

    /// The ship's pipeline state, handed in at build time — the same object, not a new one
    /// (contract C27, research R8).
    let pipelineState: any MTLRenderPipelineState

    let star: any MTLTexture
    let planet: any MTLTexture
    let station: any MTLTexture
    /// The jump effect sprite (029, SKY-87's jump.png), same size and pipeline.
    let jump: any MTLTexture

    /// The kind's texture.
    func texture(for kind: BodyKind) -> any MTLTexture {
        switch kind {
        case .star: star
        case .planet: planet
        case .station: station
        }
    }

    /// Decodes the three bundled images and builds the three textures, once (FR-011, FR-012).
    init(
        device: any MTLDevice,
        commandQueue: any MTLCommandQueue,
        pipelineState: any MTLRenderPipelineState
    ) throws(RendererError) {
        self.pipelineState = pipelineState
        self.star = try Self.makeTexture(for: "star", device: device, commandQueue: commandQueue)
        self.planet = try Self.makeTexture(for: "planet", device: device, commandQueue: commandQueue)
        self.station = try Self.makeTexture(for: "station", device: device, commandQueue: commandQueue)
        self.jump = try Self.makeTexture(for: "jump", device: device, commandQueue: commandQueue)
    }

    /// The bundled copy of `<name>.png`, or `nil` if the bundle lacks it.
    private static func bundledURL(for name: String) -> URL? {
        Bundle.module.url(forResource: name, withExtension: "png")
    }

    /// Decodes one body image, turning each way it can fail into the one renderer error with the
    /// image named (FR-012, contract C28) — `loadShipImage`'s shape.
    private static func loadBitmap(named name: String) throws(RendererError) -> ShipImageBitmap {
        guard let url = bundledURL(for: name) else {
            throw .bodyImageUnavailable(reason: "\(name).png is missing from the app")
        }
        let size = Self.sizePixels
        do {
            return try ShipImageBitmap(contentsOf: url, expectedSize: size)
        } catch {
            switch error {
            case .missing:
                throw .bodyImageUnavailable(reason: "\(name).png is missing from the app")
            case .undecodable:
                throw .bodyImageUnavailable(reason: "\(name).png is not a readable image")
            case .wrongSize(let width, let height):
                throw .bodyImageUnavailable(
                    reason: "\(name).png is \(width)×\(height) pixels, and \(size)×\(size) is expected"
                )
            }
        }
    }

    /// Builds one kind's texture through the shared helper, mapping a creation failure to
    /// `bodyImageUnavailable` with the image named (FR-012, contract C28).
    private static func makeTexture(
        for name: String,
        device: any MTLDevice,
        commandQueue: any MTLCommandQueue
    ) throws(RendererError) -> any MTLTexture {
        try SpriteTexture.make(
            device: device,
            commandQueue: commandQueue,
            image: loadBitmap(named: name),
            label: "swiftSky.bodyImage.\(name)",
            unavailable: { .bodyImageUnavailable(reason: "\(name).png: \($0)") }
        )
    }

    /// Draws every body of the frame's `DrawnBodies`, in data order — a later body over an earlier
    /// one (FR-010, contract C25) — each as an axis-aligned square of its size through the ship's
    /// pipeline: one placement, one 32-byte `setVertexBytes` of the clip corners, one texture
    /// bind, one 4-vertex draw (the `encodeShip` shape). A `nil` camera draws no body (contract
    /// C23); the caller still presents the frame.
    ///
    /// Allocation-free (FR-017, contract C29): everything per body is a stack value or an encoder
    /// call; the textures and the pipeline were built once, at setup.
    func encode(
        bodies: DrawnBodies,
        camera: Camera?,
        surface: RenderSurface,
        encoder: any MTLRenderCommandEncoder
    ) {
        var index = 0
        while index < bodies.count {
            let body = bodies.storage[index]
            index += 1
            guard let placement = BodySpritePlacement(
                position: body.position, size: body.size, camera: camera, surface: surface
            ) else { continue }

            let (a, b, c, d) = placement.clipCorners
            var corners = (
                SIMD2<Float>(Float(a.x), Float(a.y)),
                SIMD2<Float>(Float(b.x), Float(b.y)),
                SIMD2<Float>(Float(c.x), Float(c.y)),
                SIMD2<Float>(Float(d.x), Float(d.y))
            )
            encoder.setRenderPipelineState(pipelineState)
            withUnsafeBytes(of: &corners) { bytes in
                encoder.setVertexBytes(bytes.baseAddress!, length: bytes.count, index: 0)
            }
            encoder.setFragmentTexture(texture(for: body.kind), index: 0)
            encoder.drawPrimitives(
                type: .triangleStrip, vertexStart: 0, vertexCount: Self.vertexCount
            )
        }
    }

    /// Draws the central planet (034 FR-002, SKY-40): the planet texture as an
    /// axis-aligned square of `size` world units at `position`, through the
    /// bodies' placement — above the background, below the ship. The texture
    /// was decoded once in `init` from the byte-identical copy of
    /// `design/sprites/planet.png` that `verify.sh` checks (024 FR-011), and a
    /// missing image already failed renderer initialisation there. A `nil`
    /// camera draws nothing.
    func encodePlanet(
        at position: Vector2,
        size: Double,
        camera: Camera?,
        surface: RenderSurface,
        encoder: any MTLRenderCommandEncoder
    ) {
        guard let placement = BodySpritePlacement(
            position: position, size: size, camera: camera, surface: surface
        ) else { return }
        let (a, b, c, d) = placement.clipCorners
        var corners = (
            SIMD2<Float>(Float(a.x), Float(a.y)),
            SIMD2<Float>(Float(b.x), Float(b.y)),
            SIMD2<Float>(Float(c.x), Float(c.y)),
            SIMD2<Float>(Float(d.x), Float(d.y))
        )
        encoder.setRenderPipelineState(pipelineState)
        withUnsafeBytes(of: &corners) { bytes in
            encoder.setVertexBytes(bytes.baseAddress!, length: bytes.count, index: 0)
        }
        encoder.setFragmentTexture(planet, index: 0)
        encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: Self.vertexCount)
    }

    /// Draws the jump effect at the ship's drawn position, growing with the
    /// transition's progress (029 FR-006). Axis-aligned through the bodies'
    /// placement; a `nil` camera draws nothing.
    func encodeJump(
        at position: Vector2,
        progress: Double,
        camera: Camera?,
        surface: RenderSurface,
        encoder: any MTLRenderCommandEncoder
    ) {
        let size = 80 + 240 * progress
        guard let placement = BodySpritePlacement(
            position: position, size: size, camera: camera, surface: surface
        ) else { return }
        let (a, b, c, d) = placement.clipCorners
        var corners = (
            SIMD2<Float>(Float(a.x), Float(a.y)),
            SIMD2<Float>(Float(b.x), Float(b.y)),
            SIMD2<Float>(Float(c.x), Float(c.y)),
            SIMD2<Float>(Float(d.x), Float(d.y))
        )
        encoder.setRenderPipelineState(pipelineState)
        withUnsafeBytes(of: &corners) { bytes in
            encoder.setVertexBytes(bytes.baseAddress!, length: bytes.count, index: 0)
        }
        encoder.setFragmentTexture(jump, index: 0)
        encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: Self.vertexCount)
    }
}
