@testable import SwiftSkySimulation

/// A state's exact bits, for "bit-for-bit" assertions (004 SC-001, SC-004, research R8), planned path
/// included since 010, so every whole-state comparison covers the path too, the screen state
/// since 025 (contract C17): 0 closed, 1 open — still the last element, where 025's suite reads
/// it — the pause flag since 033, right after the tick count, and the docking state since 026 (contracts/docking.md C12) just before it: the docked
/// target's bits, or a single 0 when the ship is flying — and the market's fields since 028
/// (contracts/trade.md) before both flags: the wallet, the receipt's whole value and the
/// market-open flag, so whole-state comparisons cover the undock clear of the flag too. The route, the map's selection and
/// its open flag (SKY-56) follow the booster flag.
///
/// `==` on `Double` is not enough: it treats `+0` and `−0` as equal and `NaN` as unequal to itself, so
/// it would pass two states whose bits differ and fail two whose bits are identical. Test-only code,
/// so the array is fine.
func bits(_ state: SimulationState) -> [UInt64] {
    [state.tickCount, state.paused ? 1 : 0] + bits(state.playerShip) + bits(state.playerShip.health)
        + armourBits(state.playerShip) + [state.random.seed, state.random.drawCount]
        + bits(state.playerShip.energy) + bits(state.playerShip.gun) + bits(state.projectiles)
        + bits(state.autopilot) + bits(state.plannedPath)
        + [state.booster.isOn ? 1 : 0]
        + bits(state.route) + bits(state.mapPlot) + [state.mapOpen ? 1 : 0]
        + bits(state.docked)
        + [UInt64(bitPattern: Int64(state.credits)), state.marketOpen ? 1 : 0]
        + bits(state.tradeReceipt) + [state.screenOpen ? 1 : 0]
}

/// The route's exact bits (SKY-56): a presence flag, the progress and flags, then every jump.
func bits(_ route: JumpRoute?) -> [UInt64] {
    guard let route else { return [0] }
    var result: [UInt64] = [
        1, UInt64(route.nextIndex), UInt64(route.jumps.count),
        route.reduceMotion ? 1 : 0, route.isUnderway ? 1 : 0,
        route.stopReason == nil ? 0 : (route.stopReason == .insufficientFuel ? 1 : 2),
    ]
    for jump in route.jumps {
        result += [UInt64(jump.leg.from), UInt64(jump.leg.to), jump.heading.bitPattern, UInt64(jump.fuelCost)]
        result += [jump.leg.isLegal ? 1 : 0]
    }
    return result
}

/// The map's selection (SKY-56): a presence flag, the destination, what was found and its route.
func bits(_ plot: MapPlot?) -> [UInt64] {
    guard let plot else { return [0] }
    let destination = UInt64(bitPattern: Int64(plot.destination))
    return switch plot.result {
    case .route(let route): [1, destination, 1] + bits(route)
    case .alreadyHere: [1, destination, 2]
    case .unreachable(let rejection):
        [1, destination, rejection == .invalidIndex ? 3 : rejection == .destinationNotCharted ? 4 : 5]
    }
}

/// A trade receipt's exact bits (028, contracts/trade.md C1): the sequence, a direction code
/// (1 buy, 2 sell), the commodity index and amount, the acceptance flag, then a rejection code —
/// 0 for none, 1…7 in `TradeRejection`'s case order. The whole value, so whole-state
/// comparisons cover the receipt the market's publishes carry.
func bits(_ receipt: TradeReceipt) -> [UInt64] {
    let directionCode: UInt64 = receipt.direction == .buy ? 1 : 2
    let rejectionCode: UInt64 = switch receipt.rejection {
    case nil: 0
    case .notDockedAtStation: 1
    case .negativeAmount: 2
    case .unknownCommodity: 3
    case .amountOverflow: 4
    case .notEnoughHoldSpace: 5
    case .notEnoughCredits: 6
    case .notEnoughCargoHeld: 7
    }
    return [
        receipt.seq,
        directionCode,
        UInt64(bitPattern: Int64(receipt.commodityIndex)),
        UInt64(bitPattern: Int64(receipt.amount)),
        receipt.accepted ? 1 : 0,
        rejectionCode,
    ]
}

/// A dock target's exact bits (026, contracts/docking.md C1, C12): a presence flag, then the body
/// index and the centre and radius bits — the whole value, so bit-for-bit comparisons cover the
/// order's target and the docked state's record alike.
func bits(_ target: DockTarget?) -> [UInt64] {
    guard let target else { return [0] }
    return [
        1,
        UInt64(bitPattern: Int64(target.bodyIndex)),
        target.centre.x.bitPattern,
        target.centre.y.bitPattern,
        target.dockingRadius.bitPattern,
    ]
}

/// The autopilot's exact bits (006): the two tolerances, an order-present flag and the destination
/// (zeros when there is no order), then a phase code — 0 for none, 1…5 for aligning…arrived — and
/// the order's dock target's bits (026 C12): a plain move order and a dock order to the same
/// destination differ here, and every determinism comparison covers the target.
func bits(_ autopilot: Autopilot) -> [UInt64] {
    let destination = autopilot.order?.destination
    let phaseCode: UInt64 = switch autopilot.phase {
    case nil: 0
    case .aligning: 1
    case .burning: 2
    case .flipping: 3
    case .braking: 4
    case .arrived: 5
    }
    return [
        autopilot.tolerances.position.bitPattern,
        autopilot.tolerances.speed.bitPattern,
        destination == nil ? 0 : 1,
        destination?.x.bitPattern ?? 0,
        destination?.y.bitPattern ?? 0,
        phaseCode,
    ] + bits(autopilot.order?.dockTarget)
}

/// The planned path's exact bits (010): the count, the three tick numbers (start, spacing, end), the
/// arrival flag as 0 or 1, then the x and y bits of points `0..<count`. Slots past `count` are not part
/// of the path, so they are left out, as `PlannedPath.==` leaves them out.
func bits(_ path: PlannedPath) -> [UInt64] {
    var result: [UInt64] = [
        UInt64(path.count), path.startTick, UInt64(path.spacing), path.endTick, path.reachesArrival ? 1 : 0,
    ]
    for index in 0..<path.count {
        result += [path[index].x.bitPattern, path[index].y.bitPattern]
    }
    return result
}

/// The ship's exact bits: position, velocity, heading, angular velocity, the three limits.
func bits(_ ship: Ship) -> [UInt64] {
    [
        ship.position.x, ship.position.y,
        ship.velocity.x, ship.velocity.y,
        ship.heading, ship.angularVelocity,
        ship.limits.maxThrustAcceleration, ship.limits.maxAngularSpeed, ship.limits.maxAngularAcceleration,
    ].map(\.bitPattern)
}

/// Hull and shields' exact bits (SKY-59). Apart from the ship's: 020's recorded flight fingerprints
/// hash `bits(ship)`, which is motion only.
func bits(_ health: ShipHealth) -> [UInt64] {
    [health.maxHull, health.maxShields, health.hull, health.shields].map(\.bitPattern)
        + [
            health.rechargeDelayRemaining, health.shieldsOfflineRemaining, health.resetWaitRemaining,
            health.cooldownRemaining, ShieldClass.allCases.firstIndex(of: health.shieldClass) ?? -1,
        ].map { UInt64(bitPattern: Int64($0)) }
}

/// The armour and the damage behind it (SKY-121).
func armourBits(_ ship: Ship) -> [UInt64] {
    ([ship.armour.full, ship.armour.current] + ShipComponent.allCases.map { ship.internalDamage[$0] })
        .map(\.bitPattern)
}

/// Generator and battery's exact bits (SKY-119), apart from the ship's for the same reason.
func bits(_ energy: ShipEnergy) -> [UInt64] {
    [energy.capacity, energy.outputPerSecond, energy.charge].map(\.bitPattern)
}

/// The gun's trigger and time to the next shot (SKY-60). The weapon is fixed data.
func bits(_ gun: Gun) -> [UInt64] {
    [gun.isFiring ? 1 : 0, UInt64(gun.cooldownRemaining)]
}

/// The shots in flight and the number of hits (SKY-60).
func bits(_ pool: ProjectilePool) -> [UInt64] {
    var result = [UInt64(pool.count), pool.hitCount]
    for index in 0..<pool.count {
        let shot = pool[index]
        result += [shot.shooter.rawValue, UInt64(shot.ticksRemaining)]
        result += [shot.position.x, shot.position.y, shot.velocity.x, shot.velocity.y, shot.damage].map(\.bitPattern)
    }
    return result
}
