import Metal

/// The jump transition's black fade (029 FR-006): the fullscreen quad's geometry
/// with an alpha-blended fragment, built once. Per frame it is one pipeline bind,
/// one 4-byte `setFragmentBytes` and one draw — and only while a jump transition
/// or arrival fade is running, so steady-state frames pay nothing.
struct JumpFade {
    let pipelineState: any MTLRenderPipelineState

    init(device: any MTLDevice, library: any MTLLibrary, pixelFormat: MTLPixelFormat) throws {
        guard let vertexFunction = library.makeFunction(name: "swiftsky_quad_vertex") else {
            throw RendererError.shaderFunctionMissing(name: "swiftsky_quad_vertex")
        }
        guard let fragmentFunction = library.makeFunction(name: "swiftsky_fade_fragment") else {
            throw RendererError.shaderFunctionMissing(name: "swiftsky_fade_fragment")
        }
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.label = "swiftSky.jumpFade"
        descriptor.vertexFunction = vertexFunction
        descriptor.fragmentFunction = fragmentFunction
        let attachment = descriptor.colorAttachments[0]!
        attachment.pixelFormat = pixelFormat
        attachment.isBlendingEnabled = true
        attachment.rgbBlendOperation = .add
        attachment.alphaBlendOperation = .add
        attachment.sourceRGBBlendFactor = .sourceAlpha
        attachment.destinationRGBBlendFactor = .oneMinusSourceAlpha
        attachment.sourceAlphaBlendFactor = .one
        attachment.destinationAlphaBlendFactor = .oneMinusSourceAlpha
        do {
            pipelineState = try device.makeRenderPipelineState(descriptor: descriptor)
        } catch {
            throw RendererError.pipelineStateCreationFailed(underlying: error.localizedDescription)
        }
    }

    /// Draws black at `alpha` (clamped to `0...1`) over everything encoded so far.
    func encode(alpha: Double, quad: FullscreenQuad, encoder: any MTLRenderCommandEncoder) {
        var value = Float(min(max(alpha, 0), 1))
        encoder.setRenderPipelineState(pipelineState)
        encoder.setVertexBuffer(quad.vertexBuffer, offset: 0, index: 0)
        withUnsafeBytes(of: &value) { bytes in
            encoder.setFragmentBytes(bytes.baseAddress!, length: bytes.count, index: 0)
        }
        encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: FullscreenQuad.vertexCount)
    }
}
