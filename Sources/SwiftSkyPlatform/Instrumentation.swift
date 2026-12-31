import os
import SwiftSkyRendering
import SwiftSkySimulation

/// Per-frame measurement for the Principle III gates (FR-021d).
///
/// Compiled only when `SWIFTSKY_INSTRUMENTATION` is defined — debug and profiling builds, never
/// release (FR-021e). Emits to the log and never to the rendered surface or a platform-UI view, so
/// FR-001 and FR-007 stay absolute even while measuring.
///
/// Allocates nothing on the per-frame path (FR-021f): counters are inline integers on a struct the
/// loop owns, and the only string formatting happens in `summary()`, which the loop calls once per
/// reporting interval rather than once per frame, and in the one line that reports the allocation
/// counter's self-test at start.
///
/// Since 011 it also reports FR-021d's draw-path allocation counts: the frame loop's thread's heap
/// allocations per summary interval, the app's and the graphics framework's apart, counted by
/// `SwiftSkyAllocationCounter` and kept here in `FrameAllocationCounts`.
///
/// Since 012 it also reports the main thread's worst busy stretch and how many stretches overran the
/// frame interval (`mainworst=`, `mainover=`), measured on the main thread by `MainThreadStallProbe` and
/// taken here once per summary. The frame figures above cannot show a busy main thread: they are measured
/// on the frame loop's own thread.
///
/// It also logs each move order and each arrival (008 FR-015), so a run can be checked against where
/// the player tapped. Those lines are written only on the frames where an order is applied or the ship
/// arrives, never per frame.
///
/// Skipped and dropped frames are counted separately, because conflating them would make SC-003
/// unmeasurable: SC-003 forbids both during an idle session while FR-027a mandates skipping under
/// backpressure (FR-027c).
struct Instrumentation {
    #if SWIFTSKY_INSTRUMENTATION

    private static let log = Logger(subsystem: "com.swiftsky.app", category: "frame")

    /// Frames presented successfully.
    private(set) var presentedFrames: UInt64 = 0

    /// Frames the app declined to draw because no drawable was available (FR-027a).
    private(set) var skippedFrames: UInt64 = 0

    /// Frames that missed their display deadline because work overran the budget (FR-027c).
    private(set) var droppedFrames: UInt64 = 0

    private(set) var totalFrameSeconds: Double = 0
    private(set) var worstFrameSeconds: Double = 0

    /// Tick count last observed crossing the logic→render boundary. Logged so SC-020's monotonic
    /// increase is observable rather than merely asserted.
    private(set) var lastTickCount: UInt64 = 0

    /// The frame budget a frame must fit inside to avoid counting as dropped.
    private var budgetSeconds: Double

    /// Mean and worst over the last second, for the debug overlay (003 FR-004). Fed by
    /// `recordPresented` and restarted with the budget, so it never mixes two budgets' frames (FR-008).
    private var window = FrameTimeWindow()

    /// When the overlay's next snapshot is due: four times a second (003 FR-006).
    private var schedule = OverlayRefreshSchedule()

    /// The frame path's allocations since the last summary (011 FR-006).
    private var allocations = FrameAllocationCounts()

    /// Whether the allocation counter passed its self-test at start (011 research R8). Until it has, the
    /// summary reports `allocs=unavailable` rather than counts: a counter that is not counting would
    /// otherwise report the very zero check 25 is looking for.
    private(set) var allocationCounterReady = false

    /// The main thread's busy stretches (012). Owned by the frame loop, which installs it on the main
    /// thread; this side only publishes the frame interval and takes the figures.
    private let stallProbe: MainThreadStallProbe

    init(budgetSeconds: Double, stallProbe: MainThreadStallProbe = MainThreadStallProbe()) {
        self.budgetSeconds = budgetSeconds
        self.stallProbe = stallProbe
        stallProbe.restart(intervalSeconds: budgetSeconds)
    }

    /// Records a presented frame. No allocation.
    mutating func recordPresented(frameSeconds: Double, tickCount: UInt64) {
        presentedFrames += 1
        totalFrameSeconds += frameSeconds
        if frameSeconds > worstFrameSeconds { worstFrameSeconds = frameSeconds }
        if frameSeconds > budgetSeconds { droppedFrames += 1 }
        lastTickCount = tickCount
        window.record(frameSeconds: frameSeconds)
    }

    /// Records a frame skipped for want of a drawable. No allocation.
    mutating func recordSkipped() {
        skippedFrames += 1
    }

    /// Records one frame's allocation counts: whether it applied a queued event decides which field the
    /// app's allocations go to (011 FR-004). No allocation.
    mutating func recordFrameAllocations(app: UInt64, graphics: UInt64, appliedEvent: Bool) {
        allocations.record(app: app, graphics: graphics, appliedEvent: appliedEvent)
    }

    /// Records the allocation counter's self-test result and logs it, once, at start (011 research R8).
    mutating func markAllocationCounter(ready: Bool) {
        allocationCounterReady = ready
        if ready {
            Self.log.notice("allocation counter ready")
        } else {
            Self.log.notice("allocation counter unavailable")
        }
    }

    /// Updates the frame budget, and **restarts the measurement**.
    ///
    /// The restart is the point, not a side effect. Counters accumulated against the previous budget
    /// are not comparable with ones accumulated against the new budget, and mixing them produces a
    /// self-contradictory report: a real run showed `worst=11.0ms dropped=0 budget=8.3ms`, because that
    /// worst frame was judged against the 16.6 ms default in force before the display's true interval
    /// was known. A reader cannot tell from such a line whether SC-003 was met. Discarding the
    /// pre-budget-change frames makes every reported number belong to one budget.
    mutating func updateBudget(seconds: Double) {
        budgetSeconds = seconds
        presentedFrames = 0
        skippedFrames = 0
        droppedFrames = 0
        totalFrameSeconds = 0
        worstFrameSeconds = 0
        allocations.reset()
        stallProbe.restart(intervalSeconds: seconds)
        restartOverlayWindow()
    }

    /// The debug overlay's snapshot, on a due refresh only; `nil` on every other frame (003 FR-006).
    ///
    /// The budget, dropped, skipped and tick values are the same fields `summary()` logs, so the
    /// overlay and the log cannot disagree about them (003 FR-013). Taken before the frame is drawn, so
    /// it describes frames up to the previous one — a frame's time is known only once it has been drawn.
    /// No allocation: a closed bucket and a struct copy.
    mutating func overlayStatistics(at timestamp: Double) -> DebugOverlayStatistics? {
        // The refresh that anchors the schedule (at launch, or after a restart) starts the first bucket
        // rather than closing one, so the first value appears after a full second, not three quarters.
        let isAnchoring = schedule.nextDue == nil
        guard schedule.isDue(at: timestamp) else { return nil }
        if !isAnchoring { window.closeBucket() }
        return DebugOverlayStatistics(
            meanFrameSeconds: window.mean,
            worstFrameSeconds: window.worst,
            budgetSeconds: budgetSeconds,
            droppedFrames: droppedFrames,
            skippedFrames: skippedFrames,
            tickCount: lastTickCount
        )
    }

    /// Called when the surface is shown again after being hidden, and by `updateBudget`: frames from
    /// before the pause, or judged against the old budget, are not the last second's. The next frame
    /// refreshes the overlay at once (003 FR-008).
    mutating func restartOverlayWindow() {
        window.restart()
        schedule.restart()
    }

    /// Emits a summary, then starts a new allocation interval (011 FR-006). Called on a reporting interval,
    /// never per frame, and outside the counted stretch, so its formatting is never counted — this is the
    /// only per-run place that formats a string.
    ///
    /// `notice`, not `info`, and that is the entire reason FR-021d's output was invisible: `info`-level
    /// messages live in a memory ring buffer and are not written to the log store, so `log show` — which
    /// reads the store — finds nothing, with no error to say why. `notice` is the lowest level that
    /// persists by default, so the measurements can simply be read back after a run. Debug and
    /// profiling builds only (FR-021e), so this adds no release logging.
    ///
    /// The allocation fields follow the existing ones, which keep their names and order (011 FR-006,
    /// research R9): app-side allocations on frames without an event, frames without an event that
    /// allocated, app-side allocations on frames with an event, and graphics framework allocations. The
    /// main-thread figures come last, in both forms (012 contract C1).
    mutating func summary() {
        logSummary(stalls: stallProbe.take())
        allocations.reset()
    }

    /// Writes the summary line. Non-mutating, because `Logger`'s interpolations are escaping autoclosures
    /// and cannot capture a mutating `self`.
    private func logSummary(stalls: MainThreadStallFigures) {
        let mean = presentedFrames > 0 ? totalFrameSeconds / Double(presentedFrames) : 0
        let mainWorst = Double(stalls.worstMicroseconds) / 1000
        let mainOver = stalls.overCount
        if allocationCounterReady {
            Self.log.notice(
                """
                frames=\(self.presentedFrames, privacy: .public) \
                skipped=\(self.skippedFrames, privacy: .public) \
                dropped=\(self.droppedFrames, privacy: .public) \
                mean=\(mean * 1000, privacy: .public)ms \
                worst=\(self.worstFrameSeconds * 1000, privacy: .public)ms \
                budget=\(self.budgetSeconds * 1000, privacy: .public)ms \
                ticks=\(self.lastTickCount, privacy: .public) \
                allocs=\(self.allocations.appAllocations, privacy: .public) \
                allocframes=\(self.allocations.allocatingFrames, privacy: .public) \
                eventallocs=\(self.allocations.eventAppAllocations, privacy: .public) \
                gfxallocs=\(self.allocations.graphicsAllocations, privacy: .public) \
                mainworst=\(mainWorst, privacy: .public)ms \
                mainover=\(mainOver, privacy: .public)
                """
            )
        } else {
            Self.log.notice(
                """
                frames=\(self.presentedFrames, privacy: .public) \
                skipped=\(self.skippedFrames, privacy: .public) \
                dropped=\(self.droppedFrames, privacy: .public) \
                mean=\(mean * 1000, privacy: .public)ms \
                worst=\(self.worstFrameSeconds * 1000, privacy: .public)ms \
                budget=\(self.budgetSeconds * 1000, privacy: .public)ms \
                ticks=\(self.lastTickCount, privacy: .public) \
                allocs=unavailable \
                mainworst=\(mainWorst, privacy: .public)ms \
                mainover=\(mainOver, privacy: .public)
                """
            )
        }
    }

    /// Logs one applied move order request: where it was given and where it sent the ship, or why it was
    /// dropped (008 FR-015, research R6). Called by the frame loop after the counted stretch of the frame
    /// that applied it, so the allocations of writing the line are not counted as the event's (011 FR-004).
    /// `Logger` defers the formatting and builds no `String` here (FR-011).
    ///
    /// Since 026 an applied order may be a **dock order** (FR-013, contract C15): the outcome's dock
    /// target identifies it — the body's index in the system's data order, the identity `DockTarget`
    /// itself carries (C1, R4) — so the line writes `dock=<index>` beside the fields it writes today.
    /// A plain move order's line is byte-identical to before 026: no dock target, no dock field.
    ///
    /// An applied order also reports its planned path (010 FR-014): the predicted end point and tick,
    /// interpolated exactly as `recordArrival` writes the arrival, so the two lines can be compared as
    /// text (010 SC-009); the number of points; and whether the prediction arrives.
    func recordOrder(_ line: OrderLogLine) {
        let viewPoint = line.viewPoint
        switch line.outcome {
        case .ordered(let destination, let dockTarget):
            let end = line.predictedEnd ?? destination
            let endTick = line.predictedTicks
            let points = line.points
            let arrives = line.arrives ? "yes" : "no"
            if let dockTarget {
                let bodyIndex = dockTarget.bodyIndex
                Self.log.notice(
                    """
                    order view=(\(viewPoint.x, privacy: .public), \(viewPoint.y, privacy: .public)) \
                    world=(\(destination.x, privacy: .public), \(destination.y, privacy: .public)) \
                    dock=\(bodyIndex, privacy: .public) \
                    predicted=(\(end.x, privacy: .public), \(end.y, privacy: .public)) \
                    ticks=\(endTick, privacy: .public) points=\(points, privacy: .public) \
                    arrives=\(arrives, privacy: .public)
                    """
                )
            } else {
                Self.log.notice(
                    """
                    order view=(\(viewPoint.x, privacy: .public), \(viewPoint.y, privacy: .public)) \
                    world=(\(destination.x, privacy: .public), \(destination.y, privacy: .public)) \
                    predicted=(\(end.x, privacy: .public), \(end.y, privacy: .public)) \
                    ticks=\(endTick, privacy: .public) points=\(points, privacy: .public) \
                    arrives=\(arrives, privacy: .public)
                    """
                )
            }
        case .combatTarget(let combat):
            let what: String
            switch combat {
            case .selected(let id): what = "selected ship=\(id.rawValue)"
            case .firingStarted(let id): what = "firing ship=\(id.rawValue)"
            case .firingStopped(let id): what = "cease-fire ship=\(id.rawValue)"
            case .cleared(let id): what = "cleared ship=\(id.rawValue)"
            }
            Self.log.notice(
                """
                target \(what, privacy: .public) \
                view=(\(viewPoint.x, privacy: .public), \(viewPoint.y, privacy: .public))
                """
            )
        case .noCamera:
            Self.log.notice(
                """
                order dropped view=(\(viewPoint.x, privacy: .public), \(viewPoint.y, privacy: .public)) \
                reason=no-camera
                """
            )
        case .invalidDestination:
            Self.log.notice(
                """
                order dropped view=(\(viewPoint.x, privacy: .public), \(viewPoint.y, privacy: .public)) \
                reason=invalid-destination
                """
            )
        case .jumping:
            Self.log.notice(
                """
                order dropped view=(\(viewPoint.x, privacy: .public), \(viewPoint.y, privacy: .public)) \
                reason=jumping
                """
            )
        }
    }

    /// Logs one arrival: where the ship came to rest, and when (008 FR-015, SC-007b). Called once per
    /// arrival, by the frame loop, after the frame's counted stretch has closed: writing a log line
    /// allocates, and an arrival frame applies no event, so inside the stretch it broke check 25.
    func recordArrival(position: Vector2, tickCount: UInt64) {
        Self.log.notice(
            """
            arrived world=(\(position.x, privacy: .public), \(position.y, privacy: .public)) \
            ticks=\(tickCount, privacy: .public)
            """
        )
    }

    /// Logs one docking: the body the ship moored at, and when (026 FR-013, contract C16). Called once
    /// per dock order, by the frame loop, after the frame's counted stretch has closed — noted at the
    /// first frame that sees `state.docked != nil`, written beside the arrival line it sits next to,
    /// exactly as `recordArrival`'s note-then-write discipline (011 FR-004, research R8). The body's
    /// name is resolved through the loaded system by the frame loop (the platform layer's only holder
    /// of it, C13), so the line reads as the debug overlay's order line does (C17).
    func recordDocked(body: String, tickCount: UInt64) {
        Self.log.notice(
            """
            docked body=\(body, privacy: .public) ticks=\(tickCount, privacy: .public)
            """
        )
    }

    /// Logs one applied screen leave intent (025 FR-010, contract C25): `screen leave applied`, the
    /// line the frame loop's drain notes when a leave closes the screen and writes here after the
    /// counted stretch — like `recordOrder`, so the allocations of writing it are not counted as the
    /// event's (011 FR-004, 011 FR-006). A closed-state leave never reaches here (FR-009, check 7).
    /// The line carries no data (research R8): the message is a constant, so `Logger` builds no
    /// `String` here.
    func recordScreenLeaveApplied() {
        Self.log.notice("screen leave applied")
    }

    /// Logs one applied open-market intent (028 spec FR-012, contracts/trade.md C16, research
    /// R8): `market open`, one line per applied intent, noted by the frame loop's drain and
    /// written here after the counted stretch — the same mechanism and placement as the leave's
    /// (`recordScreenLeaveApplied`, 025 FR-010's rule for every applied screen intent). The
    /// line carries no data: the message is a constant, so `Logger` builds no `String` here.
    func recordMarketOpen() {
        Self.log.notice("market open")
    }

    /// Logs one applied close-market intent (028 contracts/trade.md C16, research R8):
    /// `market close` — `recordMarketOpen`'s exact shape, for the market screen's Back control.
    func recordMarketClose() {
        Self.log.notice("market close")
    }

    /// Logs one applied trade (028 contracts/trade.md C16, research R8): `trade buy water 5
    /// accepted` / `trade sell ore 3 rejected notEnoughCredits` — direction, the commodity's id
    /// (resolved by the frame loop through the loaded commodity ids, the docked line's
    /// name-resolution shape, with the index as the honest fallback), the amount, and the
    /// outcome with its named reason on a rejection. Called after the counted stretch, like
    /// `recordOrder`, so the allocations of writing the line are not counted as the event's
    /// (011 FR-004). `Logger` defers the formatting and builds no `String` here (FR-011).
    func recordTrade(request: TradeRequest, outcome: TradeOutcome, commodity: String) {
        let direction = request.direction == .buy ? "buy" : "sell"
        let amount = request.amount
        switch outcome {
        case .accepted:
            Self.log.notice(
                "trade \(direction, privacy: .public) \(commodity, privacy: .public) \(amount, privacy: .public) accepted"
            )
        case .rejected(let rejection):
            Self.log.notice(
                "trade \(direction, privacy: .public) \(commodity, privacy: .public) \(amount, privacy: .public) rejected \(String(describing: rejection), privacy: .public)"
            )
        }
    }

    /// Logs a change of boost status, with the battery's charge (SKY-126).
    func recordBoost(_ status: BoostStatus, charge: Double, tickCount: UInt64) {
        let status = String(describing: status)
        Self.log.notice(
            "boost status=\(status, privacy: .public) battery=\(charge, privacy: .public) tick=\(tickCount, privacy: .public)"
        )
    }

    /// Logs one applied `--debug-shields` key (SKY-120): `debug shields regenerate rejected coolingDown
    /// tick=… hull=… shields=… armour=… internal=… cargo=… battery=…`. Called after the counted stretch, like `recordOrder`.
    func recordDebugShields(_ line: DebugShieldLogLine) {
        let action = String(describing: line.action)
        let outcome = line.rejection.map { "rejected \($0)" } ?? "applied"
        Self.log.notice(
            "debug shields \(action, privacy: .public) \(outcome, privacy: .public) tick=\(line.tickCount, privacy: .public) hull=\(line.hull, privacy: .public) shields=\(line.shields, privacy: .public) armour=\(line.armour, privacy: .public) internal=\(line.internalDamage, privacy: .public) cargo=\(line.cargo, privacy: .public) battery=\(line.charge, privacy: .public)"
        )
    }

    /// Logs one applied `--debug-gun` key (SKY-60): `debug gun firing=true accepted=true shots=0
    /// battery=… tick=…`. Called after the counted stretch, like `recordOrder`.
    func recordDebugGun(_ line: DebugGunLogLine) {
        Self.log.notice(
            "debug gun firing=\(line.isFiring, privacy: .public) accepted=\(line.accepted, privacy: .public) shots=\(line.shots, privacy: .public) battery=\(line.charge, privacy: .public) tick=\(line.tickCount, privacy: .public)"
        )
    }

    /// Logs one shot that hit a ship (SKY-60): `projectile hit ship=2 damage=10 absorbed=10
    /// armour=0 penetrated=false tick=…`. Called after the counted stretch.
    func recordHit(_ hit: ProjectileHit) {
        Self.log.notice(
            "projectile hit ship=\(hit.target.rawValue, privacy: .public) damage=\(hit.damage, privacy: .public) absorbed=\(hit.absorbedByShields, privacy: .public) armour=\(hit.outcome.absorbedByArmour, privacy: .public) penetrated=\(hit.outcome.penetrated, privacy: .public) tick=\(hit.tick, privacy: .public)"
        )
    }

    #else

    // Release: every member is an empty inlinable no-op, so the optimiser leaves nothing behind for
    // SC-004a's symbol inspection to find.
    init(budgetSeconds: Double) {}
    @inline(__always) mutating func recordPresented(frameSeconds: Double, tickCount: UInt64) {}
    @inline(__always) mutating func recordSkipped() {}
    @inline(__always) mutating func recordFrameAllocations(app: UInt64, graphics: UInt64, appliedEvent: Bool) {}
    @inline(__always) mutating func markAllocationCounter(ready: Bool) {}
    @inline(__always) mutating func updateBudget(seconds: Double) {}
    @inline(__always) mutating func summary() {}

    #endif
}
