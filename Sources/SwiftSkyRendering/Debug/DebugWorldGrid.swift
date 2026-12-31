#if SWIFTSKY_INSTRUMENTATION
import Metal
import SwiftSkySimulation

/// The debug world grid: a faint grid fixed to the world, drawn over the background and under the
/// order overlay, the ship and the text, so movement is visible while the camera follows the ship
/// (023 FR-009, US3-1).
///
/// Instrumented builds only, like `DebugTextPattern`: this whole type is compiled out of plain
/// Release, and so are the renderer's flag, the draw call and the launch argument — the one part
/// that exists in every build is the fragment function, which the shared metallib compiles
/// unconditionally and which is unreachable without the pipeline built here (023 research R7,
/// contract C22, quickstart check 10b).
///
/// The grid is procedural, per 023 FR-009's allocation rules: no geometry of its own and no buffers
/// — one fullscreen draw through the background quad's vertex shader, with everything the fragment
/// needs arriving as 16 bytes of fragment uniforms. Built once by the renderer; drawing allocates
/// nothing, whatever the surface or the distance flown (023 contract C23).
struct DebugWorldGrid {
    /// The grid's look, in one place, like `OrderOverlayStyle` (023 research R8). No design exists
    /// for the grid, and none is owed: it is a developer aid.
    enum Style {
        /// One line every 100 world units — 2.5 ship lengths — at multiples of 100 from the world
        /// origin, so world (0, 0) sits on a line crossing (023 FR-009, contract C20). Dense enough
        /// that motion is obvious in every direction, sparse enough not to strobe at the ship's
        /// ~200 pt/s² acceleration.
        static let spacingWorldUnits: Float = 100

        /// Faint grey, sRGB (0.55, 0.55, 0.60) at 25 % strength: linear and premultiplied, as the
        /// shader writes into the sRGB surface, converted once exactly as `OrderOverlayStyle.colour`
        /// converts (014 research R5). The 16-byte uniforms 023 FR-009 pins have no room for a
        /// colour, so the fragment function carries the same values baked in; this constant is the
        /// record of what they mean, and a change to the grid's look changes both (023 research R8).
        static let colour: SIMD4<Float> = {
            let strength = 0.25
            func linear(_ encoded: Double) -> Float {
                Float((encoded <= 0.04045 ? encoded / 12.92 : pow((encoded + 0.055) / 1.055, 2.4)) * strength)
            }
            return SIMD4(linear(0.55), linear(0.55), linear(0.60), Float(strength))
        }()
    }

    /// The quad's four vertices, reused for the grid's one fullscreen draw.
    static let vertexCount = FullscreenQuad.vertexCount

    let pipelineState: any MTLRenderPipelineState

    /// Every failure mode is here. Afterwards drawing the grid allocates nothing.
    ///
    /// A failure is a `RendererError`, like the quad's and the ship's and not optional like text's:
    /// a debug aid that silently fails makes the feature unverifiable, and instrumented builds are
    /// never shipped (023 research R7).
    init(device: any MTLDevice, library: any MTLLibrary, pixelFormat: MTLPixelFormat) throws(RendererError) {
        guard let vertexFunction = library.makeFunction(name: "swiftsky_quad_vertex") else {
            throw .shaderFunctionMissing(name: "swiftsky_quad_vertex")
        }
        guard let fragmentFunction = library.makeFunction(name: "swiftsky_debug_grid_fragment") else {
            throw .shaderFunctionMissing(name: "swiftsky_debug_grid_fragment")
        }

        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.label = "swiftSky.debugWorldGrid"
        descriptor.vertexFunction = vertexFunction
        descriptor.fragmentFunction = fragmentFunction
        let attachment = descriptor.colorAttachments[0]!
        attachment.pixelFormat = pixelFormat
        // Premultiplied "over" the black background, like the ship (023 research R8).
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
    }

    /// Draws the grid for one frame: one fullscreen triangle-strip draw through the background
    /// quad's vertices, with the camera handed to the fragment as 16 bytes of uniforms — the world
    /// point at surface pixel (0, 0), the world units per pixel and the spacing. The grid owns no
    /// geometry and no buffers, so this allocates nothing on any surface, at any distance flown
    /// (023 FR-009, contract C23). The uniforms carry the camera, so the lines stay world-fixed
    /// while it moves — the scrolling effect the feature needs (023 research R7, contract C20).
    ///
    /// - Parameter camera: the frame's one camera, the same value the sprite and the overlay draw
    ///   through (023 FR-007, contract C15). `nil` draws no grid — no camera, no world content —
    ///   and the rest of the frame is unchanged.
    /// - Parameter surface: the frame's raster target, for its backing scale.
    /// - Parameter quad: the background quad, for its vertex buffer: the shared `swiftsky_quad_vertex`
    ///   places the grid's fragments across the surface (023 research R7).
    func encode(
        camera: Camera?,
        surface: RenderSurface,
        quad: FullscreenQuad,
        encoder: any MTLRenderCommandEncoder
    ) {
        guard let camera else { return }
        let origin = camera.world(fromView: Vector2(x: 0, y: 0))
        var uniforms = GridUniforms(
            origin: SIMD2(Float(origin.x), Float(origin.y)),
            worldUnitsPerPixel: Float(1 / (surface.backingScale * camera.zoom)),
            spacingWorldUnits: Style.spacingWorldUnits
        )
        encoder.setRenderPipelineState(pipelineState)
        encoder.setVertexBuffer(quad.vertexBuffer, offset: 0, index: 0)
        withUnsafeBytes(of: &uniforms) { bytes in
            encoder.setFragmentBytes(bytes.baseAddress!, length: bytes.count, index: 0)
        }
        encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: Self.vertexCount)
    }
}

/// Mirrors `swiftsky::GridUniforms` in Shaders.metal — 16 bytes.
struct GridUniforms {
    /// The world point at surface pixel (0, 0), in the world's axes (+x right, +y up).
    var origin: SIMD2<Float>

    /// World units per surface pixel: `1 / backingScale`.
    var worldUnitsPerPixel: Float

    /// One line every this many world units (`DebugWorldGrid.Style.spacingWorldUnits`).
    var spacingWorldUnits: Float
}

#endif
