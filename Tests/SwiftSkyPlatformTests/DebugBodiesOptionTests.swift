#if SWIFTSKY_INSTRUMENTATION
import Testing

@testable import SwiftSkyPlatform

/// `--no-bodies` (024 FR-016, contracts C30–C32, quickstart check 10). Parsing only, like its
/// siblings: the bodies' drawing is GPU-side and purely visual — exempt — validated by the
/// quickstart's instrumented-build checks instead (024 research R11).
@Suite("DebugBodiesOption")
struct DebugBodiesOptionTests {
    @Test(
        "Bodies are hidden only with --no-bodies, independent of the other debug arguments",
        arguments: [
            ([String](), false),
            (["--no-bodies"], true),
            (["--no-ship", "--no-bodies"], true),
            (["--no-debug-overlay"], false),
            (["--no-debug-overlay", "--no-bodies"], true),
            (["--debug-ship-spin", "--no-interpolation"], false),
            (["--debug-ship-spin", "--no-interpolation", "--no-bodies"], true),
            (["--no-debug-cargo"], false),
            (["--debug-main-stall"], false),
            (["--debug-text"], false),
            (["--debug-world-grid"], false),
        ]
    )
    func launchArguments(arguments: [String], hidesBodies: Bool) {
        #expect(DebugBodiesOption(arguments: ["swiftSky"] + arguments).hidesBodies == hidesBodies)
    }

    @Test("The argument string is exactly --no-bodies")
    func argumentString() {
        #expect(DebugBodiesOption.argument == "--no-bodies")
    }
}
#endif
