import Metal
import SwiftSkySimulation

/// The pipeline and the four textures of the shots, hit flashes, canisters and explosions (SKY-62,
/// SKY-64), built once. One instanced draw per frame, or none when there is nothing to draw.
///
/// The instances go inline through `setVertexBytes`, shots and flashes at an index each, so there is no
/// buffer to share with the GPU and no allocation.
struct ProjectileSprites {
    private static let vertexCount = 4

    private let pipelineState: any MTLRenderPipelineState
    private let shot: any MTLTexture
    private let hit: any MTLTexture
    private let canister: any MTLTexture
    private let explosion: any MTLTexture

    init(
        device: any MTLDevice,
        library: any MTLLibrary,
        pixelFormat: MTLPixelFormat,
        commandQueue: any MTLCommandQueue
    ) throws(RendererError) {
        let vertexName = "swiftsky_projectile_vertex"
        let fragmentName = "swiftsky_projectile_fragment"
        guard let vertexFunction = library.makeFunction(name: vertexName) else {
            throw .shaderFunctionMissing(name: vertexName)
        }
        guard let fragmentFunction = library.makeFunction(name: fragmentName) else {
            throw .shaderFunctionMissing(name: fragmentName)
        }
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.label = "swiftSky.projectiles"
        descriptor.vertexFunction = vertexFunction
        descriptor.fragmentFunction = fragmentFunction
        let attachment = descriptor.colorAttachments[0]!
        attachment.pixelFormat = pixelFormat
        // Premultiplied "over", like the ship.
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
        shot = try BodySprites.makeTexture(for: "projectile", size: 64, device: device, commandQueue: commandQueue)
        hit = try BodySprites.makeTexture(for: "hit", size: 128, device: device, commandQueue: commandQueue)
        canister = try BodySprites.makeTexture(for: "canister", size: 128, device: device, commandQueue: commandQueue)
        explosion = try BodySprites.makeTexture(
            for: "explosion", size: 512, device: device, commandQueue: commandQueue
        )
    }

    func encode(_ placement: ProjectilePlacement, surface: RenderSurface, encoder: any MTLRenderCommandEncoder) {
        let count = placement.shotCount + placement.flashCount
        guard count > 0 else { return }
        encoder.setRenderPipelineState(pipelineState)
        // Whole arrays, so both indices are always bound.
        withUnsafeBytes(of: placement.shots) { bytes in
            encoder.setVertexBytes(bytes.baseAddress!, length: bytes.count, index: 0)
        }
        withUnsafeBytes(of: placement.flashes) { bytes in
            encoder.setVertexBytes(bytes.baseAddress!, length: bytes.count, index: 1)
        }
        var uniforms = ProjectileUniforms(
            surfacePixels: SIMD2(Float(surface.widthPixels), Float(surface.heightPixels)),
            shotCount: UInt32(placement.shotCount)
        )
        encoder.setVertexBytes(&uniforms, length: MemoryLayout<ProjectileUniforms>.stride, index: 2)
        encoder.setFragmentTexture(shot, index: 0)
        encoder.setFragmentTexture(hit, index: 1)
        encoder.setFragmentTexture(canister, index: 2)
        encoder.setFragmentTexture(explosion, index: 3)
        encoder.drawPrimitives(
            type: .triangleStrip, vertexStart: 0, vertexCount: Self.vertexCount, instanceCount: count
        )
    }
}

/// Mirrors `swiftsky::ProjectileUniforms` in Shaders.metal — 16 bytes.
private struct ProjectileUniforms {
    var surfacePixels: SIMD2<Float>
    var shotCount: UInt32
}
