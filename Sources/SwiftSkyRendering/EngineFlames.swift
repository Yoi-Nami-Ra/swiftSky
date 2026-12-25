import Metal

/// The engine flames' pipeline, built once (031 FR-005, SKY-41): one instanced
/// draw of at most three procedural plumes, over the background and bodies, drawn
/// immediately before the ship sprite so the hull covers the nozzle roots.
///
/// Per frame the input is an `EngineFlamePlacement` plus 16 bytes of uniforms,
/// all stack values through `setVertexBytes`/`setFragmentBytes` — no vertex
/// buffer, no allocation (031 contract C6).
struct EngineFlames {
    /// Each flame is one quad, drawn as a triangle strip.
    static let vertexCount = 4

    let pipelineState: any MTLRenderPipelineState

    init(device: any MTLDevice, library: any MTLLibrary, pixelFormat: MTLPixelFormat) throws(RendererError) {
        let vertexName = "swiftsky_flame_vertex"
        let fragmentName = "swiftsky_flame_fragment"
        guard let vertexFunction = library.makeFunction(name: vertexName) else {
            throw .shaderFunctionMissing(name: vertexName)
        }
        guard let fragmentFunction = library.makeFunction(name: fragmentName) else {
            throw .shaderFunctionMissing(name: fragmentName)
        }
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.label = "swiftSky.engineFlames"
        descriptor.vertexFunction = vertexFunction
        descriptor.fragmentFunction = fragmentFunction
        let attachment = descriptor.colorAttachments[0]!
        attachment.pixelFormat = pixelFormat
        // Premultiplied "over", not additive: added light cannot show over the
        // nearly white star, so the plume also covers what is behind (research R5).
        attachment.isBlendingEnabled = true
        attachment.rgbBlendOperation = .add
        attachment.alphaBlendOperation = .add
        attachment.sourceRGBBlendFactor = .one
        attachment.destinationRGBBlendFactor = .oneMinusSourceAlpha
        attachment.sourceAlphaBlendFactor = .one
        attachment.destinationAlphaBlendFactor = .oneMinusSourceAlpha
        do {
            pipelineState = try device.makeRenderPipelineState(descriptor: descriptor)
        } catch {
            throw .pipelineStateCreationFailed(underlying: error.localizedDescription)
        }
    }

    /// Draws the placement's flames. `time` is the frame timestamp the renderer
    /// already receives; `flicker` is 1 normally and 0 under Reduce Motion, which
    /// steadies the plume without changing its shape or intensity (031 FR-006).
    func encode(
        _ placement: EngineFlamePlacement,
        surface: RenderSurface,
        time: Double,
        flicker: Bool,
        encoder: any MTLRenderCommandEncoder
    ) {
        guard placement.count > 0 else { return }
        var instances = InlineArray<3, EngineFlameInstance>(
            repeating: EngineFlameInstance(
                origin: .zero, direction: .zero, length: 0, halfWidth: 0, intensity: 0, seed: 0
            )
        )
        var index = 0
        while index < placement.count {
            if let flame = placement.flames[index] {
                instances[index] = EngineFlameInstance(
                    origin: SIMD2(Float(flame.origin.x), Float(flame.origin.y)),
                    direction: SIMD2(Float(flame.direction.x), Float(flame.direction.y)),
                    length: Float(flame.lengthPixels),
                    halfWidth: Float(flame.halfWidthPixels),
                    intensity: Float(flame.intensity),
                    seed: Float(index) * 2.39
                )
            }
            index += 1
        }
        var uniforms = EngineFlameUniforms(
            surfacePixels: SIMD2(Float(surface.widthPixels), Float(surface.heightPixels)),
            time: Float(time.truncatingRemainder(dividingBy: 3600)),
            flicker: flicker ? 1 : 0
        )
        encoder.setRenderPipelineState(pipelineState)
        withUnsafeBytes(of: &instances) { bytes in
            encoder.setVertexBytes(
                bytes.baseAddress!,
                length: placement.count * MemoryLayout<EngineFlameInstance>.stride,
                index: 0
            )
        }
        withUnsafeBytes(of: &uniforms) { bytes in
            encoder.setVertexBytes(bytes.baseAddress!, length: bytes.count, index: 1)
            encoder.setFragmentBytes(bytes.baseAddress!, length: bytes.count, index: 0)
        }
        encoder.drawPrimitives(
            type: .triangleStrip, vertexStart: 0, vertexCount: Self.vertexCount,
            instanceCount: placement.count
        )
    }
}

/// Mirrors `swiftsky::FlameInstance` in Shaders.metal — 32 bytes.
struct EngineFlameInstance {
    var origin: SIMD2<Float>
    var direction: SIMD2<Float>
    var length: Float
    var halfWidth: Float
    var intensity: Float
    var seed: Float
}

/// Mirrors `swiftsky::FlameUniforms` in Shaders.metal — 16 bytes.
struct EngineFlameUniforms {
    var surfacePixels: SIMD2<Float>
    var time: Float
    var flicker: Float
}
