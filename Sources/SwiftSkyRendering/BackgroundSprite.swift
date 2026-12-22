import Foundation
import Metal

/// The space background's pipeline state and texture, built once (SKY-35). It shares the ship's vertex
/// shader and texture steps; its own fragment function clamps to the image's edge, because the sprite's
/// clamps to transparent and would darken the surface's border.
struct BackgroundSprite {
    /// `design/backgrounds/space.jpg`'s size.
    static let widthPixels = 1_920
    static let heightPixels = 1_080

    /// The copy shipped in the rendering layer's resource bundle, byte-identical to the design file.
    static var bundledURL: URL? {
        Bundle.module.url(forResource: "space", withExtension: "jpg")
    }

    private let pipelineState: any MTLRenderPipelineState
    private let texture: any MTLTexture

    /// Every failure mode is here. Afterwards drawing allocates nothing.
    init(
        device: any MTLDevice,
        library: any MTLLibrary,
        pixelFormat: MTLPixelFormat,
        commandQueue: any MTLCommandQueue
    ) throws(RendererError) {
        let vertexName = "swiftsky_sprite_vertex"
        let fragmentName = "swiftsky_background_fragment"

        guard let vertexFunction = library.makeFunction(name: vertexName) else {
            throw .shaderFunctionMissing(name: vertexName)
        }
        guard let fragmentFunction = library.makeFunction(name: fragmentName) else {
            throw .shaderFunctionMissing(name: fragmentName)
        }

        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.label = "swiftSky.background"
        descriptor.vertexFunction = vertexFunction
        descriptor.fragmentFunction = fragmentFunction
        descriptor.colorAttachments[0].pixelFormat = pixelFormat

        do {
            pipelineState = try device.makeRenderPipelineState(descriptor: descriptor)
        } catch {
            throw .pipelineStateCreationFailed(underlying: error.localizedDescription)
        }

        texture = try SpriteTexture.make(
            device: device,
            commandQueue: commandQueue,
            image: Self.loadImage(),
            label: "swiftSky.backgroundImage",
            unavailable: { .backgroundImageUnavailable(reason: $0) }
        )
    }

    private static func loadImage() throws(RendererError) -> ShipImageBitmap {
        guard let url = bundledURL else {
            throw .backgroundImageUnavailable(reason: "space.jpg is missing from the app")
        }
        do {
            return try ShipImageBitmap(contentsOf: url, expectedWidth: widthPixels, expectedHeight: heightPixels)
        } catch {
            switch error {
            case .missing:
                throw .backgroundImageUnavailable(reason: "space.jpg is missing from the app")
            case .undecodable:
                throw .backgroundImageUnavailable(reason: "space.jpg is not a readable image")
            case .wrongSize(let width, let height):
                throw .backgroundImageUnavailable(
                    reason: "space.jpg is \(width)×\(height) pixels, and \(widthPixels)×\(heightPixels) is expected"
                )
            }
        }
    }

    /// Draws the background over the whole surface: one placement, 32 bytes of corners, one draw.
    func encode(surface: RenderSurface, encoder: any MTLRenderCommandEncoder) {
        guard let placement = BackgroundPlacement(
            imageWidth: Self.widthPixels, imageHeight: Self.heightPixels, surface: surface
        )
        else { return }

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
        encoder.setFragmentTexture(texture, index: 0)
        encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: ShipSprite.vertexCount)
    }
}
