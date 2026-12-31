// CombatTarget.swift — selecting a combat target (SKY-61): the player's tap or click, already
// converted to a world point by the platform layer, is hit-tested here against the active ships.
// A ship hit wins over a move or dock order (the platform layer asks here first); no ship hit
// answers `nil` and the caller gives its usual order, so manoeuvring never loses the target.
//
// The gestures, one rule for iOS taps and macOS clicks alike:
// - tap another ship: it becomes the target, firing stops until ordered;
// - tap the target again: the fire order — the gun starts, or stops if it was firing;
// - tap the player's own ship: the target clears and firing stops.
// The gun itself is SKY-60's forward-firing gun: it shoots along the heading, so firing at the
// target means facing it. The target is not saved (like the shots, SKY-60): a loaded game has
// none, and a target that is removed or destroyed clears itself.

/// What a tap on a ship did (SKY-61). A tap on no ship is not one of these: it is the caller's
/// move or dock order instead.
public enum CombatTapOutcome: Sendable, Equatable {
    /// Another ship is now the target.
    case selected(ShipID)
    /// The target was tapped again and the gun now fires at it.
    case firingStarted(ShipID)
    /// The target was tapped again and the gun has stopped.
    case firingStopped(ShipID)
    /// The player's own ship was tapped: no target, no firing. Carries the target that was
    /// cleared.
    case cleared(ShipID)
}

extension SimulationState {
    /// A finger's worth of tolerance around a ship's hit circle, in view points: the platform
    /// layer turns it into world units through the drawn frame's zoom (SKY-45), so the tolerance
    /// on screen stays the same at every zoom while the hit circle itself zooms with the ship.
    public static let combatTapTolerance: Double = 10

    /// How close to a ship's centre a tap must land to hit it at the standard zoom, in world
    /// units: the ship's own hit circle (`Ship.hitRadius`, 20) plus `combatTapTolerance`, so a
    /// tap on the drawn ship's edge still selects it. Inclusive, like the dock zone (026).
    public static let combatTapRadius: Double = Ship.hitRadius + combatTapTolerance

    /// The selected target ship, or `nil` with no selection, or when the selected ship is gone
    /// or destroyed — the renderer draws the ring and bars from this, so a dead target shows
    /// nothing even before the next tick clears the selection itself.
    public var combatTarget: Ship? {
        guard let combatTargetID, let ship = ship(withID: combatTargetID),
            !ship.health.isDestroyed
        else { return nil }
        return ship
    }

    /// Applies a tap at a world point to the combat selection (SKY-61), or answers `nil`,
    /// changing nothing, when no ship is under the point — the caller then gives its move or
    /// dock order, and the selection (and firing) survive the manoeuvre.
    ///
    /// The nearest ship within `radius` world units wins (`combatTapRadius` unless the caller
    /// scaled the tolerance by the camera's zoom); ties go to the earlier slot, as the dock
    /// hit-test's ties go to the earlier body (026). Destroyed ships are not selectable. A
    /// non-finite point hits nothing. Selecting a new target stops the gun: firing is ordered
    /// per target, by tapping it again. That second tap is refused as a fire order while docked
    /// or jump-transitioning — `setFiring`'s own rule — and answers `firingStopped`, which is
    /// the gun's state either way.
    ///
    /// Allocation-free: a bounded scan of the ship table's slots, like `slot(of:)`.
    @discardableResult
    public mutating func tapCombatTarget(
        at point: Vector2, radius: Double = SimulationState.combatTapRadius
    ) -> CombatTapOutcome? {
        guard point.x.isFinite, point.y.isFinite, radius.isFinite, radius > 0 else { return nil }
        var bestSlot: Int?
        var bestDistanceSquared = radius * radius
        var slot = 0
        while slot < ShipTable.capacity {
            if ships.id(inSlot: slot) != nil, !ships[slot].health.isDestroyed {
                let dx = ships[slot].position.x - point.x
                let dy = ships[slot].position.y - point.y
                let distanceSquared = dx * dx + dy * dy
                // Strictly nearer replaces, so the first of equals keeps the tap; the radius
                // itself is inclusive through the initial bound.
                if distanceSquared < bestDistanceSquared
                    || (bestSlot == nil && distanceSquared == bestDistanceSquared)
                {
                    bestSlot = slot
                    bestDistanceSquared = distanceSquared
                }
            }
            slot += 1
        }
        guard let bestSlot, let hitID = ships.id(inSlot: bestSlot) else { return nil }

        if hitID == playerShipID {
            // With no target to clear the tap is no combat tap at all: the caller's move order
            // to the ship's own position stands, as before SKY-61.
            guard let cleared = combatTargetID else { return nil }
            clearCombatTarget()
            return .cleared(cleared)
        }
        if hitID == combatTargetID {
            let firing = !playerShip.gun.isFiring
            _ = setFiring(firing)
            return playerShip.gun.isFiring ? .firingStarted(hitID) : .firingStopped(hitID)
        }
        combatTargetID = hitID
        setFiring(false)
        return .selected(hitID)
    }

    /// Drops the selection and stops the gun (SKY-61): the player's own ship tapped, the target
    /// removed or destroyed, another ship becoming the player's, or arrival in another system
    /// after a jump, where the target ship was left behind.
    mutating func clearCombatTarget() {
        combatTargetID = nil
        setFiring(false)
    }

    /// Clears a selection whose ship is gone or destroyed, stopping the gun with it. Run at
    /// every tick boundary before the gun fires, so a target killed by the last shot is not
    /// fired on again.
    mutating func clearDeadCombatTarget() {
        guard combatTargetID != nil, combatTarget == nil else { return }
        clearCombatTarget()
    }
}
