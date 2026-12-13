#if SWIFTSKY_INSTRUMENTATION
import Testing

@testable import SwiftSkyPlatform

/// `--debug-world-grid` (023 contract C10). Parsing only.
@Suite("DebugWorldGridOption")
struct DebugWorldGridOptionTests {
    private static let others = [
        "--no-ship", "--no-debug-overlay", "--no-debug-cargo", "--debug-ship-spin", "--no-interpolation",
    ]

    @Test("The grid is off with no arguments and with every other debug switch")
    func offWithoutTheSwitch() {
        #expect(!DebugWorldGridOption(arguments: ["swiftSky"]).showsGrid)
        for other in Self.others {
            #expect(!DebugWorldGridOption(arguments: ["swiftSky", other]).showsGrid)
        }
        #expect(!DebugWorldGridOption(arguments: ["swiftSky"] + Self.others).showsGrid)
    }

    @Test("The grid is on with --debug-world-grid alone and combined with each other switch")
    func onWithTheSwitch() {
        #expect(DebugWorldGridOption(arguments: ["swiftSky", "--debug-world-grid"]).showsGrid)
        for other in Self.others {
            #expect(DebugWorldGridOption(arguments: ["swiftSky", other, "--debug-world-grid"]).showsGrid)
            #expect(DebugWorldGridOption(arguments: ["swiftSky", "--debug-world-grid", other]).showsGrid)
        }
        #expect(DebugWorldGridOption(arguments: ["swiftSky"] + Self.others + ["--debug-world-grid"]).showsGrid)
    }

    @Test("The grid switch changes no other option's result")
    func changesNothingElse() {
        let without = ["swiftSky", "--no-ship", "--no-debug-cargo", "--no-interpolation"]
        let with = without + ["--debug-world-grid"]
        #expect(DebugShipOptions(arguments: with) == DebugShipOptions(arguments: without))
        #expect(DebugCargoOption(arguments: with) == DebugCargoOption(arguments: without))
        #expect(DebugMainStall(arguments: with) == DebugMainStall(arguments: without))
    }
}
#endif
