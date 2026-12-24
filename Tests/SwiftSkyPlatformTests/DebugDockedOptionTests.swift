#if SWIFTSKY_INSTRUMENTATION
import Testing

@testable import SwiftSkyPlatform
@testable import SwiftSkySimulation

/// `--debug-docked` / `--debug-docked-quiet` (025 FR-012, contracts C30–C31; 027 FR-011,
/// contracts/intents-and-verification.md D1–D3, quickstart check 6; the `DebugWorldGridOptionTests`
/// precedent). The parsing half: each argument is independent of the other and of the existing
/// debug arguments when mixed; the strings are exact, because a typo'd argument would silently
/// launch the game without the screen and void check 8.
///
/// The start-docked half (D1): `--debug-docked` docks the simulation at the dockable body
/// **nearest the ship's launch position**. The launch position is the fresh simulation state's
/// ship position — pinned here as the origin — and the placement walk is
/// `Docking.nearestDockTarget(to:in:)`, the exact call the instrumented `FrameLoop` convenience
/// initialiser makes with that position (T007's wiring). The crafted systems below prove the
/// placement rule the argument's effect rides on: the planet at the origin wins, a nearer station
/// wins, and a system with no dockable body docks nothing — the ship starts flying, the same safe
/// degradation `setOrder(to:system:)` gives.
///
/// The rest of the wiring is structural, not unit-testable headlessly: `GameSurfaceView` carries
/// the option to `Setup.debugStartDocked` and the loop's `startDocked:` inside
/// `#if SWIFTSKY_INSTRUMENTATION` (D3 — quickstart check 7d's grep), and the loop itself needs a
/// renderer and a layer (quickstart checks 8–9 cover it on device). The quiet half is 025's
/// tested machinery: the suppressed channel never publishes (`ScreenChannelTests`), and the
/// model is created docked to match (`ScreenModelTests`, D2).
@Suite("DebugDockedOption")
struct DebugDockedOptionTests {
    @Test(
        "docked and quiet are true only with their own arguments, independent of each other and of the other debug arguments",
        arguments: [
            ([String](), false, false),
            (["--debug-docked"], true, false),
            (["--debug-docked-quiet"], false, true),
            (["--debug-docked", "--debug-docked-quiet"], true, true),
            (["--no-ship", "--debug-docked"], true, false),
            (["--no-debug-overlay", "--debug-docked-quiet"], false, true),
            (["--debug-ship-spin", "--no-interpolation"], false, false),
            (["--debug-ship-spin", "--no-interpolation", "--debug-docked"], true, false),
            (["--no-debug-cargo", "--debug-docked-quiet"], false, true),
            (["--debug-world-grid"], false, false),
            (["--debug-main-stall"], false, false),
            (["--debug-text"], false, false),
            (["--no-bodies"], false, false),
        ]
    )
    func launchArguments(arguments: [String], docked: Bool, quiet: Bool) {
        let option = DebugDockedOption(arguments: ["swiftSky"] + arguments)
        #expect(option.docked == docked)
        #expect(option.quiet == quiet)
    }

    @Test("The argument strings are exactly --debug-docked and --debug-docked-quiet")
    func argumentStrings() {
        #expect(DebugDockedOption.dockedArgument == "--debug-docked")
        #expect(DebugDockedOption.quietArgument == "--debug-docked-quiet")
    }

    // MARK: - The start-docked placement (D1)

    @Test("The launch position the nearest-dockable walk measures from is the origin")
    func launchPositionIsTheOrigin() {
        #expect(SimulationState().playerShip.position == Vector2(x: 0, y: 0))
    }

    @Test("A crafted system with the planet at the origin docks there")
    func docksAtThePlanetAtTheOrigin() {
        let target = Docking.nearestDockTarget(to: SimulationState().playerShip.position, in: planetAtOrigin)
        #expect(target == DockTarget(bodyIndex: 1, centre: Vector2(x: 0, y: 0), dockingRadius: 150))
    }

    @Test("A crafted system with a station nearer than the planet docks at the station")
    func docksAtTheNearerStation() {
        let target = Docking.nearestDockTarget(to: SimulationState().playerShip.position, in: stationNearer)
        #expect(target == DockTarget(bodyIndex: 2, centre: Vector2(x: 150, y: 0), dockingRadius: 100))
    }

    @Test("A system with no dockable body docks nothing — the ship starts flying")
    func noDockableBodyStartsFlying() {
        #expect(Docking.nearestDockTarget(to: SimulationState().playerShip.position, in: undockable) == nil)
    }

    // MARK: - The crafted systems

    /// A star (never dockable, 026 FR-002) beside a dockable planet fixed at the origin — where
    /// the ship launches — with a docking radius honouring 026's loader rule
    /// (≥ `max(Docking.minimumRadius, size·√2/2)`), so the crafted body is as honest as a loaded
    /// one.
    private let planetAtOrigin = StarSystem(id: "origin", name: "Origin", bodies: [
        StarSystemBody(
            id: "star",
            name: "Ember",
            kind: .star,
            size: 600,
            placement: .fixed(Vector2(x: -3000, y: 0))
        ),
        StarSystemBody(
            id: "planet",
            name: "Thistle",
            kind: .planet,
            size: 200,
            placement: .fixed(Vector2(x: 0, y: 0)),
            dockingRadius: 150
        ),
    ])

    /// A planet far out and a station nearer the origin: the nearest dockable body wins
    /// regardless of kind (D1 names the placement, not the kind).
    private let stationNearer = StarSystem(id: "nearer", name: "Nearer", bodies: [
        StarSystemBody(
            id: "star",
            name: "Ember",
            kind: .star,
            size: 600,
            placement: .fixed(Vector2(x: -3000, y: 0))
        ),
        StarSystemBody(
            id: "planet",
            name: "Marrow",
            kind: .planet,
            size: 150,
            placement: .fixed(Vector2(x: 400, y: 0)),
            dockingRadius: 110
        ),
        StarSystemBody(
            id: "station",
            name: "Cradle",
            kind: .station,
            size: 60,
            placement: .fixed(Vector2(x: 150, y: 0)),
            dockingRadius: 100
        ),
    ])

    /// A star and a fixed planet carrying no docking radius — no dockable body at all: the
    /// radius's absence is the not-dockable flag (026 FR-002).
    private let undockable = StarSystem(id: "empty", name: "Empty", bodies: [
        StarSystemBody(
            id: "star",
            name: "Ember",
            kind: .star,
            size: 600,
            placement: .fixed(Vector2(x: 0, y: 0))
        ),
        StarSystemBody(
            id: "planet",
            name: "Thistle",
            kind: .planet,
            size: 200,
            placement: .fixed(Vector2(x: 300, y: 0))
        ),
    ])
}
#endif
