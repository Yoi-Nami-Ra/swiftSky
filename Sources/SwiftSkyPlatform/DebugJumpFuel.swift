// DebugJumpFuel.swift — trying low fuel and the emergency jump by hand (SKY-116). Debug and instrumented
// Release builds only.

#if SWIFTSKY_INSTRUMENTATION
/// `--debug-jump-fuel=N`: a new game whose tank holds N units, with the ship just outside the
/// jump radius (docked, with `--debug-docked`). Anything but a whole number from 0 up is
/// ignored. Implies `--no-save`.
struct DebugJumpFuelOption: Equatable {
    static let argumentPrefix = "--debug-jump-fuel="

    var amount: Int?

    init(arguments: [String]) {
        amount = arguments.first { $0.hasPrefix(Self.argumentPrefix) }
            .flatMap { Int($0.dropFirst(Self.argumentPrefix.count)) }
            .flatMap { $0 >= 0 ? $0 : nil }
    }
}
#endif
