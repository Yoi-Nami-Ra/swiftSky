/// How a ship's shield generator restores the shields (SKY-120). The class belongs to the fitted generator
/// and never changes in flight; outfits (SKY-74) will swap generators.
public enum ShieldClass: String, Sendable, Equatable, CaseIterable {
    /// Recharges steadily once `ShipHealth.rechargeDelayTicks` pass without damage (SKY-59). The starting
    /// ship's class.
    case continuous
    /// Never restores partly drained shields. Full depletion starts a wait, then the shields come back
    /// full; a hit during the wait does not restart it.
    case reset
    /// Restores a fixed amount when asked, for battery energy, then cools down.
    case onDemand = "on-demand"

    // Placeholders until SKY-74 brings generators as data. Only `onDemandCost` draws energy.

    /// How long after undocking the shields come online, for every class: 2 s.
    public static let onlineDelayTicks = 2 * FixedTimestep.tickRate

    /// The reset class's wait from full depletion to full shields: 5 s.
    public static let resetWaitTicks = 5 * FixedTimestep.tickRate

    /// Shield points one on-demand regeneration restores, the energy it costs, and the time until the
    /// next one: 10 s.
    public static let onDemandAmount: Double = 50
    public static let onDemandCost: Double = 50
    public static let onDemandCooldownTicks = 10 * FixedTimestep.tickRate
}

/// Why an on-demand shield regeneration was refused (SKY-120). A refusal changes nothing.
public enum ShieldRegenerationRejection: Sendable, Equatable {
    /// The fitted generator is not of the on-demand class.
    case notOnDemand
    case docked
    /// The game is paused, and shields hold while it is (033).
    case paused
    case destroyed
    /// The shields are not online yet after undocking.
    case shieldsOffline
    case coolingDown
    case shieldsFull
    /// The battery refused the draw.
    case energy(EnergyRejection)
}

extension SimulationState {
    /// Regenerates the player's shields once, at the cost of battery energy (SKY-120). Works during a jump.
    ///
    /// - Returns: the rejection, or `nil` when the shields were regenerated.
    public mutating func regenerateShields() -> ShieldRegenerationRejection? {
        let health = playerShip.health
        if health.shieldClass != .onDemand { return .notOnDemand }
        if docked != nil { return .docked }
        if paused { return .paused }
        if health.isDestroyed { return .destroyed }
        if health.shieldsOfflineRemaining > 0 { return .shieldsOffline }
        if health.cooldownRemaining > 0 { return .coolingDown }
        if health.shields >= health.maxShields { return .shieldsFull }
        if let rejection = ships[playerShipSlot].energy.draw(ShieldClass.onDemandCost) {
            return .energy(rejection)
        }
        ships[playerShipSlot].health.regenerateOnDemand()
        return nil
    }
}
