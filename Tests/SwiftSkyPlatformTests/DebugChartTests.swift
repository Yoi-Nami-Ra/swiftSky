#if SWIFTSKY_INSTRUMENTATION
import SwiftSkySimulation
import Testing

@testable import SwiftSkyPlatform

/// `--debug-chart=` (SKY-56).
@Suite("Debug chart")
struct DebugChartTests {
    @Test func systemsAndLanes() {
        let option = DebugChartOption(arguments: [
            "swiftSky", "--debug-chart=quill:unknown,vesper|haven:known-unlicensed,anvil:story-hidden",
        ])
        var expected = GalaxyChart.newGame
        expected.setState(.unknown, ofSystem: "quill")
        expected.setState(.knownUnlicensed, ofLaneBetween: "haven", and: "vesper")
        expected.setState(.storyHidden, ofSystem: "anvil")
        #expect(option.chart == expected)
    }

    @Test func badEntriesAreIgnored() {
        let option = DebugChartOption(arguments: [
            "--debug-chart=quill,:unknown,a|b|c:unknown,haven|:unknown,anvil:gone,vesper:unknown",
        ])
        #expect(option.chart == GalaxyChart(systems: ["vesper": .unknown]))
    }

    @Test(arguments: [[String](), ["--debug-chart="], ["--debug-chart=quill:gone"], ["--debug-chart"]])
    func noGoodEntryIsNoChart(arguments: [String]) {
        #expect(DebugChartOption(arguments: arguments).chart == nil)
    }
}
#endif
