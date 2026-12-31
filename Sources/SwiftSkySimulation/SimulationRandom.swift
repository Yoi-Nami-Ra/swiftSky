/// The simulation's random numbers (SKY-121): the same seed gives the same sequence, and the seed and the
/// draw count are the whole state, so a saved game continues its sequence and never re-rolls. SplitMix64.
public struct SimulationRandom: Sendable, Equatable {
    public let seed: UInt64

    /// How many numbers have been drawn.
    public private(set) var drawCount: UInt64

    public init(seed: UInt64, drawCount: UInt64 = 0) {
        self.seed = seed
        self.drawCount = drawCount
    }

    /// The next number, evenly spread over `0..<1`.
    mutating func next() -> Double {
        drawCount &+= 1
        var bits = seed &+ drawCount &* 0x9E37_79B9_7F4A_7C15
        bits = (bits ^ (bits >> 30)) &* 0xBF58_476D_1CE4_E5B9
        bits = (bits ^ (bits >> 27)) &* 0x94D0_49BB_1331_11EB
        bits ^= bits >> 31
        return Double(bits >> 11) * 0x1p-53
    }
}
