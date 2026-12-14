import SwiftSkySimulation

/// What one publish carries from the frame loop to the main thread (025 FR-001, contracts C1–C3,
/// data-model §1): the docked screen's open state and the open screen's data — the docked flag
/// (026's docked state as one bit), the docked body's display name and the docked body's kind
/// (027, contracts/snapshot-and-model.md S1–S3).
///
/// ## Sources, read-only
///
/// Built from the frame's **final** simulation state — the latest tick after step 4's advance, the
/// state the debug overlay reads (015 FR-005) — never the drawn, interpolated pose (FR-001). The
/// flag is `state.docked != nil` (026 FR-007): the screen state and the docked state are one fact
/// in the logic layer, so the screen is visible exactly while the state names a body. The name and
/// kind are the docked body's facts from 024's validated data, resolved through the launch system —
/// the platform layer's only holder of it, the same resolution the docked log line makes (026
/// FR-013, contract C13). A copy, never an alias: no reference into the loop's state crosses, and
/// the loop keeps no UI-facing state beyond the channel's `lastPublished` (FR-001).
///
/// ## Heap-free
///
/// The whole snapshot is a stack value: the name is a shared string value (a copy-on-write retain,
/// not a malloc), the kind a case value, the flag a `Bool` — so building and comparing a snapshot
/// allocates nothing (FR-002, contract C3, S3) — the per-frame change check costs nothing wherever
/// it runs.
///
/// Equality is exact, field by field — no tolerances (FR-003, data-model §1): a one-letter name
/// difference is a change, and the channel's cadence alone bounds the publish rate. `String.==`'s
/// fast path is the identity check, so comparing the shared name costs nothing in steady state.
///
/// Compiler-checked `Sendable` (001 FR-030): every field is a value, so the hop across to the main
/// actor is safe by construction. Compiled in every build — it is the mechanism, not a debug aid.
public struct ScreenSnapshot: Sendable, Equatable {
    /// Whether the ship is docked — the docked screen's open state, 026's docked state as one bit
    /// (contracts S1, S2): set exactly when the docked state names a body.
    public var isDocked: Bool

    /// The docked body's display name (024's validated data), or `nil` when not docked — carried
    /// as a shared string value, so the build's copy is a retain, not an allocation (S3).
    public var dockedBodyName: String?

    /// The docked body's kind — planet or station, never a star (a star is not dockable, 026
    /// FR-002) — or `nil` when not docked.
    public var dockedBodyKind: BodyKind?

    /// Creates a snapshot from explicit fields.
    public init(isDocked: Bool, dockedBodyName: String?, dockedBodyKind: BodyKind?) {
        self.isDocked = isDocked
        self.dockedBodyName = dockedBodyName
        self.dockedBodyKind = dockedBodyKind
    }

    /// Creates a snapshot from the frame's final simulation state (FR-001): the latest tick, never
    /// the drawn pose. The name and kind are resolved through the loaded system, which the caller
    /// holds (the platform layer's only holder of it, C13); `nil` — no system, or a stale index
    /// the docked state cannot produce — degrades to a nameless, kindless docked flag, which the
    /// screen's title fallback answers (FR-004).
    public init(state: SimulationState, system: StarSystem?) {
        self.isDocked = state.docked != nil
        guard let docked = state.docked, let system, system.bodies.indices.contains(docked.bodyIndex) else {
            self.dockedBodyName = nil
            self.dockedBodyKind = nil
            return
        }
        // One value copy of the body — the name's copy is a retain and the kind a case value, so
        // the whole build allocates nothing (S3).
        let body = system.bodies[docked.bodyIndex]
        self.dockedBodyName = body.name
        self.dockedBodyKind = body.kind
    }
}
