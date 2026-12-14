import Metal

/// The order overlay's three pipeline states, built once and reused for the life of the renderer
/// (014 FR-013, research R4; 026 research R7).
///
/// Nothing here depends on the surface or the order: the per-frame input is an `OrderOverlay`, passed
/// inline with `setVertexBytes`. There is no vertex buffer to create, refill or share with the GPU
/// (research R6).
struct OrderOverlayPipelines {
    /// Each segment, each ring and each bracket arm is one quad, drawn as a triangle strip.
    static let vertexCount = 4

    /// One instance per segment of the line.
    let line: any MTLRenderPipelineState

    /// One instance per ring: the marker and the highlight.
    let ring: any MTLRenderPipelineState

    /// One instance per bracket arm — eight — for a dock order's marker (026 FR-011, C18): corner
    /// brackets sharing the overlay's fragment, drawn instead of the marker ring when the order
    /// carries a dock target. The highlight still draws through `ring`.
    let brackets: any MTLRenderPipelineState

    /// Every failure mode is here. Afterwards drawing the overlay allocates nothing.
    init(device: any MTLDevice, library: any MTLLibrary, pixelFormat: MTLPixelFormat) throws(RendererError) {
        let fragment = try Self.function("swiftsky_overlay_fragment", in: library)
        line = try Self.pipeline(
            "swiftSky.orderOverlay.line",
            vertex: Self.function("swiftsky_overlay_line_vertex", in: library),
            fragment: fragment, device: device, pixelFormat: pixelFormat
        )
        ring = try Self.pipeline(
            "swiftSky.orderOverlay.ring",
            vertex: Self.function("swiftsky_overlay_ring_vertex", in: library),
            fragment: fragment, device: device, pixelFormat: pixelFormat
        )
        brackets = try Self.pipeline(
            "swiftSky.orderOverlay.brackets",
            vertex: Self.function("swiftsky_overlay_brackets_vertex", in: library),
            fragment: fragment, device: device, pixelFormat: pixelFormat
        )
    }

    private static func function(_ name: String, in library: any MTLLibrary) throws(RendererError) -> any MTLFunction {
        guard let function = library.makeFunction(name: name) else {
            throw .shaderFunctionMissing(name: name)
        }
        return function
    }

    private static func pipeline(
        _ label: String,
        vertex: any MTLFunction,
        fragment: any MTLFunction,
        device: any MTLDevice,
        pixelFormat: MTLPixelFormat
    ) throws(RendererError) -> any MTLRenderPipelineState {
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.label = label
        descriptor.vertexFunction = vertex
        descriptor.fragmentFunction = fragment
        let attachment = descriptor.colorAttachments[0]!
        attachment.pixelFormat = pixelFormat
        // `max`, not "over": overlapping capsules must not brighten their overlaps. Correct over the
        // black background, which is all the overlay is drawn on (research R5).
        attachment.isBlendingEnabled = true
        attachment.rgbBlendOperation = .max
        attachment.alphaBlendOperation = .max
        attachment.sourceRGBBlendFactor = .one
        attachment.sourceAlphaBlendFactor = .one
        attachment.destinationRGBBlendFactor = .one
        attachment.destinationAlphaBlendFactor = .one
        do {
            return try device.makeRenderPipelineState(descriptor: descriptor)
        } catch {
            throw .pipelineStateCreationFailed(underlying: error.localizedDescription)
        }
    }
}

/// Mirrors `swiftsky::OverlayUniforms` in Shaders.metal — 32 bytes.
struct OrderOverlayUniforms {
    var surfacePixels: SIMD2<Float>
    var lineHalfWidth: Float
    var unused: Float = 0
    var colour: SIMD4<Float>
}

/// Mirrors `swiftsky::OverlayRing` in Shaders.metal — 16 bytes.
struct OrderOverlayRing {
    var centre: SIMD2<Float>
    var radius: Float
    var halfWidth: Float
}

/// Mirrors `swiftsky::OverlayBrackets` in Shaders.metal — 24 bytes. `unused` fills the shader struct's
/// tail padding: without it the Swift size is 20, and Metal API validation rejects binding fewer bytes
/// than the shader's struct.
struct OrderOverlayBrackets {
    var centre: SIMD2<Float>
    var halfExtent: Float
    var armLength: Float
    var halfWidth: Float
    var unused: Float = 0
}
