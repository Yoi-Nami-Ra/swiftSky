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

/// The docked screen's derivations (027 quickstart check 3, contracts/docked-screen.md C1, C4,
/// C14, contracts/snapshot-and-model.md M1–M2, FR-002, FR-004): the visibility rule, the title
/// format and fallback, and the per-field application — pure values, headless, no view, no loop,
/// no GPU (SC-004, SC-005; constitution II's exemption path only governs the visual half).
///
/// The visibility rule's view half is the host's single conditional
/// (`if screenModel.isDocked { DockedScreen(…) }`, T012) — one line, structural, covered by
/// quickstart check 7b's grep and check 8's device run. The headless half proven here is the
/// derivation's input: the flag the conditional reads is exactly the latest applied snapshot's,
/// under any sequence of applies including stale late arrivals (M1, FR-002) — true shows, false
/// does not, the latest snapshot decides.
@Suite("Docked screen")
@MainActor
struct DockedScreenTests {
    private func snapshot(docked: Bool, name: String?, kind: BodyKind?) -> ScreenSnapshot {
        ScreenSnapshot(isDocked: docked, dockedBodyName: name, dockedBodyKind: kind)
    }

    // MARK: - Visibility: the screen exists ⇔ the latest snapshot's docked flag (C1, M1, FR-002)

    @Test("False does not show, true does — and any sequence of applied snapshots tracks the latest")
    func visibleExactlyWhileTheLatestSnapshotSaysDocked() {
        let model = ScreenModel()
        // Undocked at launch: the host's conditional is false, the view does not exist.
        #expect(!model.isDocked)

        // Dock: the flag the conditional reads turns true — the layer appears.
        model.apply(snapshot(docked: true, name: "Cradle", kind: .station), sequence: 1)
        #expect(model.isDocked)

        // Undock: false again — the view is gone, no dismissal of its own involved.
        model.apply(snapshot(docked: false, name: nil, kind: nil), sequence: 2)
        #expect(!model.isDocked)

        // A late-arriving stale publish — a hop racing the close — cannot reopen the screen:
        // the visible state is the highest sequence's, not the last arrival's (M1, FR-002).
        model.apply(snapshot(docked: true, name: "Cradle", kind: .station), sequence: 1)
        #expect(!model.isDocked)

        // A later dock still lands: the rule is the state, and the sequence guard only orders.
        model.apply(snapshot(docked: true, name: "Port", kind: .planet), sequence: 3)
        #expect(model.isDocked)
    }

    // MARK: - The title derivation (C4, FR-004)

    @Test(
        "The title formats the snapshot's name, and falls back for the empty and the absent name",
        arguments: [
            ("Cradle", "Docked at Cradle"),
            ("Thistle", "Docked at Thistle"),
        ]
    )
    func titleFormatsTheName(name: String, expected: String) {
        #expect(DockedScreen.title(name: name) == expected)
    }

    @Test(
        "An empty or absent name falls back to the localized wording alone — never a blank title",
        arguments: [Optional(""), Optional(nil)]
    )
    func titleFallsBack(name: String?) {
        let title = DockedScreen.title(name: name)
        #expect(title == UserFacingText.dockedTitleFallback)
        #expect(title == "Docked")
        #expect(!title.isEmpty)
    }

    // MARK: - The title's accessibility label (C3, FR-010, US4/T021)

    @Test(
        "The accessibility label formats the snapshot's name, and falls back like the title",
        arguments: [
            ("Cradle", "Docked at Cradle"),
            ("Thistle", "Docked at Thistle"),
        ]
    )
    func titleAccessibilityLabelFormatsTheName(name: String, expected: String) {
        #expect(DockedScreen.titleAccessibilityLabel(name: name) == expected)
    }

    @Test(
        "An empty or absent name falls back to the localized wording alone — never a dangling format",
        arguments: [Optional(""), Optional(nil)]
    )
    func titleAccessibilityLabelFallsBack(name: String?) {
        let label = DockedScreen.titleAccessibilityLabel(name: name)
        #expect(label == UserFacingText.dockedTitleFallback)
        #expect(label == "Docked")
        #expect(!label.isEmpty)
    }

    // MARK: - Per-field application while the screen is open (M2)

    @Test("A data publish while open writes only its own field — the layer's existence is untouched")
    func dataPublishWritesOnlyItsField() {
        let model = ScreenModel()
        model.apply(snapshot(docked: true, name: "Cradle", kind: .station), sequence: 1)

        // A name-only change writes the name; the flag — the layer's only input — re-renders
        // nothing that reads it (M2).
        let flagChanged = ChangeFlag()
        withObservationTracking { _ = model.isDocked } onChange: { flagChanged.set() }
        model.apply(snapshot(docked: true, name: "Port", kind: .station), sequence: 2)
        #expect(model.dockedBodyName == "Port")
        #expect(!flagChanged.isSet)

        // A kind-only change writes the kind and nothing else.
        let nameChanged = ChangeFlag()
        withObservationTracking { _ = model.dockedBodyName } onChange: { nameChanged.set() }
        model.apply(snapshot(docked: true, name: "Port", kind: .planet), sequence: 3)
        #expect(model.dockedBodyKind == .planet)
        #expect(!nameChanged.isSet)

        // The close still carries all three together (S5): the flag flips, the data clears.
        model.apply(snapshot(docked: false, name: nil, kind: nil), sequence: 4)
        #expect(!model.isDocked)
        #expect(model.dockedBodyName == nil)
        #expect(model.dockedBodyKind == nil)
    }
}
