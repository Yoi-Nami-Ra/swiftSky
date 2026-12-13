#if SWIFTSKY_INSTRUMENTATION
import Metal

/// The debug world grid's pipeline state, built once and reused for the life of the renderer (023
/// research R7). It uses the background quad's vertex function and vertex buffer; the per-frame input
/// is a `WorldGridUniforms`, passed inline with `setFragmentBytes`.
struct WorldGridPipeline {
    let pipelineState: any MTLRenderPipelineState

    /// Every failure mode is here. Afterwards drawing the grid allocates nothing.
    init(device: any MTLDevice, library: any MTLLibrary, pixelFormat: MTLPixelFormat) throws(RendererError) {
        let vertexName = "swiftsky_quad_vertex"
        let fragmentName = "swiftsky_grid_fragment"
        guard let vertex = library.makeFunction(name: vertexName) else {
            throw .shaderFunctionMissing(name: vertexName)
        }
        guard let fragment = library.makeFunction(name: fragmentName) else {
            throw .shaderFunctionMissing(name: fragmentName)
        }

        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.label = "swiftSky.worldGrid"
        descriptor.vertexFunction = vertex
        descriptor.fragmentFunction = fragment
        let attachment = descriptor.colorAttachments[0]!
        attachment.pixelFormat = pixelFormat
        // `max`, as the order overlay's: crossing lines must not brighten their crossing. Correct over
        // the black background, which is all the grid is drawn on.
        attachment.isBlendingEnabled = true
        attachment.rgbBlendOperation = .max
        attachment.alphaBlendOperation = .max
        attachment.sourceRGBBlendFactor = .one
        attachment.sourceAlphaBlendFactor = .one
        attachment.destinationRGBBlendFactor = .one
        attachment.destinationAlphaBlendFactor = .one
        do {
            pipelineState = try device.makeRenderPipelineState(descriptor: descriptor)
        } catch {
            throw .pipelineStateCreationFailed(underlying: error.localizedDescription)
        }
    }
}

/// Mirrors `swiftsky::GridUniforms` in Shaders.metal — 48 bytes.
struct WorldGridUniforms {
    var centrePixels: SIMD2<Float>
    var phase: SIMD2<Float>
    var pixelsPerPoint: Float
    var spacing: Float
    var halfWidth: Float
    var unused: Float = 0
    var colour: SIMD4<Float>
}
#endif
