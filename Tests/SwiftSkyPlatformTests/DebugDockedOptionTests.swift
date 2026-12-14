#if SWIFTSKY_INSTRUMENTATION
import Testing

@testable import SwiftSkyPlatform

/// `--debug-docked` / `--debug-docked-quiet` (025 FR-012, contracts C30–C31, quickstart check 4).
/// Parsing only: the screen itself is SwiftUI — purely visual, exempt — validated by the
/// quickstart's instrumented-build checks 5–6 instead (025 tasks.md's Tests note). Each argument is
/// independent of the other and of the existing debug arguments when mixed; the strings are exact,
/// because a typo'd argument would silently launch the game without the screen and void check 5.
@Suite("DebugDockedOption")
struct DebugDockedOptionTests {
    @Test(
        "docked and quiet are true only with their own arguments, independent of each other and of the other debug arguments",
        arguments: [
            ([String](), false, false),
            (["--debug-docked"], true, false),
            (["--debug-docked-quiet"], false, true),
            (["--debug-docked", "--debug-docked-quiet"], true, true),
            (["--no-ship", "--debug-docked"], true, false),
            (["--no-debug-overlay", "--debug-docked-quiet"], false, true),
            (["--debug-ship-spin", "--no-interpolation"], false, false),
            (["--debug-ship-spin", "--no-interpolation", "--debug-docked"], true, false),
            (["--no-debug-cargo", "--debug-docked-quiet"], false, true),
            (["--debug-world-grid"], false, false),
            (["--debug-main-stall"], false, false),
            (["--debug-text"], false, false),
            (["--no-bodies"], false, false),
        ]
    )
    func launchArguments(arguments: [String], docked: Bool, quiet: Bool) {
        let option = DebugDockedOption(arguments: ["swiftSky"] + arguments)
        #expect(option.docked == docked)
        #expect(option.quiet == quiet)
    }

    @Test("The argument strings are exactly --debug-docked and --debug-docked-quiet")
    func argumentStrings() {
        #expect(DebugDockedOption.dockedArgument == "--debug-docked")
        #expect(DebugDockedOption.quietArgument == "--debug-docked-quiet")
    }
}
#endif
