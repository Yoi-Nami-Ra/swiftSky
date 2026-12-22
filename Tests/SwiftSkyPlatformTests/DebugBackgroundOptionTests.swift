#if SWIFTSKY_INSTRUMENTATION
import Testing

@testable import SwiftSkyPlatform

@Suite("DebugBackgroundOption")
struct DebugBackgroundOptionTests {
    @Test(
        "The background is hidden only with --no-background",
        arguments: [
            ([String](), false),
            (["--no-background"], true),
            (["--no-ship", "--no-bodies"], false),
            (["--no-debug-overlay", "--no-background"], true),
        ]
    )
    func launchArguments(arguments: [String], hidesBackground: Bool) {
        #expect(DebugBackgroundOption(arguments: ["swiftSky"] + arguments).hidesBackground == hidesBackground)
    }
}
#endif
