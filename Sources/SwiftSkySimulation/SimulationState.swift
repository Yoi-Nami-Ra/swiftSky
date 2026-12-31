/// What the renderer should currently draw — the single typed hand-off across the layer boundary
/// (FR-012, FR-012a).
///
/// It holds the tick count, the active ships by `ShipID` (030, SKY-99 — the player's ship is
/// the one `playerShipID` names, flown exactly as the one ship of 004 FR-001 was) and its
/// autopilot — the current move order and
/// the autopilot's memory between ticks — so that a copy of the state, advanced on its own, flies
/// exactly the same path as the original (006 FR-003, FR-014), plus that order's planned path (010
/// FR-001), since 025 the screen state — whether a management screen is up (025 FR-008) — and since
/// 026 the docked state — the body the ship is moored at, or none (026 FR-007). It
/// carries no presentation concept — the quad's colour belongs to the rendering layer, not
/// here (FR-012b), and the tick count must never affect what is visible. The renderer draws the ship
/// from its position and heading (007 FR-001) and writes nothing back; it draws nothing from the order
/// or its path until SKY-30.
///
/// `screenOpen` (025) and `docked` (026) are two distinct facts that live beside each other by
/// design (026 contract C19): docking adds the gameplay fact and changes nothing in 025's code, and
/// 027's docked screen unifies them at its Leave intent — the drain applies `undock()`, the
/// operation both facts' clearing maps to, and `docked` is the open fact the channel publishes and
/// the screen reads (027 FR-005, research R5).
///
/// A value type, so handing it to the renderer is a copy. That is also what makes it safe to move
/// between isolation domains without any concurrency annotation (FR-012c, FR-012d, FR-030). With the
/// path's inline points it is about 4.4 KB. The ships and the projectiles are shared buffers, copied when
/// a copy is mutated (010 research R2, 030 research R2).
public struct SimulationState: Sendable, Equatable {
    /// Total fixed-timestep ticks advanced since launch. Monotonically non-decreasing (SC-020).
    public var tickCount: UInt64

    /// The active ships, by `ShipID` (030 FR-001). Written only by `insertShip`,
    /// `removeShip` and the player-slot mutations the transitions below make.
    public internal(set) var ships: ShipTable

    /// Which active ship is the player's (030 FR-001): the one motion, autopilot,
    /// jumping, docking and trade act on, and the one the renderer draws. Changed only
    /// by `selectPlayerShip`, and only to an active ship, so it always resolves.
    public internal(set) var playerShipID: ShipID

    /// The next unused `ShipID` (030 FR-001): advanced by every accepted insert, never
    /// by a rejected one, and never backwards — SKY-57 preserves it in the save so IDs
    /// are not reused across sessions either.
    public internal(set) var nextShipID: ShipID

    /// The slot `playerShipID` occupies in `ships`, cached so the tick path reaches the
    /// player's ship without a lookup (030 research R3). Derived state: kept in step by
    /// `selectPlayerShip`, the one transition that can change it — insert never moves a
    /// ship and the player's ship cannot be removed.
    var playerShipSlot: Int

    /// The player's ship (030 FR-006): a copy of the value in the player slot, written
    /// back whole on assignment — the cross-layer read and the tests' write path. The
    /// tick path mutates the slot in place instead (research R4).
    public var playerShip: Ship {
        get { ships[playerShipSlot] }
        set { ships[playerShipSlot] = newValue }
    }

    /// The shots in flight and the latest hits (SKY-60). Not saved.
    public internal(set) var projectiles: ProjectilePool

    /// The loot canisters drifting in the current system (SKY-64). Not saved,
    /// like the shots: a loaded game starts with none.
    public internal(set) var loot: LootField

    /// The latest ship explosions (SKY-64), for the renderer to draw. Not
    /// saved, like the hits.
    public internal(set) var explosions: ExplosionField

    /// Whether the player's ship has been destroyed (SKY-64): the run is over
    /// and the platform layer restores the docked checkpoint. Set only by the
    /// destruction transition in `Loot.swift`; not saved, and a loaded ship at
    /// zero hull sets it on its first tick.
    public internal(set) var playerDestroyed: Bool

    /// The selected combat target (SKY-61), by `ShipID`, or `nil`. Changed only by
    /// `tapCombatTarget(at:)` and the clears beside it (`CombatTarget.swift`); not saved, like
    /// the shots, so a loaded game starts with no target.
    public internal(set) var combatTargetID: ShipID?

    /// The one source of chance in the simulation (SKY-121). Saved.
    public internal(set) var random: SimulationRandom

    /// Gives this state its own ship and projectile storage if another copy shares it, which allocates.
    /// Whoever keeps a copy of a running state calls this outside the frame, so the next tick need not
    /// (SKY-127).
    public mutating func unshareStorage() {
        ships.unshare()
        projectiles.unshare()
        loot.unshare()
        explosions.unshare()
    }

    /// What the player's engines did on the last tick (031 FR-001, SKY-41), recorded
    /// by `Simulation.advance` for the renderer's flames. `.zero` at launch and after
    /// any no-order, docked or jump-transition tick; a zero-tick advance leaves it.
    public internal(set) var lastEngineActivity: EngineActivity

    /// The ship's pilot: the current move order, if any, and its phase (006 FR-003). No order at launch.
    public var autopilot: Autopilot

    /// The current order's planned path; empty until an order is accepted (010 FR-001). Written only by
    /// `setOrder(to:)`, and since SKY-126 when a boost starts or stops, which an advance can do.
    public internal(set) var plannedPath: PlannedPath

    /// The booster (SKY-126): turned on only by `toggleBoost()`, and off by it, by an empty battery and
    /// whenever the order ends. Not saved, so a loaded game is not boosting.
    public internal(set) var booster: Booster

    /// Whether a management screen is open — "docked or not" (025 FR-008). The screen state is a
    /// logic-layer fact: opened only as an initial condition (`init(tickCount:ship:screenOpen:)`,
    /// 025 C20), closed only by `closeScreen()`. Since 027's composed Leave the screen state the
    /// product reads *is* the docked state (026 Key Entities): the channel publishes `docked != nil`
    /// and the drain's leave applies `undock()`, so this field has no product reader — kept with its
    /// own transitions and the tests that pin them (025's recorded guarantee, 027 plan: reader-less).
    /// Never held in a frame-loop variable, a SwiftUI property or any second copy; the renderer never
    /// sees it, and the platform layer's only source is the published snapshot (025 C17).
    public var screenOpen: Bool

    /// Whether the game is paused (033 FR-001, SKY-94): while set, no advance runs a tick. Changed only
    /// by `togglePause()`, and not saved, so a loaded game is unpaused.
    public internal(set) var paused: Bool

    /// The plotted route, flown or not (SKY-56); `nil` when none is plotted.
    public internal(set) var route: JumpRoute?

    /// The open map's selection (SKY-56). Not saved.
    public internal(set) var mapPlot: MapPlot?

    /// Whether the galaxy map is open (SKY-56). Not saved.
    public internal(set) var mapOpen: Bool

    /// The body the ship is docked at, or `nil` when flying (026 FR-007, contracts/docking.md C19).
    ///
    /// The logic-layer fact of docking: set only by the docking transition in
    /// `Simulation.advance`'s loop, cleared only by `undock()` — which every way of giving an order
    /// calls first (FR-004), and which 027's Leave intent later maps to. `nil` at launch (the launch
    /// ship keeps flying, 004 FR-002). While non-`nil` the ship is at exact rest with no order, and
    /// no second copy of the fact exists anywhere — 025's snapshot publishes it (or its
    /// name-bearing projection) and 027's screen reads it, neither deciding it.
    public var docked: DockTarget?

    /// The player's wallet, in whole credits (028 spec FR-004, contracts/trade.md C1, research
    /// R1). 1,000 at launch; changed only by the trade transition, never negative (C2). A plain
    /// stored value on the state, not the ship — credits are the player's, and a wallet here
    /// changes no ship rule or lookup. The setter is module-internal — the transitions live in
    /// `Trade.swift`, beside the state they extend — so nothing in the state's *public* surface
    /// can write it (C2).
    public internal(set) var credits: Int

    /// Whether the market screen is up (028 spec FR-012, contracts/trade.md C11, research R5).
    /// `false` at launch. Opened only by `openMarket(markets:system:)` while docked at a station
    /// with a loaded table; closed by `closeMarket()` and by `undock()` — the screen state is a
    /// logic-layer fact, never a loop variable or SwiftUI property (025 FR-008's rule). The
    /// setter is module-internal, like the wallet's.
    public internal(set) var marketOpen: Bool

    /// The last applied trade (028 research R6, contracts/trade.md C1): its direction,
    /// commodity, amount, outcome and — on a rejection — the reason, with a `seq` that advances
    /// on every applied trade so a repeated rejection still publishes. The zero receipt at
    /// launch (`seq == 0`, `accepted == false`, no rejection) names no trade and shows nothing.
    /// The setter is module-internal, like the wallet's.
    public internal(set) var tradeReceipt: TradeReceipt

    /// The star system the ship is in, by index into the galaxy (029 FR-001, SKY-55).
    /// The first system at launch; changed only by a jump's arrival transition.
    public internal(set) var currentSystemIndex: Int

    /// The jump in progress, if any (029 FR-001). Set only by `setJumpOrder`, cleared
    /// by arrival, by drifting back inside the jump radius while aligning, or by a
    /// new move order while aligning.
    public internal(set) var jump: JumpOrder?

    /// The player's chart of systems and lanes (SKY-117). All-licensed at launch;
    /// saved with the game.
    public var chart: GalaxyChart

    /// Arrival fade countdown for the renderer (029): ticks left and the total it
    /// started from, armed at jump arrival, counted down per tick. Zero at launch.
    public internal(set) var jumpFadeTicksRemaining: Int
    public internal(set) var jumpFadeTotalTicks: Int

    /// The state at launch, before any tick has been advanced, with the launch ship (004 FR-002).
    public init() {
        self.init(tickCount: 0)
    }

    /// A new game whose chance follows `seed` (SKY-121). Every other initialiser uses seed 0, so a test or
    /// a debug launch always sees the same outcomes.
    public init(seed: UInt64) {
        self.init()
        random = SimulationRandom(seed: seed)
    }

    /// Creates a state with an explicit tick count and the launch ship. Useful for tests that start
    /// mid-run.
    public init(tickCount: UInt64) {
        self.init(tickCount: tickCount, ship: StartingShip.lisiaLapa.makeShip())
    }

    /// Creates a state with an explicit tick count and ship. Useful for tests that start mid-flight.
    public init(tickCount: UInt64, ship: Ship) {
        self.init(tickCount: tickCount, ship: ship, screenOpen: false)
    }

    /// Creates a state with an explicit tick count, ship and screen state — the initial condition,
    /// the logic layer's only way of opening a screen in this feature (025 C18, C20). The one thing
    /// that ever passes `screenOpen: true` is the instrumented-builds-only `--debug-docked` (and its
    /// quiet twin), parsed in the platform layer; in every other build the state starts closed.
    public init(tickCount: UInt64 = 0, ship: Ship = StartingShip.lisiaLapa.makeShip(), screenOpen: Bool) {
        self.tickCount = tickCount
        // The launch ship is ID 1 and the only active ship, selected as the player's;
        // the next insert mints ID 2 (030 FR-002).
        self.ships = ShipTable(playerID: ShipID(rawValue: 1), ship: ship)
        self.playerShipID = ShipID(rawValue: 1)
        self.nextShipID = ShipID(rawValue: 2)
        self.playerShipSlot = 0
        self.projectiles = ProjectilePool()
        self.loot = LootField()
        self.explosions = ExplosionField()
        self.playerDestroyed = false
        self.combatTargetID = nil
        self.random = SimulationRandom(seed: 0)
        self.lastEngineActivity = .zero
        self.autopilot = Autopilot()
        self.plannedPath = .empty
        self.booster = .off
        self.screenOpen = screenOpen
        self.paused = false
        self.route = nil
        self.mapPlot = nil
        self.mapOpen = false
        // The market's launch state (028 spec FR-004, contracts/trade.md C1): a 1,000-credit
        // wallet, the market closed and the zero receipt — every init path lands here, so every
        // state the game or a test builds starts with exactly these.
        self.currentSystemIndex = 0
        self.chart = .newGame
        self.jump = nil
        self.jumpFadeTicksRemaining = 0
        self.jumpFadeTotalTicks = 0
        self.credits = 1_000
        self.marketOpen = false
        self.tradeReceipt = TradeReceipt(
            seq: 0, direction: .buy, commodityIndex: 0, amount: 0, accepted: false, rejection: nil
        )
    }

    /// The active ship stored under `id`, cargo hold included, or `nil` when no active
    /// ship holds it (030 FR-004).
    public func ship(withID id: ShipID) -> Ship? {
        ships.ship(withID: id)
    }

    /// Adds `ship` to the active table under a fresh `ShipID` (030 FR-003): the next
    /// unused ID, advanced past on acceptance so it is never minted again. A full table
    /// (or the reserved maximum ID) rejects by name, changing nothing and consuming no
    /// ID. The new ship is simulated like every other ship (SKY-63): it drifts, its
    /// systems tick and shots hit it (SKY-60); a hostile pilot comes from
    /// `spawnHostile(at:patrolCentre:)`, not from inserting a plain ship.
    ///
    /// - Returns: the new ship's ID, or the rejection.
    @discardableResult
    public mutating func insertShip(_ ship: Ship) -> Result<ShipID, ShipInsertRejection> {
        guard nextShipID.rawValue != UInt64.max else { return .failure(.idExhausted) }
        let id = nextShipID
        guard ships.insert(id: id, ship: ship) else { return .failure(.full) }
        nextShipID = ShipID(rawValue: id.rawValue + 1)
        return .success(id)
    }

    /// Removes the active ship under `id` from the table (030 FR-005), freeing its slot
    /// for a later insert under a new ID — the removed ID is never reused. The player's
    /// ship cannot be removed until another active ship is selected; a missing ID is
    /// rejected by name. Either rejection changes nothing.
    ///
    /// - Returns: the rejection, or `nil` when the ship was removed.
    @discardableResult
    public mutating func removeShip(_ id: ShipID) -> ShipRemovalRejection? {
        if id == playerShipID { return .playerShip }
        guard ships.remove(id) else { return .notFound }
        // A removed target is no target (SKY-61), and the gun stops with it.
        if id == combatTargetID { clearCombatTarget() }
        return nil
    }

    /// Makes the active ship under `id` the player's ship (030 FR-005): motion,
    /// autopilot, jumping, docking and trade act on it from the next transition on.
    ///
    /// The docking, jump, move order and planned path belong to the ship they were made for,
    /// so none carries over: selecting another ship is refused while docked or jumping, and
    /// otherwise clears the move order and its path and stops the old ship's gun. A missing ID or a refusal changes
    /// nothing, and neither does selecting the ship that is already the player's.
    ///
    /// - Returns: whether `id` is now the player's ship.
    @discardableResult
    public mutating func selectPlayerShip(_ id: ShipID) -> Bool {
        if id == playerShipID { return true }
        guard docked == nil, jump == nil, let slot = ships.slot(of: id) else { return false }
        // The route was plotted for the old ship's tank (SKY-56).
        route = nil
        clearFlight()
        lastEngineActivity = .zero
        // The target was the old ship's selection (SKY-61); it does not carry over, and the
        // gun stops with it.
        clearCombatTarget()
        // A hostile pilot does not fly the player's ship (SKY-63): selecting its ship
        // stands the pilot down and silences its gun.
        ships[slot].hostile = nil
        ships[slot].gun.isFiring = false
        playerShipID = id
        playerShipSlot = slot
        return true
    }

    /// Damages the player's ship by the rules of `Ship.takeHit(_:random:)`: shields, armour, hull (SKY-59,
    /// SKY-121). A docked ship takes no damage from any source (SKY-95).
    @discardableResult
    public mutating func damage(_ amount: Double) -> DamageOutcome {
        damage(amount, slot: playerShipSlot)
    }

    /// Damages the ship in `slot` by the same rules. Every source of damage comes through here.
    @discardableResult
    mutating func damage(_ amount: Double, slot: Int) -> DamageOutcome {
        guard !isDocked(slot: slot) else { return DamageOutcome() }
        return ships[slot].takeHit(amount, random: &random)
    }

    /// Whether the ship in `slot` is docked, which only the player's ship can be.
    func isDocked(slot: Int) -> Bool {
        docked != nil && slot == playerShipSlot
    }

    /// Gives the ship a move order to `destination`, replacing any current order (006 FR-002), and
    /// predicts the order's path from here (010 FR-007). Since 026 it also undocks first, so every
    /// way of giving an order while docked undocks before the new order flies (026 FR-004, C4) —
    /// a no-op when the ship is not docked, so every pre-existing flight is unchanged.
    ///
    /// An accepted order ends a route's flight and keeps the route (SKY-56).
    ///
    /// - Returns: `false`, leaving the state unchanged, if `destination` is not finite or a jump
    ///   is transitioning (029).
    @discardableResult
    public mutating func setOrder(to destination: Vector2) -> Bool {
        guard !playerDestroyed else { return false }
        guard !isJumpTransitioning, let order = MoveOrder(destination: destination) else { return false }
        endRouteFlight()
        fly(order)
        return true
    }

    /// The dock-aware order entry (026 FR-001, FR-004, contracts/docking.md C4): the world point
    /// is hit-tested against `system`'s dockable bodies through `Docking.dockTarget(under:in:)` —
    /// a hit gives a **dock order** to that body, with the body's own position as the destination
    /// (C5); no hit gives a plain move order to the point — either way replacing any current order
    /// whole (006 FR-002), undocking first if docked (FR-004) and predicting the path as ever
    /// (010 FR-007). A non-finite point hits nothing and the order is rejected exactly as
    /// `setOrder(to:)` rejects it (006 FR-001). The platform layer's tap and click come through
    /// here, handing in the loaded system (C13, C14).
    ///
    /// - Parameters:
    ///   - destination: The world point under the tap or click.
    ///   - system: The loaded star system. `nil` — no system, or the load failed — means nothing
    ///     is dockable and every order is a plain move order (the safe degradation, research R6).
    /// - Returns: The order now flying, or `nil` if the point was rejected or a jump is
    ///   transitioning (029) — the state unchanged.
    @discardableResult
    public mutating func setOrder(to destination: Vector2, system: StarSystem?) -> MoveOrder? {
        guard !playerDestroyed, !isJumpTransitioning else { return nil }
        let target = system.flatMap { Docking.dockTarget(under: destination, in: $0) }
        guard let order = MoveOrder(destination: target?.centre ?? destination, dockTarget: target) else {
            return nil
        }
        endRouteFlight()
        fly(order)
        return order
    }

    /// Gives the order: undocks, cancels an aligning jump and predicts the path. Both `setOrder`s and
    /// a loaded dock order (032) end here.
    mutating func fly(_ order: MoveOrder) {
        undock()
        cancelAligningJump()
        autopilot.setOrder(order, for: playerShip)
        predictPath(atTick: tickCount)
    }

    /// Undocks (026 FR-009, contracts/docking.md C8): the ship is placed on the ray from the
    /// docked body's centre through its docked position, at `dockingRadius + undockMargin` from
    /// the centre (`Docking.undockPlacement` — the ship's heading gives the ray when the positions
    /// coincide), with velocity and rate of turn exactly zero, the heading unchanged, the docked
    /// state cleared and **no order created**. The shields go offline for a moment (SKY-120). A no-op when not docked. Called by both order
    /// entries (FR-004 holds by construction) and by 027's Leave intent: the frame loop's
    /// `screenLeaveRequested` drain applies it as the composed transition (027 FR-005, contracts
    /// intents-and-verification.md L2, C19).
    public mutating func undock() {
        guard let target = docked else { return }
        let placement = Docking.undockPlacement(ship: playerShip, target: target)
        ships[playerShipSlot].position = placement
        ships[playerShipSlot].velocity = .zero
        ships[playerShipSlot].angularVelocity = 0
        ships[playerShipSlot].health.undocked()
        docked = nil
        // The market closes with the docking it belongs to (028 spec FR-012, contracts/trade.md
        // C12): the undock transition also clears the market-open flag, so no screen outlives its
        // docking even when the close intent never came — this feature's one edit inside 026's
        // landed transition, and the only clear of the flag besides `closeMarket()`.
        marketOpen = false
    }

    /// The docking transition (026 FR-007, contracts/docking.md C7): the order, its phase and the
    /// planned path are cleared, velocity and rate of turn are set to exactly zero, the gun stops
    /// firing (SKY-60), and `docked` records the target. Direct state writes, not a control input — a moored ship is not
    /// flying, and no input could land it at exact rest (plan's Complexity Tracking). Called only
    /// by `Simulation.advance`'s loop, at the tick boundary where the docked condition holds;
    /// every invariant of the docked state is established here (`docked != nil` ⇒ no order, no
    /// path, exact rest).
    mutating func dock(at target: DockTarget) {
        clearFlight()
        ships[playerShipSlot].velocity = .zero
        ships[playerShipSlot].angularVelocity = 0
        setFiring(false)
        docked = target
    }

    /// Closes the screen: open → closed, closed → no change (idempotent, 025 FR-009, contract C18).
    /// The state effect of 025's leave intent, living here where the state it changes lives —
    /// `setOrder(to:)`'s precedent. It touches nothing else: not the ship, its order, its autopilot,
    /// its hold — the flying game is untouched. Since 027's composed Leave (T015) the frame loop's
    /// `screenLeaveRequested` drain applies `undock()` instead — the screen state the publish
    /// carries is the docked state — so this has no product caller; it remains 025's own transition,
    /// pinned by its tests (ScreenStateTests).
    public mutating func closeScreen() {
        screenOpen = false
    }

    /// The distance from the ship to the order's destination, in world units; `nil` without an order
    /// (006 FR-003).
    public var distanceRemaining: Double? {
        guard let destination = autopilot.order?.destination else { return nil }
        let dx = destination.x - playerShip.position.x
        let dy = destination.y - playerShip.position.y
        return (dx * dx + dy * dy).squareRoot()
    }
}
