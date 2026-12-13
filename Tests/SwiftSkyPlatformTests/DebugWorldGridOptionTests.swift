#if SWIFTSKY_INSTRUMENTATION
import Testing

@testable import SwiftSkyPlatform

/// `--debug-world-grid` (023 FR-009, contracts C20, C22). Parsing only: the grid's drawing is shader
/// code — purely visual, exempt — validated by the quickstart's instrumented-build checks instead
/// (023 research R10).
@Suite("DebugWorldGridOption")
struct DebugWorldGridOptionTests {
    @Test(
        "The grid is drawn only with --debug-world-grid, independent of the other debug arguments",
        arguments: [
            ([String](), false),
            (["--debug-world-grid"], true),
            (["--no-ship", "--debug-world-grid"], true),
            (["--no-debug-overlay"], false),
            (["--no-debug-overlay", "--debug-world-grid"], true),
            (["--debug-ship-spin", "--no-interpolation"], false),
            (["--debug-ship-spin", "--no-interpolation", "--debug-world-grid"], true),
            (["--no-debug-cargo"], false),
            (["--debug-main-stall"], false),
            (["--debug-text"], false),
        ]
    )
    func launchArguments(arguments: [String], draws: Bool) {
        #expect(DebugWorldGridOption(arguments: ["swiftSky"] + arguments).draws == draws)
    }

    @Test("The argument string is exactly --debug-world-grid")
    func argumentString() {
        #expect(DebugWorldGridOption.argument == "--debug-world-grid")
    }
}
#endif
