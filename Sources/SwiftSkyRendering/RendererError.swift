/// Why the rendering pipeline could not be initialised.
///
/// Every one of these is a *construction* failure. Once a `Renderer` exists it is a working renderer,
/// so the per-frame path has no initialisation failure modes to handle — only the transient
/// drawable-unavailable case, which is not an error at all (FR-027a).
///
/// These are surfaced to the user through the text-only notice required by FR-024, and to the log
/// through the diagnostic required by FR-026. The wording is the platform layer's (`UserFacingText`).
public enum RendererError: Error, Equatable, Sendable {
    /// No Metal device could be obtained. Expected to be unreachable on the supported OS floor, since
    /// every iOS 26 / macOS 26 device has one (FR-022) — it exists so the reachable variants below
    /// surface through the same path.
    case noGraphicsDevice

    /// The compiled shader library could not be loaded from the bundle.
    case shaderLibraryUnavailable

    /// The shader library loaded, but a required function was absent from it.
    case shaderFunctionMissing(name: String)

    /// The render pipeline state could not be created from the compiled functions.
    case pipelineStateCreationFailed(underlying: String)

    /// The full-screen quad's vertex buffer could not be allocated.
    case geometryBufferCreationFailed

    /// The ship image could not be used: it is missing from the app, is not a readable image, is not
    /// 80 × 80 pixels, or could not be put into graphics memory with its mip chain (007 FR-005, research
    /// R7). One case and one diagnostic code for all of them; `reason` says which step failed.
    case shipImageUnavailable(reason: String)

    /// A body, shot or hit image could not be used: missing from the app, not a readable image, not its
    /// expected size (1,024 × 1,024 pixels for a body), or not placeable in graphics memory with its mip chain (024 FR-012, contract C28).
    /// In `shipImageUnavailable`'s documented shape — one case and one diagnostic code for the
    /// family, `reason` naming the image and the step that failed.
    case bodyImageUnavailable(reason: String)

    /// The space background could not be used: missing from the app, not a readable image, not
    /// 1,920 × 1,080 pixels, or not placeable in graphics memory with its mip chain (SKY-35).
    case backgroundImageUnavailable(reason: String)

    /// The pause HUD's textures could not be made (033). At setup it fails the renderer; a later
    /// rebuild that fails keeps the previous ones.
    case pauseHUDUnavailable(reason: String)

    /// Terse, stable identifier for the FR-026 log diagnostic, so failures can be grepped and
    /// compared without depending on the wording.
    public var diagnosticCode: String {
        switch self {
        case .noGraphicsDevice: return "no_graphics_device"
        case .shaderLibraryUnavailable: return "shader_library_unavailable"
        case .shaderFunctionMissing: return "shader_function_missing"
        case .pipelineStateCreationFailed: return "pipeline_state_creation_failed"
        case .geometryBufferCreationFailed: return "geometry_buffer_creation_failed"
        case .shipImageUnavailable: return "ship_image_unavailable"
        case .bodyImageUnavailable: return "body_image_unavailable"
        case .backgroundImageUnavailable: return "background_image_unavailable"
        case .pauseHUDUnavailable: return "pause_hud_unavailable"
        }
    }
}
