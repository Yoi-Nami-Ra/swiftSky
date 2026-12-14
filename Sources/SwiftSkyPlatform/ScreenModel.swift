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
/// The properties are `private(set)` (C16's visibility rule): SwiftUI reads them and shows or hides
/// a screen only from `isOpen`, but nothing on the main thread writes them except `apply` — no
/// control closes a screen directly, only a published snapshot's open state does. The loop touches
/// the reference only inside the hop (C12). Compiled in every build — it is the mechanism, not a
/// debug aid.
@MainActor
@Observable
final class ScreenModel {
    /// Whether the screen is open. SwiftUI's only source for showing or hiding a screen (C16).
    private(set) var isOpen: Bool

    /// The ship's current speed in world units per second — the changing field (FR-013).
    private(set) var shipSpeed: Double = 0

    /// The hold's total capacity, in tons (022) — a static field.
    private(set) var holdCapacity: Int = 0

    /// How many of `holdTons`' slots are valid rows, `0...16`; slots past the count are not rows
    /// (FR-002, the omission rule). A static field.
    private(set) var holdCommodityCount: Int = 0

    /// The hold's per-slot tons, read out of the snapshot's hold for the view: `0..<holdCommodityCount`
    /// are the rows, the rest are not (FR-002).
    private(set) var holdTons = InlineArray<16, Int>(repeating: 0)

    /// The highest publish sequence applied (C14): any snapshot whose sequence is not greater is
    /// dropped, so a late-arriving older publish can never overwrite a newer one (FR-005, research
    /// R5 — unstructured hops give no FIFO, the guard makes the ordering structural).
    private var lastAppliedSequence: UInt64 = 0

    /// Creates the model. Closed with zeroed data fields by default (C15): every change arrives
    /// through `apply`. The single exception is the `--debug-docked-quiet` measurement mode, which
    /// passes `initiallyOpen: true` to match the same initial condition the argument gives the
    /// simulation — a suppressed channel cannot carry the opening, so it travels at construction
    /// (FR-012, research R10). The exception exists only in instrumented builds.
    init(initiallyOpen: Bool = false) {
        self.isOpen = initiallyOpen
    }

    /// Applies a published snapshot (C13, C14). First the order guard: a sequence not greater than
    /// the last applied changes nothing — the visible state after any sequence of hops equals the
    /// state the highest sequence carried. Then each field is compared with the model's current
    /// value and only the ones that differ are written: the `@Observable` tracked properties fire
    /// only on actual assignment, so an unchanged field re-renders nothing (FR-007, research R6).
    func apply(_ snapshot: ScreenSnapshot, sequence: UInt64) {
        guard sequence > lastAppliedSequence else { return }
        lastAppliedSequence = sequence

        if isOpen != snapshot.screenOpen { isOpen = snapshot.screenOpen }
        if shipSpeed != snapshot.shipSpeed { shipSpeed = snapshot.shipSpeed }
        if holdCapacity != snapshot.hold.capacity { holdCapacity = snapshot.hold.capacity }
        if holdCommodityCount != snapshot.hold.commodityCount {
            holdCommodityCount = snapshot.hold.commodityCount
        }
        // The hold's slots, compared one by one and written one by one: a speed-only change leaves
        // every slot untouched. Slots past the count are carried as zeros, not rows (FR-002).
        var index = 0
        while index < CargoHold.maxCommodities {
            let tons = index < snapshot.hold.commodityCount ? snapshot.hold.tons(of: index) : 0
            if holdTons[index] != tons { holdTons[index] = tons }
            index += 1
        }
    }
}
