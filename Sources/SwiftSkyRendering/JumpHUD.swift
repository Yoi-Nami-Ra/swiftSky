import CoreGraphics
import Metal

/// The jump fuel plate's picture (SKY-116), made by the platform layer like the pause HUD's.
public struct JumpHUDImage: Sendable {
    public let image: CGImage

    /// The size it is drawn at, in points.
    public let size: CGSize

    public init(image: CGImage, size: CGSize) {
        self.image = image
        self.size = size
    }
}

/// The jump fuel plate on the GPU: immutable, so it can be built on the main thread and handed to the
/// frame loop. Equal only to itself.
public final class JumpHUDTexture: @unchecked Sendable, Equatable {
    private let texture: any MTLTexture
    private let size: CGSize

    fileprivate init(texture: any MTLTexture, size: CGSize) {
        self.texture = texture
        self.size = size
    }

    public static func == (lhs: JumpHUDTexture, rhs: JumpHUDTexture) -> Bool {
        lhs === rhs
    }

    func rect(surface: RenderSurface) -> CGRect {
        PauseHUDPlacement.jumpPlateRect(size: size, surface: surface)
    }

    /// One quad through the ship's pipeline; allocates nothing.
    func encode(
        surface: RenderSurface, pipelineState: any MTLRenderPipelineState, encoder: any MTLRenderCommandEncoder
    ) {
        PauseHUDTextures.draw(
            texture, in: rect(surface: surface),
            surface: surface, pipelineState: pipelineState, encoder: encoder
        )
    }
}

extension PauseHUDBuilder {
    public func texture(_ plate: JumpHUDImage) throws(RendererError) -> JumpHUDTexture {
        JumpHUDTexture(texture: try texture(plate.image, name: "jump"), size: plate.size)
    }
}
