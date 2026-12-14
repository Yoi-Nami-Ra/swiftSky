import Testing

@testable import SwiftSkyPlatform
@testable import SwiftSkySimulation

/// The snapshot's contract (025 FR-001–FR-003, contracts C1–C3; 027 S1–S3, quickstart check 3's
/// data half): exact equality per field, and the build from the frame's final state — the docked
/// flag, the docked body's name and kind. A pure value, so these tests need no GPU and no running
/// app (SC-005).
@Suite("Screen snapshot")
struct ScreenSnapshotTests {
    /// The bundled-shape system: a planet fixed at the origin with a docking radius, and a
    /// station fixed beside it — the docked screen's two body kinds (024, 026 FR-002).
    private func system() -> StarSystem {
        let planet = StarSystemBody(
            id: "cradle",
            name: "Cradle",
            kind: .planet,
            size: 4,
            placement: .fixed(Vector2(x: 0, y: 0)),
            dockingRadius: 10
        )
        let station = StarSystemBody(
            id: "port",
            name: "Port",
            kind: .station,
            size: 2,
            placement: .fixed(Vector2(x: 30, y: 0)),
            dockingRadius: 8
        )
        return StarSystem(id: "sys", name: "S", bodies: [planet, station])
    }

    /// A state docked at the system's body `index`, at rest like a real docking leaves it (026
    /// FR-007).
    private func dockedState(bodyIndex: Int) -> SimulationState {
        var state = SimulationState(tickCount: 9, ship: Ship(), screenOpen: false)
        let body = system().bodies[bodyIndex]
        state.docked = DockTarget(
            bodyIndex: bodyIndex,
            centre: Vector2(x: 0, y: 0),
            dockingRadius: body.dockingRadius ?? 1
        )
        return state
    }

    // MARK: - Exact equality, field by field (C1, C3, FR-003)

    @Test("Equal fields are equal")
    func equalFields() {
        let a = ScreenSnapshot(isDocked: true, dockedBodyName: "Cradle", dockedBodyKind: .planet)
        let b = ScreenSnapshot(isDocked: true, dockedBodyName: "Cradle", dockedBodyKind: .planet)
        #expect(a == b)
    }

    @Test("A difference in any one field is unequal — no tolerances (FR-003)")
    func perFieldDifferences() {
        let base = ScreenSnapshot(isDocked: true, dockedBodyName: "Cradle", dockedBodyKind: .planet)
        #expect(base != ScreenSnapshot(isDocked: false, dockedBodyName: "Cradle", dockedBodyKind: .planet))
        #expect(base != ScreenSnapshot(isDocked: true, dockedBodyName: "Port", dockedBodyKind: .planet))
        #expect(base != ScreenSnapshot(isDocked: true, dockedBodyName: "Cradle", dockedBodyKind: .station))
        // Absent data is part of equality too: nil never equals a value.
        #expect(base != ScreenSnapshot(isDocked: true, dockedBodyName: nil, dockedBodyKind: nil))
    }

    // MARK: - The build from the state (C2, FR-001; 027 S1, S2)

    @Test("A docked state naming a body carries the flag, the name and the kind (S1)")
    func dockedCarriesNameAndKind() {
        let snapshot = ScreenSnapshot(state: dockedState(bodyIndex: 0), system: system())
        #expect(snapshot.isDocked)
        #expect(snapshot.dockedBodyName == "Cradle")
        #expect(snapshot.dockedBodyKind == .planet)

        let stationSnapshot = ScreenSnapshot(state: dockedState(bodyIndex: 1), system: system())
        #expect(stationSnapshot.isDocked)
        #expect(stationSnapshot.dockedBodyName == "Port")
        #expect(stationSnapshot.dockedBodyKind == .station)
    }

    @Test("No docked state carries the flag false with no name and no kind (S2)")
    func undockedCarriesNoData() {
        let state = SimulationState(tickCount: 5, ship: Ship(), screenOpen: false)
        let snapshot = ScreenSnapshot(state: state, system: system())
        #expect(!snapshot.isDocked)
        #expect(snapshot.dockedBodyName == nil)
        #expect(snapshot.dockedBodyKind == nil)
    }

    @Test("A docked state with no system degrades to a nameless, kindless flag (FR-004's fallback)")
    func dockedWithoutSystem() {
        let snapshot = ScreenSnapshot(state: dockedState(bodyIndex: 0), system: nil)
        #expect(snapshot.isDocked)
        #expect(snapshot.dockedBodyName == nil)
        #expect(snapshot.dockedBodyKind == nil)
    }
}
