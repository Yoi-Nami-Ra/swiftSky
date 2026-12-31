/// The publish decision, a pure value on the loop thread (025 FR-003–FR-005, contracts C4–C9,
/// data-model §2) — shaped like `DisplayIntervalLearner`: a plain value the frame loop feeds once
/// per frame, headless-testable, with no clock, screen or Metal of its own (FR-033, research R3).
/// The timestamp is fed in: the frame's existing step-3 clock value, `nil` on frames that never
/// reached step 3.
///
/// The rules, one transition per frame (after the counted stretch, research R1):
///
/// "Open" is docked or the galaxy map open (SKY-56).
///
/// - **Both closed** — the state says no screen is open and the last published snapshot says so
///   too: one `Bool` guard, no candidate built, nothing published. A closed screen has
///   no consumer, so its data is never watched in detail (C5, FR-003).
/// - **Open on either side**: the candidate is built and compared against `lastPublished`.
///   An open-state change publishes on the frame that applies it, ahead of the cadence (C6,
///   FR-005) — user- or simulation-caused, never idle, and it needs no timestamp, so a leave applied
///   on a frame that never read the clock still publishes. A data-only change publishes only at
///   least `publishInterval` (1.0 s, the named constant from SKY-91's "1 Hz or lower") after the
///   last publish's timestamp (C7, FR-004); a frame with no timestamp cannot fire a cadence tick,
///   and a `nil` anchor (nothing published with a timestamp yet) publishes — the first-publish
///   case. An equal candidate publishes nothing, ever (C4, FR-003).
/// - **Every publish** — prompt or cadenced — bumps `sequence` and re-anchors the cadence with the
///   frame's timestamp, so an open-state publish also postpones the next data publish by the full
///   interval (C8); a publish on a frame with no timestamp keeps the old anchor (C9). A publish
///   with a stale timestamp cannot happen: the cadence rule above only fires on one.
/// - **Suppressed** (the quiet measurement mode, FR-012, research R10): never publishes at all —
///   prompt or cadenced (C31).
struct ScreenChannel {
    /// The least time between two data publishes, in seconds (FR-004, SKY-91's "1 Hz or lower").
    static let publishInterval = 1.0

    /// The last snapshot handed to the main thread; `nil` before the first publish (FR-001: the
    /// loop's only UI-facing state).
    private(set) var lastPublished: ScreenSnapshot?

    /// The frame timestamp of the last publish — the cadence anchor (research R3). `nil` until a
    /// publish happens on a frame that read the clock; a `nil` anchor lets the next data change
    /// publish at once (C7's first-publish case).
    private(set) var lastDataPublishClock: Double?

    /// The monotonic publish counter, handed to the model with each snapshot (research R5): the
    /// model drops any sequence it has already met or passed, which is what keeps two publishes
    /// close together from applying out of order.
    private(set) var sequence: UInt64 = 0

    /// The quiet measurement mode: never publish (FR-012, C31, research R10).
    var suppressed = false

    /// One frame's publish decision (the only entry; called once per frame, after the counted
    /// stretch).
    ///
    /// - Parameters:
    ///   - stateOpen: whether the simulation state says the screen is open — the docked state
    ///     or the map's (027: the docked screen's open state **is** 026's docked state), fed separately
    ///     so the both-closed guard needs no candidate at all.
    ///   - candidate: builds the full snapshot from the frame's final state. Non-escaping, and
    ///     called only while a screen is open on either side (C5), so the closed-screen frame costs
    ///     one `Bool` guard and nothing else.
    ///   - timestamp: the frame's step-3 clock value, `nil` on frames that never reached step 3
    ///     (FR-033).
    /// - Returns: the snapshot to publish — `nil` means this frame publishes nothing. On a publish
    ///   the caller hops the snapshot with `sequence` to the model; the returned value is the new
    ///   `lastPublished`.
    mutating func decide(
        stateOpen: Bool,
        candidate: () -> ScreenSnapshot,
        timestamp: Double?
    ) -> ScreenSnapshot? {
        guard !suppressed else { return nil }
        // Both closed: one guard, no candidate, nothing (C5, FR-003).
        guard stateOpen || lastPublished?.isDocked == true || lastPublished?.mapOpen == true else { return nil }

        let snapshot = candidate()
        if let last = lastPublished, last == snapshot { return nil }  // C4, FR-003.

        // An open-state change publishes on the frame that applies it, ahead of the cadence (C6,
        // FR-005) — the docked screen's flag and, since 028, the market screen's own
        // (contracts/market-screen.md C1): the market's open and close are what show and remove
        // that screen, so they never wait for the data cadence. User- or simulation-caused, never
        // idle, and it needs no timestamp, so a transition applied on a frame that never read the
        // clock still publishes.
        if snapshot.isDocked != lastPublished?.isDocked
            || snapshot.marketOpen != lastPublished?.marketOpen
            // The map's opening, closing and selection never wait either (SKY-56 FR-005).
            || snapshot.mapOpen != lastPublished?.mapOpen
            || snapshot.mapPlot != lastPublished?.mapPlot
        {
            return publish(snapshot, timestamp: timestamp)  // C6, FR-005.
        }
        // A data-only change: cadenced (C7, FR-004). No timestamp on this frame — no cadence tick.
        guard let timestamp else { return nil }
        guard let anchor = lastDataPublishClock else { return publish(snapshot, timestamp: timestamp) }
        guard timestamp - anchor >= Self.publishInterval else { return nil }
        return publish(snapshot, timestamp: timestamp)
    }

    /// Records a publish: bumps the sequence, stores the snapshot, re-anchors the cadence (C8, C9).
    /// Returns the published snapshot — the caller hops it with `sequence`.
    private mutating func publish(_ snapshot: ScreenSnapshot, timestamp: Double?) -> ScreenSnapshot {
        sequence += 1
        lastPublished = snapshot
        if let timestamp { lastDataPublishClock = timestamp }
        return snapshot
    }
}
