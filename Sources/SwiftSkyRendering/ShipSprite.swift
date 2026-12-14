import Metal

/// Builds a mipmapped `rgba8Unorm_srgb` texture from decoded sprite bytes — the texture-creation
/// steps the ship's image and the bodies' three sprites share (007 FR-002, FR-011; 024 research R8,
/// contract C27).
///
/// One helper instead of a copy: the descriptor, the bytes replace and the GPU mip generation are
/// identical for every sprite, so the bodies' builder calls the same internal function the ship
/// does. Which error family a failure belongs to is the caller's — the ship maps its failures to
/// `shipImageUnavailable`, the bodies to `bodyImageUnavailable` — so the caller hands in the case
/// constructor and the helper hands it the step that failed.
enum SpriteTexture {
    /// Creates the texture, uploads the decoded bytes, and generates the full mip chain on the GPU.
    ///
    /// Initialisation-time only, like everything that touches `commandQueue`: it uses one command
    /// buffer for the mips and waits for it. Afterwards drawing with the texture allocates nothing.
    ///
    /// - Parameter image: the decoded sprite, any square size.
    /// - Parameter label: the texture's GPU label, e.g. `"swiftSky.shipImage"`.
    /// - Parameter unavailable: builds the caller's error case from the step that failed, so the
    ///   failure notice names the right image family (007 FR-005; 024 FR-012, contract C28).
    static func make(
        device: any MTLDevice,
        commandQueue: any MTLCommandQueue,
        image: ShipImageBitmap,
        label: String,
        unavailable: (_ step: String) -> RendererError
    ) throws(RendererError) -> any MTLTexture {
        let textureDescriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .rgba8Unorm_srgb,
            width: image.widthPixels,
            height: image.heightPixels,
            mipmapped: true
        )
        textureDescriptor.usage = .shaderRead
        // Default storage mode: managed on macOS, shared on iOS. `replace(region:)` works with both, as
        // for the glyph atlas.
        guard let texture = device.makeTexture(descriptor: textureDescriptor) else {
            throw unavailable("its texture could not be created")
        }
        texture.label = label
        image.bytes.withUnsafeBytes { bytes in
            texture.replace(
                region: MTLRegionMake2D(0, 0, image.widthPixels, image.heightPixels),
                mipmapLevel: 0,
                withBytes: bytes.baseAddress!,
                bytesPerRow: image.widthPixels * 4
            )
        }

        guard
            let commandBuffer = commandQueue.makeCommandBuffer(),
            let blit = commandBuffer.makeBlitCommandEncoder()
        else {
            throw unavailable("its mipmaps could not be generated")
        }
        commandBuffer.label = label + ".mipmaps"
        blit.generateMipmaps(for: texture)
        blit.endEncoding()
        commandBuffer.commit()
        commandBuffer.waitUntilCompleted()
        guard commandBuffer.status == .completed else {
            throw unavailable("its mipmaps could not be generated")
        }
        return texture
    }
}

/// The ship's pipeline state and texture, built once and reused for the life of the renderer
/// (007 FR-003, FR-011, research R4).
///
/// Nothing here depends on the surface: the per-frame input is the four clip-space corners from
/// `ShipSpritePlacement`, passed inline with `setVertexBytes`. There is no vertex buffer to create,
/// refill or share with the GPU (research R5).
struct ShipSprite {
    /// Four corners, drawn as a triangle strip.
    static let vertexCount = 4

    let pipelineState: any MTLRenderPipelineState

    /// 80 × 80 `rgba8Unorm_srgb` with its full mip chain (80, 40, 20, 10, 5, 2, 1).
    let texture: any MTLTexture

    /// Every failure mode is here. Afterwards drawing the ship allocates nothing.
    ///
    /// Uses one command buffer to generate the mip chain on the GPU, and waits for it. This is
    /// initialisation-time only, before the frame loop starts.
    init(
        device: any MTLDevice,
        library: any MTLLibrary,
        pixelFormat: MTLPixelFormat,
        commandQueue: any MTLCommandQueue,
        image: ShipImageBitmap
    ) throws(RendererError) {
        let vertexName = "swiftsky_sprite_vertex"
        let fragmentName = "swiftsky_sprite_fragment"

        guard let vertexFunction = library.makeFunction(name: vertexName) else {
            throw .shaderFunctionMissing(name: vertexName)
        }
        guard let fragmentFunction = library.makeFunction(name: fragmentName) else {
            throw .shaderFunctionMissing(name: fragmentName)
        }

        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.label = "swiftSky.shipSprite"
        descriptor.vertexFunction = vertexFunction
        descriptor.fragmentFunction = fragmentFunction
        let attachment = descriptor.colorAttachments[0]!
        attachment.pixelFormat = pixelFormat
        // Premultiplied "over" (research R3).
        attachment.isBlendingEnabled = true
        attachment.sourceRGBBlendFactor = .one
        attachment.sourceAlphaBlendFactor = .one
        attachment.destinationRGBBlendFactor = .oneMinusSourceAlpha
        attachment.destinationAlphaBlendFactor = .oneMinusSourceAlpha

        do {
            pipelineState = try device.makeRenderPipelineState(descriptor: descriptor)
        } catch {
            throw .pipelineStateCreationFailed(underlying: error.localizedDescription)
        }

        // The shared texture-creation steps (024 research R8): the descriptor, the bytes replace and
        // the GPU mip generation extracted into `SpriteTexture.make`, called here for the ship exactly
        // as before the extraction — behaviour identical, no contract change.
        texture = try SpriteTexture.make(
            device: device,
            commandQueue: commandQueue,
            image: image,
            label: "swiftSky.shipImage",
            unavailable: { .shipImageUnavailable(reason: $0) }
        )
    }
}
