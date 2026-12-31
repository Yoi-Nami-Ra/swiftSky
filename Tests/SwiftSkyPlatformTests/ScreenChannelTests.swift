import Testing

@testable import SwiftSkyPlatform
import SwiftSkySimulation

/// The publish decision's contract, at its bounds (025 FR-003–FR-005, contracts C4–C9 and C31,
/// quickstart check 2): a pure value with the timestamp fed in, so these tests need no clock, no
/// GPU and no running app (SC-005). The 1.0 s cadence bound is tested at exactly 1.0 s and 0.99 s,
/// and the nil anchor (the first publish) at its boundary too.
@Suite("Screen channel")
struct ScreenChannelTests {
    /// The candidate's shape (027 S5): `open` is the docked flag; `speed` only differentiates the
    /// data field — the docked body's name, the role the verification screen's speed played before
    /// 027 — so a differing `speed` is a data-only change and an equal one an equal candidate
    /// (FR-003). A closed candidate carries no data (S2).
    private func snapshot(open: Bool, speed: Double) -> ScreenSnapshot {
        ScreenSnapshot(isDocked: open, dockedBodyName: open ? "body \(speed)" : nil, dockedBodyKind: open ? .planet : nil)
    }

    /// A channel with the screen open and the open snapshot published at `timestamp`, so the
    /// candidate that follows is a data-only change.
    private func openedChannel(at timestamp: Double?) -> ScreenChannel {
        var channel = ScreenChannel()
        _ = channel.decide(stateOpen: true, candidate: { self.snapshot(open: true, speed: 0) }, timestamp: timestamp)
        return channel
    }

    // MARK: - Closed screens are not watched (C5, FR-003)

    @Test("Both closed: nothing, from a nil lastPublished too — the launch case")
    func bothClosedIsSilent() {
        var channel = ScreenChannel()
        let result = channel.decide(stateOpen: false, candidate: { self.snapshot(open: false, speed: 42) }, timestamp: 0.5)
        #expect(result == nil)
        #expect(channel.lastPublished == nil)
        #expect(channel.sequence == 0)
    }

    @Test("A closed screen's data is never published, even after a publish exists")
    func closedDataIsNeverPublished() {
        var channel = openedChannel(at: 0)
        // The state closed: a prompt close publish (below), then both sides closed again.
        _ = channel.decide(stateOpen: false, candidate: { self.snapshot(open: false, speed: 0) }, timestamp: 0.01)
        #expect(channel.lastPublished?.isDocked == false)
        let sequenceBefore = channel.sequence
        var frames = 0
        while frames < 130 {
            _ = channel.decide(
                stateOpen: false,
                candidate: { self.snapshot(open: false, speed: Double(frames)) },
                timestamp: Double(frames)
            )
            frames += 1
        }
        #expect(channel.sequence == sequenceBefore)
        #expect(channel.lastPublished == snapshot(open: false, speed: 0))
    }

    // MARK: - Change-driven (C4, FR-003)

    @Test("An equal candidate is never published")
    func equalCandidateNeverPublishes() {
        var channel = openedChannel(at: 0)
        let sequenceBefore = channel.sequence
        let result = channel.decide(stateOpen: true, candidate: { self.snapshot(open: true, speed: 0) }, timestamp: 5)
        #expect(result == nil)
        #expect(channel.sequence == sequenceBefore)
    }

    // MARK: - Prompt open and close (C6, FR-005)

    @Test("An open-state change publishes now, ahead of the cadence and with no clock at all")
    func openStateChangePublishesPromptly() {
        var channel = ScreenChannel()
        // The launch edge case: the opening publishes on the first frame even with a nil timestamp.
        let opened = channel.decide(stateOpen: true, candidate: { self.snapshot(open: true, speed: 0) }, timestamp: nil)
        #expect(opened == snapshot(open: true, speed: 0))
        #expect(channel.sequence == 1)
        #expect(channel.lastDataPublishClock == nil)
        // The close publishes on the applying frame, 0.01 s later — ahead of the 1.0 s cadence.
        let closed = channel.decide(stateOpen: false, candidate: { self.snapshot(open: false, speed: 0) }, timestamp: 0.01)
        #expect(closed == snapshot(open: false, speed: 0))
        #expect(channel.sequence == 2)
        #expect(channel.lastDataPublishClock == 0.01)
    }

    @Test("An open-state change from a cadenced state publishes ahead of the cadence")
    func closePublishesAheadOfCadence() {
        var channel = openedChannel(at: 10)
        // A data change at 10.4 would wait; an open-state change at 10.4 does not.
        _ = channel.decide(stateOpen: true, candidate: { self.snapshot(open: true, speed: 9) }, timestamp: 10.4)
        #expect(channel.sequence == 1)
        let closed = channel.decide(stateOpen: false, candidate: { self.snapshot(open: false, speed: 9) }, timestamp: 10.4)
        #expect(closed != nil)
        #expect(channel.sequence == 2)
    }

    // MARK: - The data cadence, at its bounds (C7, FR-004)

    @Test("A data change publishes at exactly 1.0 s, waits at 0.99 s")
    func dataCadenceBounds() {
        var channel = openedChannel(at: 0)
        // 0.99 s: wait.
        var result = channel.decide(stateOpen: true, candidate: { self.snapshot(open: true, speed: 3) }, timestamp: 0.99)
        #expect(result == nil)
        #expect(channel.lastPublished == snapshot(open: true, speed: 0))
        // A frame with no timestamp cannot fire a cadence tick either.
        result = channel.decide(stateOpen: true, candidate: { self.snapshot(open: true, speed: 3) }, timestamp: nil)
        #expect(result == nil)
        // Exactly 1.0 s: publish.
        result = channel.decide(stateOpen: true, candidate: { self.snapshot(open: true, speed: 3) }, timestamp: 1.0)
        #expect(result == snapshot(open: true, speed: 3))
        #expect(channel.lastDataPublishClock == 1.0)
    }

    @Test("A data change from a nil anchor publishes — the first publish")
    func nilAnchorPublishes() {
        // The opening published on a frame that never read the clock, so the anchor is still nil.
        var channel = openedChannel(at: nil)
        #expect(channel.lastDataPublishClock == nil)
        let result = channel.decide(stateOpen: true, candidate: { self.snapshot(open: true, speed: 7) }, timestamp: 0.2)
        #expect(result == snapshot(open: true, speed: 7))
        #expect(channel.lastDataPublishClock == 0.2)
    }

    // MARK: - Cadence re-anchoring (C8)

    @Test("A prompt open publish re-anchors: a data change right after waits the full interval")
    func promptPublishReanchors() {
        var channel = openedChannel(at: 2.0)
        // 0.5 s after the open publish: wait.
        var result = channel.decide(stateOpen: true, candidate: { self.snapshot(open: true, speed: 5) }, timestamp: 2.5)
        #expect(result == nil)
        // Exactly 1.0 s after the open publish: publish — and that cadenced publish re-anchors too.
        result = channel.decide(stateOpen: true, candidate: { self.snapshot(open: true, speed: 5) }, timestamp: 3.0)
        #expect(result != nil)
        result = channel.decide(stateOpen: true, candidate: { self.snapshot(open: true, speed: 6) }, timestamp: 3.5)
        #expect(result == nil)
        result = channel.decide(stateOpen: true, candidate: { self.snapshot(open: true, speed: 6) }, timestamp: 4.0)
        #expect(result != nil)
    }

    // MARK: - The sequence (C9)

    @Test("sequence increments only on publishes")
    func sequenceIncrementsOnlyOnPublishes() {
        var channel = ScreenChannel()
        #expect(channel.sequence == 0)
        // Silent frames: both closed, then open and equal.
        _ = channel.decide(stateOpen: false, candidate: { self.snapshot(open: false, speed: 0) }, timestamp: 0)
        #expect(channel.sequence == 0)
        _ = channel.decide(stateOpen: true, candidate: { self.snapshot(open: true, speed: 0) }, timestamp: 1)
        #expect(channel.sequence == 1)
        _ = channel.decide(stateOpen: true, candidate: { self.snapshot(open: true, speed: 0) }, timestamp: 2)
        #expect(channel.sequence == 1)
        // A data change 0.9 s after the open publish: still waiting.
        _ = channel.decide(stateOpen: true, candidate: { self.snapshot(open: true, speed: 1) }, timestamp: 1.9)
        #expect(channel.sequence == 1)
        // At exactly 1.0 s after the publish: publish.
        _ = channel.decide(stateOpen: true, candidate: { self.snapshot(open: true, speed: 1) }, timestamp: 2.0)
        #expect(channel.sequence == 2)
    }

    // MARK: - The galaxy map (SKY-56 FR-005)

    @Test("The map's opening, selection and closing publish at once, ahead of the cadence")
    func mapPublishesPromptly() {
        var channel = ScreenChannel()
        func candidate(open: Bool, plot: MapPlot? = nil) -> ScreenSnapshot {
            ScreenSnapshot(
                isDocked: false, dockedBodyName: nil, dockedBodyKind: nil, mapOpen: open, mapPlot: plot
            )
        }
        let opened = channel.decide(stateOpen: true, candidate: { candidate(open: true) }, timestamp: 0)
        #expect(opened?.mapOpen == true)
        var state = SimulationState()
        state.openMap(galaxy: try! GalaxyMap.load())
        state.plotRoute(to: 0, galaxy: try! GalaxyMap.load())
        let plot = state.mapPlot
        #expect(plot != nil)
        let selected = channel.decide(stateOpen: true, candidate: { candidate(open: true, plot: plot) }, timestamp: 0.1)
        #expect(selected?.mapPlot == plot)
        let closed = channel.decide(stateOpen: false, candidate: { candidate(open: false) }, timestamp: 0.2)
        #expect(closed?.mapOpen == false)
        let silent = channel.decide(stateOpen: false, candidate: { candidate(open: false) }, timestamp: 9)
        #expect(silent == nil)
    }

    // MARK: - Suppressed: the quiet measurement mode (C31, FR-012)

    @Test("A suppressed channel never publishes, prompt or cadenced")
    func suppressedNeverPublishes() {
        var channel = ScreenChannel()
        channel.suppressed = true
        // An open-state change: nothing.
        var result = channel.decide(stateOpen: true, candidate: { self.snapshot(open: true, speed: 0) }, timestamp: 0)
        #expect(result == nil)
        #expect(channel.lastPublished == nil)
        // A data change far past the cadence: nothing.
        result = channel.decide(stateOpen: true, candidate: { self.snapshot(open: true, speed: 9) }, timestamp: 60)
        #expect(result == nil)
        #expect(channel.sequence == 0)
    }
}
