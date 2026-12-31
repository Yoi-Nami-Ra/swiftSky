// DebugChart.swift — trying chart states by hand (SKY-56), since the shipped chart is all-licensed. Debug
// and instrumented Release builds only.

#if SWIFTSKY_INSTRUMENTATION
import SwiftSkySimulation

/// `--debug-chart=<id>:<state>,…`: a new game with those chart states; a lane is `<id>|<id>`. A state is a
/// `ChartState` raw value. A bad entry is ignored. Implies `--no-save`.
struct DebugChartOption: Equatable {
    static let argumentPrefix = "--debug-chart="

    /// The chart asked for; `nil` without a good entry.
    var chart: GalaxyChart?

    init(arguments: [String]) {
        guard let argument = arguments.first(where: { $0.hasPrefix(Self.argumentPrefix) }) else { return }
        for entry in argument.dropFirst(Self.argumentPrefix.count).split(separator: ",") {
            let parts = entry.split(separator: ":", omittingEmptySubsequences: false)
            guard parts.count == 2, let state = ChartState(rawValue: String(parts[1])) else { continue }
            let ids = parts[0].split(separator: "|", omittingEmptySubsequences: false).map(String.init)
            guard ids.count <= 2, !ids.contains("") else { continue }
            var changed = chart ?? .newGame
            if ids.count == 2 {
                changed.setState(state, ofLaneBetween: ids[0], and: ids[1])
            } else {
                changed.setState(state, ofSystem: ids[0])
            }
            chart = changed
        }
    }
}
#endif
