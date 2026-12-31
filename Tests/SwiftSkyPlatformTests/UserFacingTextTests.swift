import Testing

import SwiftSkyRendering
@testable import SwiftSkyPlatform

/// The user-facing wording resolves from the package's String Catalog (SKY-15).
@Suite("UserFacingText")
struct UserFacingTextTests {
    @Test(
        "Every renderer failure resolves to catalog text, not its key",
        arguments: [
            (RendererError.noGraphicsDevice, "graphics device"),
            (.shaderLibraryUnavailable, "compiled graphics shaders"),
            (.shaderFunctionMissing(name: "vertex_main"), "“vertex_main”"),
            (.pipelineStateCreationFailed(underlying: "bad format"), "pipeline: bad format"),
            (.geometryBufferCreationFailed, "graphics memory"),
            (.shipImageUnavailable(reason: "ship.png is missing"), "ship image (ship.png is missing)"),
            (.bodyImageUnavailable(reason: "star.png is missing"), "body image (star.png is missing)"),
            (.backgroundImageUnavailable(reason: "space.jpg is missing"), "background image (space.jpg is missing)"),
            (.pauseHUDUnavailable(reason: "word: no texture"), "pause display (word: no texture)"),
        ]
    )
    func explanation(error: RendererError, fragment: String) {
        let text = UserFacingText.explanation(for: error)
        #expect(text.contains(fragment))
        #expect(!text.hasPrefix("failure."))
        #expect(!text.contains("%@"))
    }

    @Test("The other strings resolve to their English wording")
    func fixedStrings() {
        #expect(UserFacingText.failureTitle == "swiftSky cannot start")
        #expect(UserFacingText.quit == "Quit")
        #expect(UserFacingText.surfaceAccessibilityLabel == "swiftSky game surface")
        #expect(UserFacingText.closeMenuItem == "Close")
        #expect(UserFacingText.pausePaused == "Paused")
        #expect(UserFacingText.boostActionStart == "Start boost" && UserFacingText.boostActionStop == "Stop boost")
        #expect(UserFacingText.boostState(.ready) == nil && UserFacingText.boostState(.unavailable) == nil)
        #expect(UserFacingText.boostAnnouncement(from: .ready, to: .on) == "Boost on")
        #expect(UserFacingText.boostAnnouncement(from: .on, to: .ready) == "Boost off")
        #expect(UserFacingText.boostAnnouncement(from: .on, to: .depleted) == "Boost stopped, battery empty")
        #expect(UserFacingText.boostAnnouncement(from: .unavailable, to: .ready) == nil)
        #expect(UserFacingText.pauseResumed == "Resumed")
        #expect(UserFacingText.pauseActionPause == "Pause")
        #expect(UserFacingText.pauseActionResume == "Resume")
    }
}
