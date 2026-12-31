import Testing

@testable import SwiftSkySimulation

/// Ships are reached by a persistent `ShipID` through the active table (030, SKY-99):
/// identity and storage only — the player's ship flies exactly as before, and stored
/// ships are not simulated yet (SKY-63).
@Suite("Ship table")
struct ShipTableTests {
    /// The ID an insert minted, or `nil` on rejection — the tests read IDs, not results.
    private func insertedID(_ result: Result<ShipID, ShipInsertRejection>) -> ShipID? {
        switch result {
        case .success(let id): id
        case .failure: nil
        }
    }

    @Test("The launch state holds one ship, selected as the player's, next ID after it")
    func launchState() {
        let state = SimulationState()
        #expect(state.ships.count == 1)
        #expect(state.playerShipID == ShipID(rawValue: 1))
        #expect(state.nextShipID == ShipID(rawValue: 2))
        #expect(state.ship(withID: state.playerShipID) == state.playerShip)
        #expect(state.playerShip == Ship())
    }

    @Test("Insert mints sequential unique IDs and lookup returns the ship, cargo included")
    func insertAndLookup() {
        var state = SimulationState()
        var laden = Ship(
            position: Vector2(x: 120, y: -40), velocity: .zero, heading: 0.5, angularVelocity: 0)
        _ = laden.hold.add(7, of: 2, size: 1)
        let first = insertedID(state.insertShip(laden))
        let second = insertedID(state.insertShip(Ship()))
        #expect(first == ShipID(rawValue: 2))
        #expect(second == ShipID(rawValue: 3))
        #expect(first != second)
        #expect(state.nextShipID == ShipID(rawValue: 4))
        #expect(state.ships.count == 3)
        #expect(state.ship(withID: first!) == laden)
        #expect(state.ship(withID: first!)?.hold.amount(of: 2) == 7)
        #expect(state.ships.ship(withID: second!) == Ship())
    }

    @Test("A missing ID looks up as nil and removes as notFound, changing nothing")
    func missingID() {
        var state = SimulationState()
        let missing = ShipID(rawValue: 999)
        #expect(state.ship(withID: missing) == nil)
        let before = state
        #expect(state.removeShip(missing) == .notFound)
        #expect(state == before)
        #expect(state.selectPlayerShip(missing) == false)
        #expect(state == before)
    }

    @Test("Removal frees the slot but never the ID: the next insert mints a fresh one")
    func removalNeverReusesID() {
        var state = SimulationState()
        let removed = insertedID(state.insertShip(Ship()))!
        #expect(state.removeShip(removed) == nil)
        #expect(state.ship(withID: removed) == nil)
        #expect(state.ships.count == 1)
        let replacement = insertedID(state.insertShip(Ship()))!
        #expect(replacement != removed)
        #expect(replacement.rawValue > removed.rawValue)
        #expect(state.ship(withID: replacement) == Ship())
    }

    @Test("A full table rejects by name, consumes no ID, and accepts again after a removal")
    func fullTable() {
        var state = SimulationState()
        var last: ShipID?
        for _ in 1..<ShipTable.capacity {
            last = insertedID(state.insertShip(Ship()))
            #expect(last != nil)
        }
        #expect(state.ships.count == ShipTable.capacity)
        let nextBefore = state.nextShipID
        #expect(state.insertShip(Ship()) == .failure(.full))
        #expect(state.ships.count == ShipTable.capacity)
        #expect(state.nextShipID == nextBefore)
        #expect(state.removeShip(last!) == nil)
        #expect(insertedID(state.insertShip(Ship())) == nextBefore)
        #expect(state.ships.count == ShipTable.capacity)
    }

    @Test("The reserved maximum ID is never minted")
    func idExhausted() {
        var state = SimulationState()
        state.nextShipID = ShipID(rawValue: UInt64.max)
        #expect(state.insertShip(Ship()) == .failure(.idExhausted))
        #expect(state.ships.count == 1)
    }

    @Test("The player's ship cannot be removed until another active ship is selected")
    func playerShipProtection() {
        var state = SimulationState()
        let launchID = state.playerShipID
        #expect(state.removeShip(launchID) == .playerShip)
        #expect(state.ship(withID: launchID) == state.playerShip)

        let other = insertedID(state.insertShip(Ship(
            position: Vector2(x: 500, y: 0), velocity: .zero, heading: 0, angularVelocity: 0)))!
        #expect(state.selectPlayerShip(other) == true)
        #expect(state.playerShipID == other)
        #expect(state.playerShip.position == Vector2(x: 500, y: 0))
        #expect(state.ship(withID: state.playerShipID) == state.playerShip)
        #expect(state.removeShip(other) == .playerShip)
        #expect(state.removeShip(launchID) == nil)
        #expect(state.ship(withID: launchID) == nil)
        #expect(state.ships.count == 1)
    }

    @Test("Selecting another ship clears the move order and planned path made for the old one")
    func selectionClearsOrder() {
        var state = SimulationState()
        let other = insertedID(state.insertShip(Ship()))!
        #expect(state.setOrder(to: Vector2(x: 300, y: -150)) == true)
        #expect(state.selectPlayerShip(other) == true)
        #expect(state.autopilot.order == nil)
        #expect(state.autopilot.phase == nil)
        #expect(state.plannedPath == .empty)
        let flown = Simulation.advance(state, ticks: 60)
        #expect(flown.playerShip.position == .zero)
    }

    @Test("Selecting the current player ship keeps its order")
    func reselectionKeepsOrder() {
        var state = SimulationState()
        #expect(state.setOrder(to: Vector2(x: 300, y: -150)) == true)
        let before = state
        #expect(state.selectPlayerShip(state.playerShipID) == true)
        #expect(state == before)
    }

    @Test("Selecting another ship while docked is refused, changing nothing")
    func selectionRefusedWhileDocked() {
        var state = SimulationState()
        let other = insertedID(state.insertShip(Ship()))!
        state.docked = DockTarget(bodyIndex: 3, centre: Vector2(x: 400, y: 0), dockingRadius: 100)
        let before = state
        #expect(state.selectPlayerShip(other) == false)
        #expect(state == before)
        state.undock()
        #expect(state.selectPlayerShip(other) == true)
    }

    @Test("Selecting another ship while jumping is refused, changing nothing")
    func selectionRefusedWhileJumping() throws {
        let galaxy = try GalaxyMap.load()
        var state = SimulationState()
        let other = insertedID(state.insertShip(Ship()))!
        state.playerShip.position = Vector2(x: Jump.jumpRadius + 100, y: 0)
        #expect(state.setJumpOrder(to: 1, galaxy: galaxy, reduceMotion: false) == nil)
        let before = state
        #expect(state.selectPlayerShip(other) == false)
        #expect(state == before)
    }

    @Test("Writing playerShip writes through to the table entry playerShipID names")
    func playerShipWriteThrough() {
        var state = SimulationState()
        #expect(state.playerShip.hold.add(5, of: 0, size: 1) == nil)
        state.playerShip.position = Vector2(x: 10, y: 20)
        let stored = state.ship(withID: state.playerShipID)
        #expect(stored?.hold.amount(of: 0) == 5)
        #expect(stored?.position == Vector2(x: 10, y: 20))
    }

    @Test("An extra stored ship changes no player bit and drifts itself (SKY-63)")
    func extraShipLeavesPlayerAlone() {
        var plain = SimulationState()
        var withExtra = SimulationState()
        let extra = insertedID(withExtra.insertShip(Ship(
            position: Vector2(x: -300, y: 90), velocity: Vector2(x: 5, y: 5),
            heading: 1, angularVelocity: 0)))!
        _ = plain.setOrder(to: Vector2(x: 300, y: -150))
        _ = withExtra.setOrder(to: Vector2(x: 300, y: -150))
        let a = Simulation.advance(plain, ticks: 240)
        let b = Simulation.advance(withExtra, ticks: 240)
        #expect(bits(a) == bits(b))
        #expect(a.playerShip == b.playerShip)
        // Stepped like every ship since SKY-63: 240 ticks at (5, 5) units per second
        // is four seconds of drift, (20, 20) from where it was stored.
        let drifted = b.ship(withID: extra)?.position
        #expect(abs((drifted?.x ?? 0) - -280) < 1e-9)
        #expect(abs((drifted?.y ?? 0) - 110) < 1e-9)
        #expect(b.ship(withID: extra)?.health == .launch)
    }

    @Test("Advancing in place keeps the ship storage, so it allocates none, once no copy shares it (SKY-127)")
    func advancingInPlaceKeepsTheStorage() {
        func storage(_ state: SimulationState) -> UnsafePointer<ShipTable.Entry>? {
            state.ships.entries.withUnsafeBufferPointer { $0.baseAddress }
        }
        var state = SimulationState()
        state.setOrder(to: Vector2(x: 300, y: 200))
        let saved = state
        #expect(storage(state) == storage(saved))

        state.unshareStorage()
        let own = storage(state)
        #expect(own != storage(saved))
        #expect(state == saved)

        var pose = ShipPose(state.playerShip)
        Simulation.advance(&state, ticks: 3, previousPose: &pose)
        Simulation.advance(&state, ticks: 2, input: ControlInput(thrust: 1, turn: 0.5), previousPose: &pose)
        #expect(storage(state) == own)

        var copied = Simulation.advance(saved, ticks: 3)
        copied = Simulation.advance(copied, ticks: 2, input: ControlInput(thrust: 1, turn: 0.5))
        #expect(bits(state) == bits(copied))
        #expect(saved.tickCount == 0)
    }
}
