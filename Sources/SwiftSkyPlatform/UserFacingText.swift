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

    /// The docked screen's wording (027 FR-004, FR-006, FR-010, research R7, SKY-15): every string
    /// the docked screen shows or announces, through the catalog with no `defaultValue` like all
    /// the rest. The screen is a shipping feature, not a debug aid, so the members are compiled in
    /// every build; the screen's file (`Sources/SwiftSkyPlatform/Screens/DockedScreen.swift`) is
    /// their only reader among views.
    ///
    /// The title's format (FR-004): `%@` is the docked body's name — the format precedent is
    /// `failure.shipImageUnavailable`'s `String(format:)` member.
    static func dockedTitle(_ name: String) -> String {
        String(format: String(localized: "docked.title", bundle: .module), name)
    }

    /// The title's fallback (FR-004): an empty or absent name shows the localized "Docked" wording
    /// alone — never a blank title. Defensive: 024 validates every name non-empty at load.
    static var dockedTitleFallback: String { String(localized: "docked.titleFallback", bundle: .module) }

    /// The Leave control (FR-005): posts the `leave` intent through the loop's event queue.
    static var dockedLeave: String { String(localized: "docked.leave", bundle: .module) }

    /// The Trade entry (FR-006): posts the `openMarketRequested` intent, offered only at a station.
    static var dockedTrade: String { String(localized: "docked.trade", bundle: .module) }

    /// The title's accessibility label (FR-010, research R7). `%@` is the docked body's name —
    /// the element that receives assistive focus on open announces where the ship is.
    static func dockedTitleAccessibilityLabel(_ name: String) -> String {
        String(format: String(localized: "docked.title.accessibilityLabel", bundle: .module), name)
    }

    /// The Leave control's accessibility label (FR-005, FR-010).
    static var dockedLeaveAccessibilityLabel: String {
        String(localized: "docked.leave.accessibilityLabel", bundle: .module)
    }

    /// The Trade entry's accessibility label (FR-006, FR-010).
    static var dockedTradeAccessibilityLabel: String {
        String(localized: "docked.trade.accessibilityLabel", bundle: .module)
    }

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
