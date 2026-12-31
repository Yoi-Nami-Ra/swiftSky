// HostileAI.swift — the lone raider (SKY-63): one hostile NPC archetype as a deterministic
// state machine in the simulation layer, and the stepping of every ship that is not the
// player's. The hostile flies through the same Newtonian motion (`Ship.step`), autopilot,
// energy, shield-class and armour models as the player; there is no separate NPC physics or
// damage path. Travel (patrol, approach, flee) is autopilot orders; in attack the pilot
// steers directly, as the player manoeuvres while firing (SKY-61), because an autopilot
// order to a stand-off point brakes facing away from the target it should shoot at.
//
// Decisions this ticket settles: a docked player is neither targeted nor attacked and the
// hostile returns to patrol (SKY-96 may override per station area later); a fleeing hostile
// burns away and leaves the active table beyond `despawnRange` — it does not jump; the
// hostile is not saved, so a loaded game has none (the save holds the player's ship only).
// Detection, losing the target and the tuning values are the named constants below,
// placeholders until balance work replaces them.

#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

/// What a hostile pilot is doing (SKY-63). Transitions are explicit and tick-deterministic:
/// the same seed and inputs replay bit-identically, as the pilot reads only the state.
public enum HostileState: Sendable, Equatable {
    /// Flying a square around its patrol centre, watching for the player.
    case patrol
    /// The player is within detection range: closing to firing distance.
    case approach
    /// At firing distance: holding it and firing while the heading bears on the player.
    case attack
    /// Hurt past the flee condition: burning away, never to re-engage.
    case flee
}

/// A hostile ship's pilot: its state, its own autopilot for travel orders, and the patrol
/// it returns to. Held on the ship (`Ship.hostile`); `nil` on every other ship, the
/// player's included. A plain value, so a copy of the state flies the same fight.
public struct HostilePilot: Sendable, Equatable {
    /// How close the player must come for a patrolling hostile to notice, in world units.
    public static let detectionRange: Double = 1_200

    /// How far the player must get for an approaching hostile to give up and patrol again.
    /// Beyond `detectionRange`, so the boundary does not flicker.
    public static let loseRange: Double = 1_600

    /// The distance an attacking hostile holds from the player, in world units: inside the
    /// light cannon's 900-unit reach, outside a comfortable tap (SKY-61).
    public static let firingDistance: Double = 450

    /// How far beyond `firingDistance` the player must get before an attacking hostile
    /// goes back to approaching, as a multiple of `firingDistance`.
    public static let attackRangeFactor: Double = 1.5

    /// The patrol square's half-side: waypoints this far from the patrol centre.
    public static let patrolRadius: Double = 600

    /// How long one flee order is, in world units: longer than `despawnRange`, so a
    /// fleeing hostile keeps burning away until it leaves the table instead of
    /// stopping at rest inside the range and starting again.
    public static let fleeOrderDistance: Double = 4_000

    /// A fleeing hostile farther than this from the player leaves the active table: it has
    /// escaped. Its ID is never reused (030), like any removal.
    public static let despawnRange: Double = 3_000

    /// Flee needs the shields down and one of these: hull at or below this fraction of its
    /// maximum, armour at or below this fraction of its full points, or internal damage
    /// at or above this many points in total. Hull alone never triggers it.
    public static let fleeHullFraction: Double = 0.35
    public static let fleeArmourFraction: Double = 0.25
    public static let fleeInternalDamage: Double = 25

    /// How far a travel destination must move before the autopilot is re-ordered, so a
    /// moving player does not reset the autopilot's phase every tick.
    static let reorderDistance: Double = 60

    /// How closely the heading must bear on the player, in radians, for the gun to fire.
    static let firingAlignment: Double = 0.15

    /// The fastest radial closing or opening speed the attack steering asks for, in units
    /// per second, reached `firingDistance` away from the held distance.
    static let attackRadialSpeed: Double = 120

    /// The attack steering faces the acceleration it needs, instead of the player, once
    /// that acceleration passes this many units per second squared, and keeps facing it
    /// until it falls below `attackCorrectionEnd`. Two thresholds, so the heading does
    /// not flicker between correcting and aiming on one boundary. Both sit above the
    /// small acceleration that merely keeps up with a moving player, so the raider
    /// turns back to aim and fire instead of correcting for ever (20/5 left it almost
    /// never firing at a player on a gentle curve; measured headless over 90 s).
    static let attackCorrectionStart: Double = 40
    static let attackCorrectionEnd: Double = 25

    /// What the pilot is doing now. Changed only by the per-tick rule below.
    public internal(set) var state: HostileState = .patrol

    /// The pilot's autopilot, for patrol, approach and flee orders. Cleared in attack.
    var autopilot = Autopilot()

    /// The centre of the patrol square, fixed at spawn.
    let patrolCentre: Vector2

    /// Which patrol waypoint is next, 0..<4.
    var patrolWaypoint = 0

    /// The destination last ordered, so a destination that has barely moved is not
    /// re-ordered. `nil` when no travel order is being flown.
    var orderedDestination: Vector2?

    /// Whether the attack steering is facing its needed acceleration rather than the
    /// player. Held between the two correction thresholds; cleared outside attack.
    var attackCorrecting = false

    init(patrolCentre: Vector2) {
        self.patrolCentre = patrolCentre
    }

    /// Whether `ship` is hurt past the flee condition: shields down, and hull, armour or
    /// internal damage past its threshold. A ship whose shields still hold never flees,
    /// however low its hull.
    static func shouldFlee(_ ship: Ship) -> Bool {
        guard ship.health.shields <= 0 else { return false }
        return ship.health.hull <= fleeHullFraction * ship.health.maxHull
            || ship.armour.current <= fleeArmourFraction * ship.armour.full
            || ship.internalDamage.total >= fleeInternalDamage
    }

    /// Orders the autopilot to `destination`, unless it is already flying to somewhere
    /// within `reorderDistance` of it. A non-finite destination orders nothing.
    mutating func order(to destination: Vector2, for ship: Ship) {
        if let ordered = orderedDestination, autopilot.order != nil {
            let dx = destination.x - ordered.x
            let dy = destination.y - ordered.y
            if dx * dx + dy * dy <= Self.reorderDistance * Self.reorderDistance { return }
        }
        guard let order = MoveOrder(destination: destination) else { return }
        autopilot.setOrder(order, for: ship)
        orderedDestination = destination
    }
}

/// One ship that is not the player's, as the renderer draws it (SKY-63): identity, pose
/// and motion for the same between-ticks blend the player's ship gets, and whether it is
/// hostile, which chooses its sprite.
public struct OtherShip: Sendable, Equatable {
    public let id: ShipID
    public let position: Vector2
    public let velocity: Vector2
    public let heading: Double
    public let angularVelocity: Double
    public let isHostile: Bool
    public let isDestroyed: Bool
}

/// Every ship that is not the player's, in slot order, in one fixed-capacity value: the
/// renderer's per-frame read allocates nothing, however many ships are active.
public struct OtherShips: Sendable {
    /// At most `ShipTable.capacity - 1` other ships can be active.
    public private(set) var count = 0

    private var ships = InlineArray<31, OtherShip>(
        repeating: OtherShip(
            id: ShipID(rawValue: 0), position: .zero, velocity: .zero,
            heading: 0, angularVelocity: 0, isHostile: false, isDestroyed: false
        )
    )

    /// The other ship at `index`, which must be in `0..<count`.
    public subscript(index: Int) -> OtherShip { ships[index] }

    mutating func append(_ ship: OtherShip) {
        ships[count] = ship
        count += 1
    }
}

extension SimulationState {
    /// Spawns a hostile lone raider at `position`, patrolling around `patrolCentre` (the
    /// spawn point when omitted) and facing the player's ship. It is inserted through the
    /// ship table like any ship (030), so its ID is fresh and never reused, and it is not
    /// saved: a loaded game starts with no hostile. `position` must be finite.
    ///
    /// - Returns: the new ship's ID, or the insert rejection.
    @discardableResult
    public mutating func spawnHostile(
        at position: Vector2, patrolCentre: Vector2? = nil
    ) -> Result<ShipID, ShipInsertRejection> {
        let toPlayer = playerShip.position - position
        var ship = Ship(
            position: position, velocity: .zero,
            heading: atan2(toPlayer.y, toPlayer.x), angularVelocity: 0
        )
        ship.hostile = HostilePilot(patrolCentre: patrolCentre ?? position)
        return insertShip(ship)
    }

    /// What the hostile under `id` is doing, or `nil` when no active ship holds that ID
    /// or the ship is not hostile.
    public func hostileState(of id: ShipID) -> HostileState? {
        ship(withID: id)?.hostile?.state
    }

    /// Every active ship but the player's, in slot order (SKY-63).
    public var otherShips: OtherShips {
        var others = OtherShips()
        var slot = 0
        var unseen = ships.count
        while unseen > 0 {
            defer { slot += 1 }
            guard let id = ships.id(inSlot: slot) else { continue }
            unseen -= 1
            guard slot != playerShipSlot else { continue }
            let ship = ships[slot]
            others.append(OtherShip(
                id: id, position: ship.position, velocity: ship.velocity,
                heading: ship.heading, angularVelocity: ship.angularVelocity,
                isHostile: ship.hostile != nil, isDestroyed: ship.health.isDestroyed
            ))
        }
        return others
    }

    /// One tick of every ship that is not the player's, run by both `Simulation.advance`
    /// loops after the player's motion and before `finishTick()`, so a shot's swept test
    /// meets every ship where it moved this tick. A plain ship drifts under the neutral
    /// input; a hostile flies its pilot. A fleeing hostile beyond `despawnRange` from the
    /// player is then removed: it has escaped.
    mutating func stepOtherShips() {
        var slot = 0
        var unseen = ships.count
        while unseen > 0 {
            defer { slot += 1 }
            guard ships.id(inSlot: slot) != nil else { continue }
            unseen -= 1
            guard slot != playerShipSlot else { continue }
            stepOtherShip(slot: slot)
        }
        // Escaped hostiles leave through the same removal as any ship, so a selected
        // target clears with it (SKY-61) and its ID is never reused.
        slot = 0
        while slot < ShipTable.capacity {
            defer { slot += 1 }
            guard let id = ships.id(inSlot: slot), slot != playerShipSlot,
                  ships[slot].hostile?.state == .flee
            else { continue }
            let dx = ships[slot].position.x - playerShip.position.x
            let dy = ships[slot].position.y - playerShip.position.y
            if dx * dx + dy * dy > HostilePilot.despawnRange * HostilePilot.despawnRange {
                removeShip(id)
            }
        }
    }

    /// One tick of the ship in `slot`, which is not the player's.
    private mutating func stepOtherShip(slot: Int) {
        if ships[slot].health.isDestroyed {
            // A wreck: no pilot flies it and its gun stays silent, but it still drifts
            // and spins down under the same motion as any ship.
            ships[slot].gun.isFiring = false
            ships[slot].step(.neutral)
            return
        }
        guard var pilot = ships[slot].hostile else {
            // A plain ship drifts under the neutral input; its gun and systems tick in
            // `finishTick()` like every ship's.
            ships[slot].step(.neutral)
            return
        }
        let ship = ships[slot]
        let player = playerShip
        // A docked player is neither targeted nor attacked (SKY-95), and a destroyed one
        // is no target either; the hostile patrols until there is something to fight.
        let targetable = docked == nil && !player.health.isDestroyed
        let toPlayer = player.position - ship.position
        let distance = (toPlayer.x * toPlayer.x + toPlayer.y * toPlayer.y).squareRoot()

        if pilot.state != .flee, HostilePilot.shouldFlee(ship) {
            pilot.state = .flee
            pilot.orderedDestination = nil
        }
        switch pilot.state {
        case .patrol:
            if targetable, distance <= HostilePilot.detectionRange { pilot.state = .approach }
        case .approach:
            if !targetable || distance > HostilePilot.loseRange {
                pilot.state = .patrol
                pilot.orderedDestination = nil
            } else if distance <= HostilePilot.firingDistance {
                pilot.state = .attack
                pilot.autopilot.clearOrder()
                pilot.orderedDestination = nil
            }
        case .attack:
            if !targetable {
                pilot.state = .patrol
                pilot.orderedDestination = nil
            } else if distance > HostilePilot.firingDistance * HostilePilot.attackRangeFactor {
                pilot.state = .approach
                pilot.orderedDestination = nil
            }
        case .flee:
            break
        }

        if pilot.state != .attack { pilot.attackCorrecting = false }
        var firing = false
        let input: ControlInput
        switch pilot.state {
        case .patrol:
            if pilot.autopilot.phase == .arrived {
                pilot.patrolWaypoint = (pilot.patrolWaypoint + 1) % 4
                pilot.orderedDestination = nil
            }
            let angle = Double(pilot.patrolWaypoint) * .pi / 2
            pilot.order(
                to: pilot.patrolCentre + Vector2(
                    x: cos(angle) * HostilePilot.patrolRadius,
                    y: sin(angle) * HostilePilot.patrolRadius
                ),
                for: ship
            )
            input = pilot.autopilot.control(for: ship)
        case .approach:
            pilot.order(to: player.position, for: ship)
            input = pilot.autopilot.control(for: ship)
        case .flee:
            if pilot.orderedDestination == nil || pilot.autopilot.phase == .arrived {
                let away = distance > 0
                    ? Vector2(x: -toPlayer.x / distance, y: -toPlayer.y / distance)
                    : Vector2(x: cos(ship.heading), y: sin(ship.heading))
                pilot.orderedDestination = nil
                pilot.order(to: ship.position + away * HostilePilot.fleeOrderDistance, for: ship)
            }
            input = pilot.autopilot.control(for: ship)
        case .attack:
            input = Self.attackInput(
                ship: ship, player: player, toPlayer: toPlayer, distance: distance,
                correcting: &pilot.attackCorrecting
            )
            let bearing = atan2(toPlayer.y, toPlayer.x)
            let alignment = abs(Ship.wrapped(bearing - ship.heading))
            firing = alignment <= HostilePilot.firingAlignment
        }
        ships[slot].hostile = pilot
        ships[slot].gun.isFiring = firing
        ships[slot].step(input)
    }

    /// The attack steering: match the player's velocity, plus a radial part that holds
    /// `firingDistance`, and face the acceleration it needs — or the player, when no
    /// acceleration is needed, so the gun bears. Thrust is only the part of that
    /// acceleration along the heading, so a raider that should back away never burns
    /// towards the player while aiming at them. The same `ControlInput` the player
    /// flies with; the ship's own limits clamp it in `Ship.step`.
    private static func attackInput(
        ship: Ship, player: Ship, toPlayer: Vector2, distance: Double,
        correcting: inout Bool
    ) -> ControlInput {
        let toward = distance > 0
            ? Vector2(x: toPlayer.x / distance, y: toPlayer.y / distance)
            : Vector2(x: cos(ship.heading), y: sin(ship.heading))
        let radial = min(
            max((distance - HostilePilot.firingDistance) * 0.5, -HostilePilot.attackRadialSpeed),
            HostilePilot.attackRadialSpeed
        )
        let desiredVelocity = player.velocity + toward * radial
        var acceleration = (desiredVelocity - ship.velocity) * 0.8
        let magnitude = (acceleration.x * acceleration.x + acceleration.y * acceleration.y).squareRoot()
        let maxThrust = ship.limits.maxThrustAcceleration
        if magnitude > maxThrust, magnitude > 0 {
            acceleration = acceleration * (maxThrust / magnitude)
        }
        let needed = min(magnitude, maxThrust)
        if correcting {
            if needed < HostilePilot.attackCorrectionEnd { correcting = false }
        } else if needed > HostilePilot.attackCorrectionStart {
            correcting = true
        }
        let desiredHeading = correcting
            ? atan2(acceleration.y, acceleration.x)
            : atan2(toPlayer.y, toPlayer.x)
        let turnError = Ship.wrapped(desiredHeading - ship.heading)
        let forward = acceleration.x * cos(ship.heading)
            + acceleration.y * sin(ship.heading)
        let thrust = maxThrust > 0 ? max(0, forward) / maxThrust : 0
        return ControlInput(thrust: thrust, turn: min(max(turnError * 0.8, -1), 1))
    }
}
