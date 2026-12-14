import SwiftSkySimulation

/// What one publish carries from the frame loop to the main thread (025 FR-001, contracts C1–C3,
/// data-model §1): the screen's open state and the open screen's data — the ship's current speed and
/// the cargo hold, embedded as the existing `CargoHold` value so no new row type exists.
///
/// ## Sources, read-only
///
/// Built from the frame's **final** simulation state — the latest tick after step 4's advance, the
/// state the debug overlay reads (015 FR-005) — never the drawn, interpolated pose (FR-001). The
/// speed is the magnitude of the ship's velocity, in world units per second; the hold is
/// `state.ship.hold` (022). A copy, never an alias: no reference into the loop's state crosses, and
/// the loop keeps no UI-facing state beyond the channel's `lastPublished` (FR-001).
///
/// ## Heap-free
///
/// The whole snapshot is a stack value: `CargoHold` stores its slots in `InlineArray<16, Int>`, so
/// building and comparing a snapshot allocates nothing (FR-002, contract C3) — the per-frame change
/// check costs nothing wherever it runs. The hold's own cap (16) is the row cap, and its slot
/// validity (`0..<commodityCount`) is the omission rule: at most 16 rows, slots past the count are
/// not rows, omitted by the hold's existing validity rather than truncated.
///
/// Equality is exact, field by field — no tolerances (FR-003, data-model §1): a 1-ulp speed
/// difference is a change, and the channel's cadence alone bounds the publish rate. `CargoHold.==`
/// compares capacity, count and every slot, so the embedded value is covered exactly too.
///
/// Compiler-checked `Sendable` (001 FR-030): every field is a value, so the hop across to the main
/// actor is safe by construction. Compiled in every build — it is the mechanism, not a debug aid.
public struct ScreenSnapshot: Sendable, Equatable {
    /// Whether the screen is open — the logic layer's screen state, `SimulationState.screenOpen`.
    public var screenOpen: Bool

    /// The ship's current speed in world units per second — the changing field. The magnitude of
    /// the ship's velocity.
    public var shipSpeed: Double

    /// The cargo hold: capacity, commodity count and per-slot tons — the static fields (022),
    /// embedded as the existing value. Slots past `commodityCount` are not rows (FR-002).
    public var hold: CargoHold

    /// Creates a snapshot from explicit fields.
    public init(screenOpen: Bool, shipSpeed: Double, hold: CargoHold) {
        self.screenOpen = screenOpen
        self.shipSpeed = shipSpeed
        self.hold = hold
    }

    /// Creates a snapshot from the frame's final simulation state (FR-001): the latest tick, never
    /// the drawn pose. The speed is the magnitude of the ship's velocity.
    public init(state: SimulationState) {
        self.screenOpen = state.screenOpen
        self.shipSpeed = Self.magnitude(of: state.ship.velocity)
        self.hold = state.ship.hold
    }

    /// The magnitude of a velocity, in world units per second.
    private static func magnitude(of velocity: Vector2) -> Double {
        (velocity.x * velocity.x + velocity.y * velocity.y).squareRoot()
    }
}
