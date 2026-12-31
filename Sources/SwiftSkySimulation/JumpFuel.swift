// JumpFuel.swift — jump fuel, refuelling and the emergency jump home (SKY-116).

/// A ship's jump fuel tank. Only jumps use fuel; flying inside a system never does.
///
/// Whole units, so no rounding ever decides whether a jump is affordable.
public struct JumpFuel: Sendable, Equatable {
    /// The starting ship's tank and consumption, from her data (SKY-122): a full
    /// tank flies to the farthest shipped system and back.
    public static let defaultCapacity = StartingShip.lisiaLapa.fuelCapacity
    public static let defaultUnitsPerMapUnit = StartingShip.lisiaLapa.fuelUnitsPerMapUnit

    /// The launch ship: a full tank.
    public static let launch = JumpFuel()

    /// The most the tank holds.
    public let capacity: Int

    /// Fuel used per map unit between two systems' positions.
    public let unitsPerMapUnit: Double

    /// Fuel in the tank, `0...capacity`.
    public internal(set) var amount: Int

    /// A tank, full unless `amount` says otherwise. The amount is brought into `0...capacity`: a saved
    /// amount no longer fits a tank that has shrunk since.
    init(
        capacity: Int = defaultCapacity,
        unitsPerMapUnit: Double = defaultUnitsPerMapUnit,
        amount: Int = .max
    ) {
        self.capacity = max(0, capacity)
        self.unitsPerMapUnit = unitsPerMapUnit
        self.amount = min(self.capacity, max(0, amount))
    }

    public var isFull: Bool { amount == capacity }

    /// What a jump between two map positions costs: the distance times the consumption, rounded up.
    public func cost(from origin: Vector2, to destination: Vector2) -> Int {
        let dx = destination.x - origin.x
        let dy = destination.y - origin.y
        let cost = ((dx * dx + dy * dy).squareRoot() * unitsPerMapUnit).rounded(.up)
        return Int(exactly: cost) ?? .max
    }

    /// What a route costs: the sum of its jumps, each rounded up on its own, as they are charged.
    public func cost(of route: [Int], in galaxy: GalaxyMap) -> Int {
        zip(route, route.dropFirst()).reduce(0) { total, leg in
            let cost = cost(
                from: galaxy.systems[leg.0].mapPosition, to: galaxy.systems[leg.1].mapPosition
            )
            let (sum, overflow) = total.addingReportingOverflow(cost)
            return overflow ? .max : sum
        }
    }
}

/// The emergency jump's price (SKY-116): a ship that cannot reach home on its fuel is taken there for
/// credits.
public enum EmergencyJump {
    public static let price = 250

    /// Credits the price never touches, so a rescued player can still trade.
    public static let protectedCredits = 100

    /// What the jump costs a wallet: the price, or what the wallet holds above the protected credits
    /// when that is less, down to nothing. The jump is never refused for lack of credits.
    public static func fee(credits: Int) -> Int {
        min(price, max(0, credits - protectedCredits))
    }
}

/// Why refuelling was refused (SKY-116). A refusal changes nothing.
public enum RefuelRejection: Sendable, Equatable {
    case notDocked
    case tankFull
}

extension SimulationState {
    /// Fills the player's tank, free of charge, while docked at any body. Returns the rejection, or
    /// `nil` when the tank was filled.
    @discardableResult
    public mutating func refuel() -> RefuelRejection? {
        guard docked != nil else { return .notDocked }
        guard !playerShip.fuel.isFull else { return .tankFull }
        ships[playerShipSlot].fuel.amount = playerShip.fuel.capacity
        return nil
    }

    #if SWIFTSKY_INSTRUMENTATION
    /// `--debug-jump-fuel`: a new game's fuel, brought into the tank's range, and the ship just outside
    /// the jump radius, ready to jump.
    public mutating func setDebugJumpFuel(_ amount: Int) {
        ships[playerShipSlot].position = Vector2(x: Jump.jumpRadius + 100, y: 0)
        ships[playerShipSlot].fuel = JumpFuel(amount: amount)
    }
    #endif

    /// What a jump from the current system to the one at `destinationIndex` costs the player's ship, or
    /// `nil` for an index outside the map.
    public func jumpFuelCost(to destinationIndex: Int, galaxy: GalaxyMap) -> Int? {
        guard galaxy.systems.indices.contains(currentSystemIndex),
              galaxy.systems.indices.contains(destinationIndex)
        else { return nil }
        return playerShip.fuel.cost(
            from: galaxy.systems[currentSystemIndex].mapPosition,
            to: galaxy.systems[destinationIndex].mapPosition
        )
    }

    /// Why no emergency jump is on offer here, whatever the ship is doing: it is home, or its fuel covers
    /// the charted route home. `nil` when it is on offer. Allocates, so not for every frame.
    public func emergencyJumpUnavailable(galaxy: GalaxyMap) -> JumpRejection? {
        guard currentSystemIndex != GalaxyMap.homeIndex else { return .alreadyHome }
        let route = galaxy.chartedRoute(from: currentSystemIndex, to: GalaxyMap.homeIndex, chart: chart)
        if case .route = route,
           playerShip.fuel.cost(of: route.systems, in: galaxy) <= playerShip.fuel.amount {
            return .enoughFuelToReachHome
        }
        return nil
    }

    /// Orders an emergency jump to the home system (SKY-116): straight there, whatever the lanes and the
    /// chart say, for `EmergencyJump.fee(credits:)` and no fuel. It is flown like any other jump, so the
    /// ship must be outside the jump radius, and it is charged when the jump commits.
    ///
    /// - Returns: the rejection, which changes nothing, or `nil` when the jump was accepted.
    @discardableResult
    public mutating func setEmergencyJumpOrder(galaxy: GalaxyMap, reduceMotion: Bool) -> JumpRejection? {
        if jump != nil { return .alreadyJumping }
        if let unavailable = emergencyJumpUnavailable(galaxy: galaxy) { return unavailable }
        if docked != nil { return .docked }
        guard Jump.isOutsideJumpRadius(playerShip.position) else { return .insideJumpRadius }
        beginJump(
            to: GalaxyMap.homeIndex, galaxy: galaxy, reduceMotion: reduceMotion,
            isIllegal: false, isEmergency: true, fuelCost: 0
        )
        // A route starts from the system the ship is leaving (SKY-56).
        route = nil
        return nil
    }
}
