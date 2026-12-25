#if SWIFTSKY_INSTRUMENTATION
import Testing

@testable import SwiftSkyPlatform

/// `--no-pause-hud` (033 research R6). Parsing only; the drawing is visual and exempt.
@Suite("DebugPauseHUDOption")
struct DebugPauseHUDOptionTests {
    @Test(
        "The pause HUD is hidden only with --no-pause-hud",
        arguments: [
            ([String](), false),
            (["--no-pause-hud"], true),
            (["--no-ship", "--no-background", "--no-pause-hud"], true),
            (["--no-ship", "--no-bodies", "--no-background"], false),
        ]
    )
    func launchArguments(arguments: [String], hidesPauseHUD: Bool) {
        #expect(DebugPauseHUDOption(arguments: ["swiftSky"] + arguments).hidesPauseHUD == hidesPauseHUD)
    }
}
#endif
