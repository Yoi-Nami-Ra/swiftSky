import Observation
import SwiftSkySimulation

/// The main-thread landing of the channel (025 FR-007, FR-011, contracts C11–C16, data-model §3):
/// the `@Observable` value the published snapshots land in, with one stored property per snapshot
/// field, so `apply` writes only the fields that differ and unchanged fields re-render nothing
/// (FR-007).
///
/// Owned by the platform layer's surface host — created once in `GameSurfaceView.buildSetup()`,
/// carried on `Setup`, handed to `FrameLoop` at construction and to the screens from the same
/// `Setup` (research R6). One model per surface host; no singleton, no global (001 FR-015 — the
/// POC's `static let shared` is rejected). `@MainActor` isolation makes the reference `Sendable`
/// (001 FR-030), so the loop can hold it and hop each publish across.
///
/// The properties are `private(set)` (C16's visibility rule, contract M3): SwiftUI reads them and
/// shows or hides the docked screen only from `isDocked` (027 M1, FR-002), but nothing on the main
/// thread writes them except `apply` — no control closes a screen directly, only a published
/// snapshot's docked flag does. The loop touches the reference only inside the hop (C12). Compiled
/// in every build — it is the mechanism, not a debug aid.
@MainActor
@Observable
final class ScreenModel {
    /// Whether the ship is docked. SwiftUI's only source for showing or hiding the docked screen
    /// (027 contracts M1, C1/C2, FR-002).
    private(set) var isDocked: Bool

    /// The docked body's display name, or `nil` when not docked (027 S1, FR-004) — the title's
    /// data, applied per field so a flag-only publish re-renders nothing that reads it (M2).
    private(set) var dockedBodyName: String?

    /// The docked body's kind — planet or station — or `nil` when not docked (027 S1, FR-006):
    /// the fact the Trade entry's visibility derives from.
    private(set) var dockedBodyKind: BodyKind?

    /// The highest publish sequence applied (C14): any snapshot whose sequence is not greater is
    /// dropped, so a late-arriving older publish can never overwrite a newer one (FR-005, research
    /// R5 — unstructured hops give no FIFO, the guard makes the ordering structural).
    private var lastAppliedSequence: UInt64 = 0

    /// Creates the model. Undocked with no body data by default (C15): every change arrives
    /// through `apply`. The single exception is the `--debug-docked-quiet` measurement mode, which
    /// passes `initiallyDocked: true` to match the same initial condition the argument gives the
    /// simulation — a suppressed channel cannot carry the docking, so it travels at construction
    /// (FR-012, research R10). The exception exists only in instrumented builds.
    init(initiallyDocked: Bool = false) {
        self.isDocked = initiallyDocked
    }

    /// Applies a published snapshot (C13, C14). First the order guard: a sequence not greater than
    /// the last applied changes nothing — the visible state after any sequence of hops equals the
    /// state the highest sequence carried. Then each field is compared with the model's current
    /// value and only the ones that differ are written: the `@Observable` tracked properties fire
    /// only on actual assignment, so an unchanged field re-renders nothing (FR-007, research R6).
    /// A dock or undock transition changes the flag, name and kind together, so one publish
    /// carries all three (027 S5).
    func apply(_ snapshot: ScreenSnapshot, sequence: UInt64) {
        guard sequence > lastAppliedSequence else { return }
        lastAppliedSequence = sequence

        if isDocked != snapshot.isDocked { isDocked = snapshot.isDocked }
        if dockedBodyName != snapshot.dockedBodyName { dockedBodyName = snapshot.dockedBodyName }
        if dockedBodyKind != snapshot.dockedBodyKind { dockedBodyKind = snapshot.dockedBodyKind }
    }
}
