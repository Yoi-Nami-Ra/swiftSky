#if SWIFTSKY_INSTRUMENTATION
import Testing

@testable import SwiftSkyPlatform

/// `--no-save` and `--reset-save` (032 FR-017).
@Suite("DebugSaveOption")
struct DebugSaveOptionTests {
    @Test(arguments: [
        ([String](), false, false),
        (["--no-save"], true, false),
        (["--reset-save"], false, true),
        (["--reset-save", "--no-save"], true, false),
        (["--debug-docked"], true, false),
        (["--debug-docked-quiet", "--reset-save"], true, false),
        (["--debug-ship-spin", "--reset-save"], true, false),
        (["--debug-shields=reset", "--reset-save"], true, false),
        (["--debug-jump-fuel=30", "--reset-save"], true, false),
        (["--debug-jump-fuel=-1"], false, false),
        (["--debug-gun", "--reset-save"], true, false),
        (["--debug-chart=quill:unknown", "--reset-save"], true, false),
        (["--debug-chart=quill:nonsense"], false, false),
        (["--no-ship", "--debug-world-grid"], false, false),
    ])
    func launchArguments(arguments: [String], disables: Bool, resets: Bool) {
        let option = DebugSaveOption(arguments: ["swiftSky"] + arguments)
        #expect(option.disablesSave == disables)
        #expect(option.resetsSave == resets)
    }

    @Test func argumentStrings() {
        #expect(DebugSaveOption.noSaveArgument == "--no-save")
        #expect(DebugSaveOption.resetArgument == "--reset-save")
    }
}
#endif
