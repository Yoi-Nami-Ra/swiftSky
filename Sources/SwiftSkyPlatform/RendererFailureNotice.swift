import SwiftUI
import SwiftSkyRendering
import os

/// The one piece of user-visible content the platform-UI layer is permitted to draw (FR-024).
///
/// Everything else the user sees comes from the render pipeline (FR-001, FR-007). This exists because
/// the pipeline cannot draw the message about its own failure to initialise, and because leaving the
/// user with a blank window and no explanation would be worse.
///
/// Text-only by requirement: no graphics, no branding, no recovery controls beyond dismissal. Respects
/// Dynamic Type and is readable by assistive technology, so the one path where the user must read
/// something is not the one path that is inaccessible (FR-025).
public struct RendererFailureNotice: View {
    private let error: RendererError
    private let onDismiss: () -> Void
    /// The message's full height, measured by the scroll view; `nil` until the first layout.
    @State private var messageHeight: CGFloat?

    public init(error: RendererError, onDismiss: @escaping () -> Void) {
        self.error = error
        self.onDismiss = onDismiss
    }

    public var body: some View {
        VStack(spacing: 16) {
            // The message scrolls when it is taller than the space it has, as at the largest Dynamic
            // Type sizes in landscape. The scroll view is capped at the message's own height, so
            // when it fits the notice stays one block with Quit, centred, and does not bounce. Quit
            // sits outside the scroll view, so it is always reachable.
            ScrollView { message }
                .scrollBounceBehavior(.basedOnSize)
                .onScrollGeometryChange(for: CGFloat.self) { $0.contentSize.height } action: { _, height in
                    messageHeight = height
                }
                .frame(maxHeight: messageHeight)

            HStack {
                Spacer()
                Button(UserFacingText.quit, action: onDismiss)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
        // Before the frame below, so the accessibility container is the text block and Quit, not the
        // whole screen.
        .accessibilityElement(children: .contain)
        .accessibilityLabel(UserFacingText.failureTitle)
        .accessibilityValue(UserFacingText.explanation(for: error))
        // The notice brings its own black, filling the space it is given (still centred), rather than
        // relying on the host. Nothing else is black on the failure path: the black window background
        // is set by `MetalSurfaceView`, which is never built here, and the apps' `.background(.black)`
        // is sized to `GameSurfaceView`, so to the notice. Sized to its content, the notice was a black
        // band and the rest of the window showed the system background: white in light appearance
        // (SKY-100). The background is on the failure path only, so FR-001 / FR-004a are unaffected.
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.black)
        // On that black, the default label colour in light appearance is dark, so the heading and body
        // vanished and only Quit showed (SKY-100). Dark colours, for the notice only, keep it readable
        // in either appearance; the rest of the app, menus included, still follows the system.
        .environment(\.colorScheme, .dark)
    }

    private var message: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(UserFacingText.failureTitle)
                .font(.headline)

            Text(UserFacingText.explanation(for: error))
                .font(.body)
                // No line limit and fixed vertical size, so large Dynamic Type sizes wrap rather than
                // truncate: a truncated error message is no message at all.
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Emits the FR-026 diagnostic and traps in debug builds.
///
/// The diagnostic exists so the cause survives dismissal of the notice — a user who clicks Quit should
/// still leave a trace behind for whoever investigates. The debug trap exists so a developer meets the
/// failure at the point it happened rather than reading about it afterwards.
public enum RendererFailureReporter {
    private static let log = Logger(subsystem: "com.swiftsky.app", category: "renderer")

    public static func report(_ error: RendererError) {
        // English, the only language so far (SKY-15).
        let explanation = UserFacingText.explanation(for: error)
        log.error(
            "renderer initialisation failed code=\(error.diagnosticCode, privacy: .public) detail=\(explanation, privacy: .public)"
        )
        #if DEBUG
        assertionFailure("Renderer initialisation failed: \(error.diagnosticCode) — \(explanation)")
        #endif
    }
}
