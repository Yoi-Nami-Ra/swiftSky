import CoreGraphics
import Metal

/// The pause HUD's pictures, made by the platform layer (033 FR-006, FR-009): the rendering layer
/// holds no wording, so the word arrives already drawn.
public struct PauseHUDImages: Sendable {
    /// The word "Paused" on its plate, and the button's two faces.
    public let word: CGImage
    public let pause: CGImage
    public let resume: CGImage

    /// The size the word is drawn at, in points.
    public let wordSize: CGSize

    public init(word: CGImage, pause: CGImage, resume: CGImage, wordSize: CGSize) {
        self.word = word
        self.pause = pause
        self.resume = resume
        self.wordSize = wordSize
    }
}

/// The pause HUD on the GPU. Immutable, so it can be built on the main thread and handed to the frame
/// loop (033 research R5); equal only to itself.
public final class PauseHUDTextures: @unchecked Sendable, Equatable {
    private let word: any MTLTexture
    private let pause: any MTLTexture
    private let resume: any MTLTexture
    private let wordSize: CGSize

    fileprivate init(word: any MTLTexture, pause: any MTLTexture, resume: any MTLTexture, wordSize: CGSize) {
        self.word = word
        self.pause = pause
        self.resume = resume
        self.wordSize = wordSize
    }

    public static func == (lhs: PauseHUDTextures, rhs: PauseHUDTextures) -> Bool {
        lhs === rhs
    }

    /// Draws the label while paused and, on iOS, the button while not docked (033 FR-006, FR-007),
    /// through the ship's pipeline. At most two quads; allocates nothing.
    func encode(
        paused: Bool,
        docked: Bool,
        surface: RenderSurface,
        pipelineState: any MTLRenderPipelineState,
        encoder: any MTLRenderCommandEncoder
    ) {
        let showsButton = Self.hasButton && !docked
        if paused {
            let rect = PauseHUDPlacement.labelRect(size: wordSize, surface: surface, showsButton: showsButton)
            Self.draw(word, in: rect, surface: surface, pipelineState: pipelineState, encoder: encoder)
        }
        if showsButton {
            Self.draw(
                paused ? resume : pause, in: PauseHUDPlacement.buttonRect(surface: surface),
                surface: surface, pipelineState: pipelineState, encoder: encoder
            )
        }
    }

    /// The button is iOS's: macOS pauses by key.
    private static var hasButton: Bool {
        #if os(iOS)
        true
        #else
        false
        #endif
    }

    private static func draw(
        _ texture: any MTLTexture,
        in rect: CGRect,
        surface: RenderSurface,
        pipelineState: any MTLRenderPipelineState,
        encoder: any MTLRenderCommandEncoder
    ) {
        let (a, b, c, d) = PauseHUDPlacement.clipCorners(of: rect, surface: surface)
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

/// Makes the textures from the pictures. Usable from any thread, also while the loop draws.
public struct PauseHUDBuilder: Sendable {
    let device: any MTLDevice
    let commandQueue: any MTLCommandQueue

    public func textures(_ images: PauseHUDImages) throws(RendererError) -> PauseHUDTextures {
        PauseHUDTextures(
            word: try texture(images.word, name: "word"),
            pause: try texture(images.pause, name: "pause"),
            resume: try texture(images.resume, name: "resume"),
            wordSize: images.wordSize
        )
    }

    private func texture(_ image: CGImage, name: String) throws(RendererError) -> any MTLTexture {
        let bitmap: ShipImageBitmap
        do {
            bitmap = try ShipImageBitmap(image: image)
        } catch {
            throw .pauseHUDUnavailable(reason: "\(name): it could not be drawn into memory")
        }
        return try SpriteTexture.make(
            device: device,
            commandQueue: commandQueue,
            image: bitmap,
            label: "swiftSky.pauseHUD.\(name)",
            unavailable: { .pauseHUDUnavailable(reason: "\(name): \($0)") }
        )
    }
}
