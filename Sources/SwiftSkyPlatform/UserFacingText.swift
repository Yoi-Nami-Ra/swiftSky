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

    #if SWIFTSKY_INSTRUMENTATION
    /// The verification screen's wording (025 FR-013, contract C29, SKY-15): every string the
    /// instrumented-only screen shows, through the catalog with no `defaultValue` like all the
    /// rest. Compiled only with the screen that reads them (contract C27: the screen exists in no
    /// other build, and its strings travel with it — FR-012), so a plain Release build carries
    /// no member that references them either.
    static var verificationTitle: String { String(localized: "verification.title", bundle: .module) }

    static var verificationSpeedLabel: String { String(localized: "verification.speed.label", bundle: .module) }

    static var verificationSpeedUnit: String { String(localized: "verification.speed.unit", bundle: .module) }

    /// The hold's total capacity. `%d` is the capacity in tons.
    static func verificationHoldCapacity(_ capacity: Int) -> String {
        String(format: String(localized: "verification.hold.capacity", bundle: .module), capacity)
    }

    /// One hold row's accessibility label. `%1$@` is the commodity's name, `%2$d` the tons held.
    static func verificationRowAccessibilityLabel(name: String, tons: Int) -> String {
        String(
            format: String(localized: "verification.hold.row.accessibilityLabel", bundle: .module),
            name,
            tons
        )
    }

    /// The Leave control (025 FR-010): posts the leave intent.
    static var verificationLeave: String { String(localized: "verification.leave", bundle: .module) }
    #endif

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
