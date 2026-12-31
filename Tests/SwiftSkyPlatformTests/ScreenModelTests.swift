import Observation
import Synchronization
import Testing

@testable import SwiftSkyPlatform
import SwiftSkySimulation

/// A settable flag an observation-tracking `onChange` closure (which is `@Sendable`) can flip.
private final class ChangeFlag: Sendable {
    private let value = Mutex(false)
    func set() { value.withLock { $0 = true } }
    var isSet: Bool { value.withLock { $0 } }
}

/// The model's contract (025 FR-005, FR-007, contracts C13–C16, quickstart check 3; 027 M1–M3):
/// per-field apply, the staleness guard and the initial state, `@MainActor` and headless — no
/// view, no loop, no GPU (SC-005). The properties are `private(set)`, so "no other writer exists"
/// (C16, M3) is enforced by the compiler; these tests assert everything visible through the
/// model's own API.
@Suite("Screen model")
@MainActor
struct ScreenModelTests {
    private func snapshot(docked: Bool, name: String?, kind: BodyKind?) -> ScreenSnapshot {
        ScreenSnapshot(isDocked: docked, dockedBodyName: name, dockedBodyKind: kind)
    }

    // MARK: - The initial state, and the quiet exception (C15)

    @Test("Created undocked, with no body data")
    func createdUndocked() {
        let model = ScreenModel()
        #expect(!model.isDocked)
        #expect(model.dockedBodyName == nil)
        #expect(model.dockedBodyKind == nil)
    }

    @Test("The quiet exception: initiallyDocked creates the model docked (D2)")
    func createdDockedInQuietMode() {
        let model = ScreenModel(initiallyDocked: true)
        #expect(model.isDocked)
        #expect(model.dockedBodyName == nil)
        #expect(model.dockedBodyKind == nil)
    }

    // MARK: - Order and staleness (C14, FR-005)

    @Test("A sequence not greater than the last applied changes nothing")
    func staleSequenceDropped() {
        let model = ScreenModel()
        let applied = snapshot(docked: true, name: "Cradle", kind: .planet)
        model.apply(applied, sequence: 5)
        let before = (model.isDocked, model.dockedBodyName, model.dockedBodyKind)
        // An equal sequence: dropped.
        model.apply(snapshot(docked: false, name: "Port", kind: .station), sequence: 5)
        #expect((model.isDocked, model.dockedBodyName, model.dockedBodyKind) == before)
        // A lower sequence: dropped.
        model.apply(snapshot(docked: false, name: "Port", kind: .station), sequence: 3)
        #expect((model.isDocked, model.dockedBodyName, model.dockedBodyKind) == before)
        // A sequence of 0 — the channel's pre-first-publish value — never applies either.
        model.apply(snapshot(docked: false, name: "Port", kind: .station), sequence: 0)
        #expect(model.dockedBodyName == "Cradle")
        // A greater sequence applies: the visible state is the highest sequence's.
        model.apply(snapshot(docked: false, name: nil, kind: nil), sequence: 6)
        #expect(!model.isDocked)
        #expect(model.dockedBodyName == nil)
        #expect(model.dockedBodyKind == nil)
    }

    @Test("A stale pause sequence is dropped, apart from the snapshots' sequence (033)")
    func stalePauseSequenceDropped() {
        let model = ScreenModel()
        #expect(!model.paused)
        model.apply(snapshot(docked: false, name: nil, kind: nil), sequence: 9)
        model.apply(paused: true, sequence: 2)
        #expect(model.paused)
        model.apply(paused: false, sequence: 2)
        model.apply(paused: false, sequence: 1)
        #expect(model.paused)
        model.apply(paused: false, sequence: 3)
        #expect(!model.paused)
    }

    @Test("A stale boost sequence is dropped (SKY-126)")
    func staleBoostSequenceDropped() {
        let model = ScreenModel()
        #expect(model.boost == .unavailable)
        model.apply(boost: .on, sequence: 2)
        model.apply(boost: .ready, sequence: 1)
        #expect(model.boost == .on)
        model.apply(boost: .depleted, sequence: 3)
        #expect(model.boost == .depleted)
    }

    @Test("A new loop replaces the pause flag the previous loop left in the model (033 R9)")
    func pauseAcrossLoopRestart() {
        let model = ScreenModel()
        var clock: UInt64 = 0
        func frame(_ publisher: inout PausePublisher, paused: Bool) {
            clock += 1
            if publisher.shouldPublish(paused) { model.apply(paused: paused, sequence: clock) }
        }
        var first = PausePublisher()
        for paused in [false, true, false, true] { frame(&first, paused: paused) }
        #expect(model.paused)
        // The reloaded game is not paused, and nothing has changed in the new loop yet.
        var second = PausePublisher()
        frame(&second, paused: false)
        #expect(!model.paused)
        frame(&second, paused: true)
        #expect(model.paused)
        // An unchanged flag is not published again.
        let repeated = second.shouldPublish(true)
        #expect(!repeated)
    }

    // MARK: - Per-field apply (C13, FR-007; 027 M1, M2)

    @Test("A newer snapshot writes only the fields that differ")
    func perFieldApply() {
        let model = ScreenModel()
        model.apply(snapshot(docked: true, name: "Cradle", kind: .planet), sequence: 1)
        #expect(model.isDocked)
        #expect(model.dockedBodyName == "Cradle")
        #expect(model.dockedBodyKind == .planet)
        // A name-only change leaves the flag and the kind untouched (M2).
        model.apply(snapshot(docked: true, name: "Port", kind: .planet), sequence: 2)
        #expect(model.dockedBodyName == "Port")
        #expect(model.isDocked)
        #expect(model.dockedBodyKind == .planet)
        // A flag-only change — the close — clears the data with it: one publish carries all
        // three (S5), and the undocked snapshot's fields are nil.
        model.apply(snapshot(docked: false, name: nil, kind: nil), sequence: 3)
        #expect(!model.isDocked)
        #expect(model.dockedBodyName == nil)
        #expect(model.dockedBodyKind == nil)
    }

    @Test("The map's fields land with the snapshot, and a stale one is dropped (SKY-56)")
    func mapFieldsFollowTheSequence() throws {
        let galaxy = try GalaxyMap.load()
        let model = ScreenModel(galaxy: galaxy)
        #expect(model.galaxy == galaxy && !model.mapOpen && model.mapPlot == nil)
        var state = SimulationState()
        state.chart.setState(.unknown, ofSystem: "quill")
        state.openMap(galaxy: galaxy)
        state.plotRoute(to: 3, galaxy: galaxy)
        model.apply(ScreenSnapshot(state: state, system: nil), sequence: 2)
        #expect(model.mapOpen)
        #expect(model.mapPlot == state.mapPlot)
        #expect(model.chart == state.chart)
        state.closeMap()
        let closed = ScreenSnapshot(state: state, system: nil)
        #expect(closed.mapPlot == nil && closed.chart == .newGame)
        model.apply(closed, sequence: 1)
        #expect(model.mapOpen)
        model.apply(closed, sequence: 3)
        #expect(!model.mapOpen && model.mapPlot == nil)
    }

    @Test("An equal snapshot writes nothing — no observable mutation fires (C13)")
    func equalSnapshotWritesNothing() {
        let model = ScreenModel()
        let applied = snapshot(docked: true, name: "Cradle", kind: .planet)
        model.apply(applied, sequence: 1)

        let anyChange = ChangeFlag()
        withObservationTracking {
            _ = model.isDocked
            _ = model.dockedBodyName
            _ = model.dockedBodyKind
        } onChange: {
            anyChange.set()
        }
        // The same snapshot at a newer sequence: the guard passes, the comparison writes nothing.
        model.apply(applied, sequence: 2)
        #expect(!anyChange.isSet)

        // A changed name fires the name's observers and nothing else's (M2).
        let nameChanged = ChangeFlag()
        withObservationTracking {
            _ = model.dockedBodyName
        } onChange: {
            nameChanged.set()
        }
        let flagChanged = ChangeFlag()
        withObservationTracking {
            _ = model.isDocked
        } onChange: {
            flagChanged.set()
        }
        model.apply(snapshot(docked: true, name: "Port", kind: .planet), sequence: 3)
        #expect(nameChanged.isSet)
        #expect(!flagChanged.isSet)
    }
}
