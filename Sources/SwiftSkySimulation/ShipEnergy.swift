/// Why a draw of energy was refused (SKY-119). A refusal never changes the battery.
public enum EnergyRejection: Sendable, Equatable {
    /// The amount was negative or not finite.
    case invalidAmount
    /// The battery holds less than the amount.
    case insufficientEnergy
}

/// A ship's generator and battery (SKY-119): the generator makes energy every tick, consumers draw it from
/// the battery, and what the battery cannot hold is lost. On-demand shields (SKY-120) and the booster
/// (SKY-126) draw from it.
public struct ShipEnergy: Sendable, Equatable {
    /// The starting ship's battery capacity and generator output, in energy
    /// points, from her data (SKY-122).
    public static let defaultCapacity: Double = StartingShip.lisiaLapa.batteryCapacity
    public static let defaultOutputPerSecond: Double = StartingShip.lisiaLapa.generatorOutputPerSecond

    /// The launch ship: a full battery.
    public static let launch = ShipEnergy()

    /// The most the battery holds, and so the most one draw can take.
    public let capacity: Double

    /// Energy generated per second.
    public let outputPerSecond: Double

    /// Energy in the battery, `0...capacity`.
    public private(set) var charge: Double

    /// A ship's energy, with a full battery unless `charge` says otherwise. A negative or non-finite
    /// capacity or output becomes 0, and the charge is brought into `0...capacity`: a saved charge no
    /// longer fits a battery that has shrunk since.
    init(
        capacity: Double = defaultCapacity,
        outputPerSecond: Double = defaultOutputPerSecond,
        charge: Double = .infinity
    ) {
        self.capacity = capacity.isFinite ? max(0, capacity) : 0
        self.outputPerSecond = outputPerSecond.isFinite ? max(0, outputPerSecond) : 0
        self.charge = min(self.capacity, max(0, charge))
    }

    /// Takes `amount` from the battery, whole or not at all. A consumer calls it once for every tick it
    /// runs; when several draw on one tick, the first to ask is served first. Returns `nil` when accepted,
    /// else the reason.
    mutating func draw(_ amount: Double) -> EnergyRejection? {
        guard amount.isFinite, amount >= 0 else { return .invalidAmount }
        guard amount <= charge else { return .insufficientEnergy }
        charge -= amount
        return nil
    }

    /// One tick of generation. It runs after the tick's draws, so only the surplus charges the battery and
    /// only what is left over at capacity is lost.
    mutating func tick() {
        charge = min(capacity, charge + outputPerSecond * FixedTimestep.tickDuration)
    }
}
