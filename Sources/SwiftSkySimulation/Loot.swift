// Loot.swift — destruction and loot (SKY-64): a ship at zero hull is removed and
// drops canisters that drift with Newtonian motion until the player flies over
// them, they expire, or the field evicts the oldest to stay within its bound.
// The explosion effect itself is SKY-87; this file is the logic under it.
//
// Proposals this ticket settles until balance work replaces them: a destroyed
// hostile drops 150 credits, any other ship 50, plus every surviving cargo
// item (cargo destroyed through armour penetration, SKY-121, is already gone
// from the hold and so does not drop); canisters cannot be targeted or
// destroyed — shots pass through them, as they are not ships; the field holds
// at most `LootField.capacity` canisters and a canister expires after
// `LootField.lifetimeTicks`. Player destruction drops nothing: the run ends
// and the platform layer restores the docked checkpoint (032 US2), so debt,
// story, hidden-coordinate and AI-unlock progress made since then is lost with
// everything else — nothing is saved separately to survive it.

/// One drifting canister: credits, or whole items of one commodity.
public struct LootCanister: Sendable, Equatable {
    public internal(set) var position: Vector2
    /// Newtonian drift: the destroyed ship's velocity, unchanged until expiry
    /// or pickup. There is no drag in this world (004 FR-009).
    public let velocity: Vector2
    /// The commodity slot the items belong to, or `nil` for a credits canister.
    public let commodityIndex: Int?
    /// Credits, or items of the commodity.
    public let amount: Int
    /// Cargo units per item (SKY-129/130); 0 for credits, which take no hold.
    public let size: Int
    public internal(set) var ticksRemaining: Int

    public var isCredits: Bool { commodityIndex == nil }
}

/// The canisters drifting in the current system, in their own fixed-capacity
/// storage: `ShipTable` holds ships only. One array buffer like the projectile
/// pool's, so a copy of the state stays small and no tick allocates.
public struct LootField: Sendable, Equatable {
    /// The most canisters at once. A drop past the bound evicts the oldest
    /// canister, so the newest wreck's loot is never the part that is lost.
    public static let capacity = 64

    /// How long a canister drifts before it expires: three minutes.
    public static let lifetimeTicks = 3 * 60 * FixedTimestep.tickRate

    /// How close the player's centre must come to pick a canister up: the
    /// ship's hit circle plus the canister's own reach.
    public static let pickupRadius: Double = Ship.hitRadius + 8

    /// Credits a destroyed hostile drops (proposal, see the file header).
    public static let hostileCredits = 150

    /// Credits any other destroyed ship drops (proposal, see the file header).
    public static let shipCredits = 50

    /// Always `capacity` long, and `nil` from `count` on, so equality is exact.
    private var canisters: [LootCanister?] = Array(repeating: nil, count: capacity)

    /// How many canisters are drifting, oldest first.
    public private(set) var count = 0

    init() {}

    /// The canister at `index`, which must be in `0..<count`.
    public subscript(index: Int) -> LootCanister { canisters[index]! }

    /// Adds a canister, evicting the oldest when the field is full.
    mutating func add(_ canister: LootCanister) {
        if count == Self.capacity { remove(at: 0) }
        canisters[count] = canister
        count += 1
    }

    /// Removes the canister at `index`, closing the gap in order.
    mutating func remove(at index: Int) {
        var slot = index
        while slot < count - 1 {
            canisters[slot] = canisters[slot + 1]
            slot += 1
        }
        count -= 1
        canisters[count] = nil
    }

    /// Puts `canister` back at `index`: how a tick writes a moved canister.
    mutating func keep(_ canister: LootCanister, at index: Int) {
        canisters[index] = canister
    }

    /// Drops every canister: their positions belong to a system the player has
    /// left, like the shots'.
    mutating func clear() {
        while count > 0 {
            count -= 1
            canisters[count] = nil
        }
    }

    /// Makes the buffer this field's own.
    mutating func unshare() {
        canisters.withUnsafeMutableBufferPointer { _ in }
    }
}

extension SimulationState {
    /// One tick of the loot field, run by `finishTick()` before destruction is
    /// processed, so a fresh drop drifts a full tick before it can be picked
    /// up or age: canisters move, expire, and are picked up by the player
    /// flying over them. Pickup is atomic — a cargo canister that does not
    /// fit the hold whole stays in space, nothing partially taken — and a
    /// docked or destroyed player picks up nothing.
    mutating func tickLoot() {
        guard loot.count > 0 else { return }
        let player = playerShip
        let canCollect = docked == nil && !player.health.isDestroyed
        let playerStep = player.velocity * FixedTimestep.tickDuration
        let playerStart = player.position - playerStep
        var index = 0
        while index < loot.count {
            var canister = loot[index]
            canister.ticksRemaining -= 1
            guard canister.ticksRemaining > 0 else {
                loot.remove(at: index)
                continue
            }
            let step = canister.velocity * FixedTimestep.tickDuration
            if canCollect,
               Self.contact(
                   from: canister.position - playerStart,
                   moving: step - playerStep,
                   radius: LootField.pickupRadius
               ) != nil,
               collect(canister) {
                loot.remove(at: index)
                continue
            }
            canister.position += step
            loot.keep(canister, at: index)
            index += 1
        }
    }

    /// Takes a canister into the wallet or the hold, whole or not at all.
    /// Returns whether it was taken; a refusal changes nothing.
    private mutating func collect(_ canister: LootCanister) -> Bool {
        guard let commodityIndex = canister.commodityIndex else {
            let (total, overflow) = credits.addingReportingOverflow(canister.amount)
            guard !overflow else { return false }
            credits = total
            return true
        }
        return ships[playerShipSlot].hold.add(
            canister.amount, of: commodityIndex, size: canister.size
        ) == nil
    }

    /// Destruction at zero hull (SKY-64), run by `finishTick()` after the
    /// shots have moved: every destroyed ship but the player's drops its loot
    /// and leaves the table, so its ID is never reused and a selected target
    /// clears with it (SKY-61). The player's destruction ends the run instead:
    /// the order, path, booster and gun stop, `playerDestroyed` is set, and
    /// the platform layer restores the docked checkpoint — nothing here saves
    /// the destroyed ship over it.
    mutating func processDestruction() {
        var slot = 0
        while slot < ShipTable.capacity {
            defer { slot += 1 }
            guard let id = ships.id(inSlot: slot),
                  ships[slot].health.isDestroyed
            else { continue }
            if slot == playerShipSlot {
                guard !playerDestroyed else { continue }
                playerDestroyed = true
                autopilot.clearOrder()
                plannedPath = .empty
                booster = .off
                ships[slot].gun.isFiring = false
                clearCombatTarget()
            } else {
                dropLoot(from: ships[slot])
                removeShip(id)
            }
        }
    }

    /// What a destroyed ship leaves behind: one credits canister and one
    /// canister per commodity still in its hold — surviving cargo only, since
    /// penetration damage (SKY-121) already removed what it destroyed. The
    /// canisters inherit the ship's velocity and are spread across its
    /// heading so they do not stack on one point.
    private mutating func dropLoot(from ship: Ship) {
        // Across the heading, for the spread; no trigonometry needed beyond
        // the heading's own direction.
        let across = Vector2(x: -ship.velocity.y, y: ship.velocity.x)
        let speed = (across.x * across.x + across.y * across.y).squareRoot()
        let side = speed > 0 ? across * (1 / speed) : Vector2(x: 0, y: 1)
        var spread = 0
        loot.add(LootCanister(
            position: ship.position,
            velocity: ship.velocity,
            commodityIndex: nil,
            amount: ship.hostile != nil ? LootField.hostileCredits : LootField.shipCredits,
            size: 0,
            ticksRemaining: LootField.lifetimeTicks
        ))
        spread += 1
        var index = 0
        while index < CargoHold.maxCommodities {
            let amount = ship.hold.amount(of: index)
            if amount > 0 {
                loot.add(LootCanister(
                    position: ship.position + side * (Double(spread) * 12),
                    velocity: ship.velocity,
                    commodityIndex: index,
                    amount: amount,
                    size: ship.hold.size(of: index),
                    ticksRemaining: LootField.lifetimeTicks
                ))
                spread += 1
            }
            index += 1
        }
    }

    /// Returns to the docked checkpoint after the player's destruction (032
    /// US2): everything comes from the checkpoint — credits, hold, chart and,
    /// as their tickets add them, debt, story progress, hidden-coordinate
    /// progress and AI unlock state — and progress since then is lost. The
    /// platform layer reads the checkpoint and calls this; it also writes the
    /// restored state to the resume slot, never the destroyed one.
    public mutating func restoreCheckpoint(_ checkpoint: SimulationState) {
        self = checkpoint
    }
}
