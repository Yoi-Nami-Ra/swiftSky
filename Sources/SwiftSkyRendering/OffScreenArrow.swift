import Foundation
import Metal

/// The off-screen arrow's pipeline, built once and reused for the life of the
/// renderer (034 FR-004, SKY-40).
///
/// One triangle per frame at most, its three vertices in surface pixels from
/// `OffScreenArrowPlacement`, passed inline with `setVertexBytes` — no vertex
/// buffer, nothing allocated per frame (011 check 25). The colour is a warm
/// amber, premultiplied, blended "over" so the arrow reads over the space
/// background and the bodies alike.
struct OffScreenArrow {
    /// One triangle: tip and the two base corners.
    static let vertexCount = 3

    /// Warm amber, sRGB (1.0, 0.62, 0.15) at 95 % strength: linear and
    /// premultiplied, as the shader writes into the sRGB surface (the
    /// `OrderOverlayStyle.colour` precedent). Converted once.
    static let colour: SIMD4<Float> = {
        let strength = 0.95
        func linear(_ encoded: Double) -> Float {
            Float((encoded <= 0.04045 ? encoded / 12.92 : pow((encoded + 0.055) / 1.055, 2.4)) * strength)
        }
        return SIMD4(linear(1.0), linear(0.62), linear(0.15), Float(strength))
    }()

    let pipelineState: any MTLRenderPipelineState

    /// Every failure mode is here. Afterwards drawing the arrow allocates nothing.
    init(device: any MTLDevice, library: any MTLLibrary, pixelFormat: MTLPixelFormat) throws(RendererError) {
        guard let vertex = library.makeFunction(name: "swiftsky_arrow_vertex") else {
            throw .shaderFunctionMissing(name: "swiftsky_arrow_vertex")
        }
        guard let fragment = library.makeFunction(name: "swiftsky_arrow_fragment") else {
            throw .shaderFunctionMissing(name: "swiftsky_arrow_fragment")
        }
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.label = "swiftSky.offScreenArrow"
        descriptor.vertexFunction = vertex
        descriptor.fragmentFunction = fragment
        let attachment = descriptor.colorAttachments[0]!
        attachment.pixelFormat = pixelFormat
        attachment.isBlendingEnabled = true
        attachment.rgbBlendOperation = .add
        attachment.alphaBlendOperation = .add
        attachment.sourceRGBBlendFactor = .one
        attachment.sourceAlphaBlendFactor = .one
        attachment.destinationRGBBlendFactor = .oneMinusSourceAlpha
        attachment.destinationAlphaBlendFactor = .oneMinusSourceAlpha
        do {
            pipelineState = try device.makeRenderPipelineState(descriptor: descriptor)
        } catch {
            throw .pipelineStateCreationFailed(underlying: error.localizedDescription)
        }
    }

    /// Draws the arrow for `placement`: three vertices and the uniforms, all
    /// stack values through `setVertexBytes`/`setFragmentBytes`.
    func encode(_ placement: OffScreenArrowPlacement, encoder: any MTLRenderCommandEncoder) {
        var vertices = (
            SIMD2<Float>(Float(placement.tipPixels.x), Float(placement.tipPixels.y)),
            SIMD2<Float>(Float(placement.baseLeftPixels.x), Float(placement.baseLeftPixels.y)),
            SIMD2<Float>(Float(placement.baseRightPixels.x), Float(placement.baseRightPixels.y))
        )
        var uniforms = OffScreenArrowUniforms(
            surfacePixels: SIMD2(
                Float(placement.surfaceWidthPixels), Float(placement.surfaceHeightPixels)
            ),
            colour: Self.colour
        )
        encoder.setRenderPipelineState(pipelineState)
        withUnsafeBytes(of: &vertices) { bytes in
            encoder.setVertexBytes(bytes.baseAddress!, length: bytes.count, index: 0)
        }
        withUnsafeBytes(of: &uniforms) { bytes in
            encoder.setVertexBytes(bytes.baseAddress!, length: bytes.count, index: 1)
            encoder.setFragmentBytes(bytes.baseAddress!, length: bytes.count, index: 0)
        }
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: Self.vertexCount)
    }
}

/// Mirrors `swiftsky::ArrowUniforms` in Shaders.metal — 32 bytes. `unused`
/// fills the gap before the `float4`, so the Swift and Metal layouts agree.
struct OffScreenArrowUniforms {
    var surfacePixels: SIMD2<Float>
    var unused: SIMD2<Float> = .zero
    var colour: SIMD4<Float>
}
