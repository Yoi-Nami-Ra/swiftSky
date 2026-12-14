import Foundation
import SwiftSkyRendering

/// Every user-facing string, looked up in this package's `Resources/Localizable.xcstrings` (SKY-15).
///
/// The platform layer owns all user-facing wording. A new string gets a key in the catalog and a member
/// here, with no `defaultValue`, so that a missing entry shows as its key and the tests catch it.
/// English is the only language. Debug-overlay text is developer-only and does not belong here.
public enum UserFacingText {
    /// The renderer-failure notice's heading and accessibility label (001 FR-024).
    static var failureTitle: String { String(localized: "failure.title", bundle: .module) }

    static var quit: String { String(localized: "failure.quit", bundle: .module) }

    /// The game surface's accessibility label (001 FR-009).
    static var surfaceAccessibilityLabel: String { String(localized: "surface.accessibilityLabel", bundle: .module) }

    /// The macOS Close menu item; public because the app target declares the menu.
    public static var closeMenuItem: String { String(localized: "menu.close", bundle: .module) }

    /// What failed, for the renderer-failure notice and the FR-026 log line.
    static func explanation(for error: RendererError) -> String {
        switch error {
        case .noGraphicsDevice:
            String(localized: "failure.noGraphicsDevice", bundle: .module)
        case .shaderLibraryUnavailable:
            String(localized: "failure.shaderLibraryUnavailable", bundle: .module)
        case .shaderFunctionMissing(let name):
            String(format: String(localized: "failure.shaderFunctionMissing", bundle: .module), name)
        case .pipelineStateCreationFailed(let underlying):
            String(format: String(localized: "failure.pipelineStateCreationFailed", bundle: .module), underlying)
        case .geometryBufferCreationFailed:
            String(localized: "failure.geometryBufferCreationFailed", bundle: .module)
        case .shipImageUnavailable(let reason):
            String(format: String(localized: "failure.shipImageUnavailable", bundle: .module), reason)
        case .bodyImageUnavailable(let reason):
            String(format: String(localized: "failure.bodyImageUnavailable", bundle: .module), reason)
        }
    }
}
