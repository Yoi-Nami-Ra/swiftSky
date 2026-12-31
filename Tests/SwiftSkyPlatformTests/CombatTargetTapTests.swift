import SwiftSkyRendering
import SwiftSkySimulation
import Testing

@testable import SwiftSkyPlatform

/// A tap on a ship is a combat tap, not an order (SKY-61): it selects the ship instead of
/// ordering a move to the point, and instead of a dock order when the ship sits inside a
/// dockable body's zone. A tap on empty space still orders, and keeps the target.
@Suite("Combat target tap")
struct CombatTargetTapTests {
    private let surface = RenderSurface(widthPixels: 800, heightPixels: 600, backingScale: 1)

    /// The player at the origin and another ship 100 units to the right: view point (500, 300)
    /// on the 400×300 pt surface through a camera centred on the origin.
    private func state() -> (SimulationState, ShipID) {
        var state = SimulationState()
        guard case .success(let id) = state.insertShip(
            Ship(position: Vector2(x: 100, y: 0), velocity: .zero, heading: 0, angularVelocity: 0)
        ) else { fatalError("target ship was not inserted") }
        return (state, id)
    }

    private func tap(
        _ x: Double, _ y: Double, _ state: inout SimulationState,
        system: StarSystem? = nil, zoom: Double = 1
    ) -> MoveOrderOutcome {
        MoveOrderRequest(viewPoint: Vector2(x: x, y: y)).apply(
            to: &state, camera: Camera(surface: surface, centre: .zero, zoom: zoom), system: system
        )
    }

    @Test("A tap on a ship selects it over a move order to the same point")
    func shipOverMove() {
        var (state, id) = state()
        #expect(tap(500, 300, &state) == .combatTarget(.selected(id)))
        #expect(state.combatTargetID == id)
        #expect(state.autopilot.order == nil)
    }

    @Test("A tap on a ship inside a dock zone selects it over a dock order")
    func shipOverDock() throws {
        // The shipped launch system: the station Cradle at (400, 0), docking radius 100.
        // The other ship sits at its centre, so view point (800, 300) is both the ship and
        // the middle of the dock zone.
        let system = try StarSystemList.load().systems[0]
        var state = SimulationState()
        guard case .success(let id) = state.insertShip(
            Ship(position: Vector2(x: 400, y: 0), velocity: .zero, heading: 0, angularVelocity: 0)
        ) else { fatalError("target ship was not inserted") }
        #expect(tap(800, 300, &state, system: system) == .combatTarget(.selected(id)))
        #expect(state.autopilot.order == nil)
    }

    @Test("A tap on empty space orders a move and keeps the target")
    func emptySpaceOrders() {
        var (state, id) = state()
        _ = tap(500, 300, &state)
        let outcome = tap(400, 100, &state)
        #expect(outcome == .ordered(destination: Vector2(x: 0, y: 200), dockTarget: nil))
        #expect(state.combatTargetID == id)
    }

    @Test("Tapping the selected ship again orders fire through the same tap")
    func secondTapFires() {
        var (state, id) = state()
        _ = tap(500, 300, &state)
        #expect(tap(500, 300, &state) == .combatTarget(.firingStarted(id)))
        #expect(state.playerShip.gun.isFiring)
        #expect(state.autopilot.order == nil)
    }

    @Test("Zoomed out, the finger tolerance covers more world units")
    func zoomedOutTolerance() {
        // At zoom 0.5 the ship at world (100, 0) sits at view (450, 300) and its hit circle
        // is 10 pt across the radius; a tap 18 pt right of its centre is outside the circle
        // but inside the 10 pt tolerance, so it still selects instead of ordering a move.
        var (state, id) = state()
        #expect(tap(468, 300, &state, zoom: 0.5) == .combatTarget(.selected(id)))
        #expect(state.autopilot.order == nil)
    }

    @Test("Zoomed in, the same screen distance past the ship is a move order")
    func zoomedInTolerance() {
        // At zoom 2 the ship sits at view (600, 300) with a 40 pt hit radius; a tap 55 pt
        // right of its centre is past the circle plus the 10 pt tolerance.
        var (state, _) = state()
        let outcome = tap(655, 300, &state, zoom: 2)
        #expect(outcome == .ordered(destination: Vector2(x: 127.5, y: 0), dockTarget: nil))
        #expect(state.combatTargetID == nil)
    }
}
