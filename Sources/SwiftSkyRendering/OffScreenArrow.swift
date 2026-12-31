import Foundation
import Metal
import SwiftSkySimulation

/// The off-screen arrow's pipeline, built once and reused for the life of the
/// renderer (034 FR-004, SKY-40).
///
/// One triangle per indicator, two for a station's diamond (SKY-44), the vertices in surface pixels from
/// `OffScreenArrowPlacement`, passed inline with `setVertexBytes` — no vertex
/// buffer, nothing allocated per frame (011 check 25). The colour is a warm
/// amber, premultiplied, blended "over" so the arrow reads over the space
/// background and the bodies alike.
struct OffScreenArrow {
    /// Warm amber, sRGB (1.0, 0.62, 0.15) at 95 % strength, converted to
    /// linear premultiplied by `OrderOverlayStyle.srgbColour`. Converted once.
    static let colour = OrderOverlayStyle.srgbColour(
        red: 1.0, green: 0.62, blue: 0.15, strength: 0.95
    )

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

    /// Draws one indicator: three or six vertices and the uniforms, all
    /// stack values through `setVertexBytes`/`setFragmentBytes`.
    func encode(
        _ placement: OffScreenArrowPlacement,
        colour: SIMD4<Float> = OffScreenArrow.colour,
        encoder: any MTLRenderCommandEncoder
    ) {
        func point(_ pixel: Vector2) -> SIMD2<Float> { SIMD2(Float(pixel.x), Float(pixel.y)) }
        let tip = point(placement.tipPixels)
        let left = point(placement.baseLeftPixels)
        let right = point(placement.baseRightPixels)
        let back = placement.backPixels.map(point)
        var vertices = (tip, left, right, back ?? .zero, right, left)
        var uniforms = OffScreenArrowUniforms(
            surfacePixels: SIMD2(
                Float(placement.surfaceWidthPixels), Float(placement.surfaceHeightPixels)
            ),
            colour: colour
        )
        encoder.setRenderPipelineState(pipelineState)
        withUnsafeBytes(of: &vertices) { bytes in
            encoder.setVertexBytes(bytes.baseAddress!, length: bytes.count, index: 0)
        }
        withUnsafeBytes(of: &uniforms) { bytes in
            encoder.setVertexBytes(bytes.baseAddress!, length: bytes.count, index: 1)
            encoder.setFragmentBytes(bytes.baseAddress!, length: bytes.count, index: 0)
        }
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: back == nil ? 3 : 6)
    }
}

/// Mirrors `swiftsky::ArrowUniforms` in Shaders.metal — 32 bytes. `unused`
/// fills the gap before the `float4`, so the Swift and Metal layouts agree.
struct OffScreenArrowUniforms {
    var surfacePixels: SIMD2<Float>
    var unused: SIMD2<Float> = .zero
    var colour: SIMD4<Float>
}
