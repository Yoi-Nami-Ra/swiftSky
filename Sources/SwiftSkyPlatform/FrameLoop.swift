import QuartzCore
import Synchronization
import os
import SwiftSkyRendering
import SwiftSkySimulation

#if SWIFTSKY_INSTRUMENTATION
import SwiftSkyAllocationCounter
#endif

/// Drives simulation and rendering off the main thread (FR-028).
///
/// This file is where the feature's only real concurrency lives, and it is deliberately the only place
/// that has any. The logic layer stays free of actors, locks, and isolation entirely (FR-012c), which
/// is what keeps its tests synchronous — the complexity is confined here rather than smeared across the
/// codebase. That trade is recorded in plan.md's Complexity Tracking.
///
/// ## Isolation discipline
///
/// Every `private var` below is touched **only** on `thread`'s run loop, from
/// `metalDisplayLink(_:needsUpdate:)` and the helpers it calls. Nothing else may read or write them.
/// The one channel in from the main thread is `pendingEvents`, which is mutex-guarded and drained at a
/// frame boundary (FR-029, FR-031). It carries surface changes and, since 008, the player's move order
/// requests, in the order they happened.
///
/// Since 012, instrumented builds have a second, lock-free channel the other way: `stallProbe`, whose
/// observers run on the main thread and whose figures this loop takes, through atomics, at each summary.
/// It is installed in `start()` and removed in `stopAndDrain()`, both on the main thread.
///
/// `@unchecked Sendable` is a genuine opt-out of compiler checking, and worth being explicit about:
/// FR-030 asks for compiler-enforced transfer safety, and it holds for the types that actually cross
/// the boundary — `SurfaceEvent` and `RenderSurface` are value types the compiler verifies. It does not
/// hold for this object, whose safety rests on the discipline described above. Confining that to one
/// file was the point.
public final class FrameLoop: NSObject, @unchecked Sendable {
    // MARK: - Owned by the loop thread

    private var state: SimulationState

    /// The ship's pose one tick before `state`, for drawing between the two (013 FR-005). The initial
    /// state's pose until the first tick (032 FR-008).
    private var previousPose: ShipPose
    private var accumulator = TimeAccumulator()
    private var surface = RenderSurface(widthPixels: 0, heightPixels: 0, backingScale: 1)
    private var instrumentation: Instrumentation
    private var lastTimestamp: CFTimeInterval?
    private var framesSinceReport: UInt64 = 0

    /// The display's frame interval, learned from the display link's gaps (016). See
    /// `DisplayIntervalLearner` for why it is learned and the rules that keep stray gaps out.
    private var displayInterval = DisplayIntervalLearner()

    /// The camera of the most recent **presented** frame (023 FR-008, contract C16): the world the
    /// player is looking at, which input converts through at the next frame boundary. `nil` until
    /// the first presented frame; a skipped frame does not update it. Loop thread only, written in
    /// step 5 and read in step 1 — both inside the frame boundary, so no lock, queue or atomic
    /// (FR-031 discipline, 023 R4).
    private var lastDrawnCamera: Camera?

    /// The view's scale (SKY-45): presentation state, so it is neither saved nor part of the
    /// simulation. Loop thread only.
    private var zoom = CameraZoom()

    private let renderer: Renderer
    private let layer: CAMetalLayer

    /// The launch system, handed through `Setup` and stored once as an immutable value (024 FR-008,
    /// contract C20, research R4): loaded by the platform layer at launch — the first system in the
    /// file — and never reloaded, mutated or locked. `nil` (a failed or absent load) yields the
    /// empty `DrawnBodies` every frame, and nothing draws. Loop thread only, like `renderer`.
    private let galaxy: GalaxyMap?

    /// The system the ship is currently in (029 FR-005, SKY-55): resolved from the
    /// state's index into the loaded galaxy, so a jump's arrival swaps bodies,
    /// orders, market and snapshot resolution together. `nil` when no galaxy loaded.
    private var currentSystem: StarSystem? {
        guard let galaxy, galaxy.systems.indices.contains(state.currentSystemIndex) else { return nil }
        return galaxy.systems[state.currentSystemIndex].system
    }

    /// The station market (028 FR-001, contracts/market-data.md C1, C6, research R2): loaded by
    /// the platform layer at launch — beside the launch system, in every build, because the
    /// market is the mechanism and not a debug aid — and handed here at construction, never
    /// reloaded, mutated or locked. `nil` (a failed or absent load) degrades to the empty data
    /// at the drain: no station has a table, Trade opens nothing and every trade reports
    /// `notDockedAtStation` (C3) — no crash, no partial prices. Loop thread only, like
    /// the galaxy.
    private let marketData: StationMarketData?

    /// The main-thread screen model (025 FR-007, contract C11, research R6): created once in
    /// `GameSurfaceView.buildSetup()`, handed here at construction. `@MainActor` isolation makes the
    /// reference `Sendable` (001 FR-030); the loop holds it and touches it **only inside the hop**
    /// — never a property read or write from the loop thread (C12). Loop-thread confinement does
    /// not apply to it by design: it is the one reach the publish crosses through.
    private let screenModel: ScreenModel

    /// Saves off this thread (032); `nil` when nothing is saved.
    private let writer: SaveWriter?

    /// Which noted state goes to which save slot (032 FR-010, FR-011). Loop thread only.
    private var saveTriggers: SaveTriggers

    /// The publish decision (025 FR-003, contracts C4–C9, data-model §2): a pure value fed once
    /// per frame, after the counted stretch (C10). Loop thread only.
    private var screenChannel = ScreenChannel()

    /// The frame's step-3 clock value (025 FR-033 with the cadence, contract C7): read once at
    /// step 3, fed to the publish check, and left `nil` on frames that never reached step 3 (a
    /// notRenderable frame) — such a frame can still prompt-publish an open-state change (C6),
    /// which needs no clock, but cannot fire a cadence tick. Loop thread only.
    private var frameTimestamp: Double?

    /// The pause flag's publish decision (033 FR-004, research R4, R9), apart from the channel, which
    /// publishes only around docking. Loop thread only.
    private var pausePublisher = PausePublisher()

    /// The boost status last published (SKY-126); `nil` before this loop's first frame. Loop thread only.
    private var publishedBoost: BoostStatus?

    /// When the jump status is published (SKY-116).
    private var jumpStatusPublisher = JumpStatusPublisher()

    /// The tick at which the player's destruction was first seen (SKY-64), so
    /// the checkpoint restore can wait until the explosion has shown. `nil`
    /// while the player lives. Loop thread only.
    private var destroyedAtTick: UInt64?

    #if SWIFTSKY_INSTRUMENTATION
    /// The main thread's busy stretches (012). Sendable; the instrumentation holds the same instance.
    private let stallProbe = MainThreadStallProbe()
    #endif

    #if SWIFTSKY_INSTRUMENTATION
    /// `--debug-ship-spin` (007 FR-013): feed every tick a full counter-clockwise turn and no thrust, so
    /// the ship turns in place at its top rate. Set once on the main thread before `start()`, which
    /// publishes it to the loop thread; read only on the loop thread afterwards.
    public var debugShipSpin = false

    /// `--no-interpolation` (013 FR-008): draw the ship at its latest tick's pose. Set and published like
    /// `debugShipSpin`.
    public var debugNoInterpolation = false

    /// `--debug-docked-quiet` (025 FR-012, contract C31, research R10): the channel never publishes —
    /// prompt or cadenced — so the open screen's cost can be measured apart from the publishing's
    /// (SKY-91's A/B method; the model is created open to match, C15's exception). Set once on the
    /// main thread before `start()`, published to the loop thread like `debugShipSpin`, and applied to
    /// the channel on the loop thread before the display link delivers a frame. Instrumented builds
    /// only — nothing sets it anywhere else, so every other build's channel is always live.
    public var debugScreenChannelSuppressed = false

    /// The spin's input: built once, not per frame.
    private static let spinInput = ControlInput(thrust: 0, turn: 1)

    /// Whether the current arrival has been logged (008 FR-015). `true` at launch: there is no order,
    /// so nothing to log. Cleared by every applied order and whenever the ship is not arrived; set when
    /// the arrival line is written. A flag rather than a before/after comparison around the advance,
    /// because `setOrder` evaluates the phase at once (006): an order to the ship's own position is
    /// already arrived before the advance, and would otherwise never be logged (research R6).
    private var arrivalLogged = true

    /// An arrival found in step 4a, written in step 6. Writing a log line allocates (the `Logger` argument
    /// buffer, and the system's encoding of the message), so the line waits until the counted stretch has
    /// closed, like the summary (011 FR-006). A plain optional value: holding it allocates nothing.
    private var pendingArrival: (position: Vector2, tickCount: UInt64)?

    /// Whether the current docking has been logged (026 FR-013, contract C16). `true` at launch: there is
    /// no new docking to log, also in a game loaded docked (032) — the same shape as `arrivalLogged`.
    /// Set when the `docked` line is noted; cleared whenever the ship is not docked, so the next dock
    /// order — after the undock every new order performs — logs its own line. One line per dock order.
    private var dockedLogged = true

    /// A docking found in step 4a, written in step 6 (026 FR-013, contract C16). The docked body's index
    /// in the system's data order — `DockTarget`'s own identity (C1) — and the tick; the body's name is
    /// resolved through the launch system at write time, where the allocations of a log line belong
    /// (011 FR-006, research R8). A plain optional value: holding it allocates nothing.
    private var pendingDocked: (bodyIndex: Int, tickCount: UInt64)?

    /// The order lines of the requests applied in step 1, written in step 6 for the same reason. Capacity
    /// for several is reserved up front, so noting one allocates nothing; more requests than that in one
    /// drain grow the array, counted as the event's (011 FR-004).
    private var pendingOrderLines: [OrderLogLine] = {
        var lines: [OrderLogLine] = []
        lines.reserveCapacity(8)
        return lines
    }()

    /// The market lines of the intents applied in step 1 (028 contracts/trade.md C16, research
    /// R8), written in step 6 beside the order lines — the same shape and for the same reason:
    /// one `TradeLogLine` per applied open-market, close-market or trade intent, in the order
    /// applied, noted allocation-free (scalars; the commodity's name resolves at write time)
    /// and written after the counted stretch has closed. Nothing market-shaped and log-shaped
    /// exists outside the instrumentation conditional (C16, C17).
    private var pendingTradeLines: [TradeLogLine] = {
        var lines: [TradeLogLine] = []
        lines.reserveCapacity(8)
        return lines
    }()

    /// The `--debug-shields` keys applied in step 1 (SKY-120), written in step 6 like the order lines.
    private var pendingShieldLines: [DebugShieldLogLine] = {
        var lines: [DebugShieldLogLine] = []
        lines.reserveCapacity(8)
        return lines
    }()

    /// The `--debug-gun` keys applied in step 1 (SKY-60), written in step 6 like the order lines.
    private var pendingGunLines: [DebugGunLogLine] = {
        var lines: [DebugGunLogLine] = []
        lines.reserveCapacity(8)
        return lines
    }()

    /// How many projectile hits have been logged (SKY-60). The state keeps the latest hits, so step 6 reads
    /// the new ones from it.
    private var loggedHits: UInt64 = 0

    /// The commodity ids in list order (028 trade.md C16, research R8): the trade log line's
    /// commodity field, resolved by index at write time the way the docked line resolves its
    /// body's name through the loaded system — the launch path loads them with the commodity
    /// names it already loads for the overlay (025 C28). Defaulted empty — the plain
    /// initialiser's builds load no commodity list and write no trade lines (C17); the
    /// instrumented initialiser hands the loaded ids in before the display link delivers a
    /// frame, like `debugShipSpin`'s set-once hand-off shape.
    private var commodityIDs: [String] = []

    /// Whether a step-1 drain applied a screen leave that undocked (025 FR-010's line, 027 contracts
    /// intents-and-verification.md L5): noted in the drain, written by `writePendingLogLines()` after
    /// the counted stretch, like the order lines — writing a log line allocates, and inside the
    /// stretch it was counted against the frame (011 FR-006). A plain flag rather than an
    /// `OrderLogLine`-sized struct because the line carries no data. Set only when the leave actually
    /// undocked — the composed transition (027 L2): one applied while not docked is 026 FR-009's
    /// no-op and logs nothing (L3). A plain `Bool`, so holding it allocates nothing.
    private var pendingScreenLeave = false
    #endif

    // MARK: - Cross-thread

    /// The only channel from the main thread into the loop. Drained at a frame boundary, never applied
    /// mid-draw (FR-031).
    private let pendingEvents = Mutex<[SurfaceEvent]>([])

    /// Signals that the loop has stopped and no frame is in flight (FR-032).
    private let drained = Mutex<Bool>(false)

    /// A `saveNow()` waiting for the loop thread, which signals it (032 FR-012).
    private let saveRequest = Mutex<DispatchSemaphore?>(nil)

    /// The longest the main thread waits for a save, loop and writer together (032 FR-012).
    private static let saveWaitSeconds = 1.0

    private var thread: Thread?
    private var displayLink: CAMetalDisplayLink?

    /// How often the instrumentation summary is emitted, in frames. Once per ~2 seconds at 60 Hz.
    private static let reportInterval: UInt64 = 120

    #if SWIFTSKY_INSTRUMENTATION
    private static let log = Logger(subsystem: "com.swiftsky.app", category: "frame")
    #endif

    /// Internal: only `GameSurfaceView`'s `LoopHost` constructs the loop, and the parameters carry
    /// the internal `ScreenModel` (C11), which a public initialiser cannot name. The market data
    /// rides in beside the launch system (028 FR-001, contracts/market-data.md C1): both are
    /// launch-path loads the loop holds once, and `nil` market data is the empty-market
    /// degradation, not a failure to construct.
    init(
        renderer: Renderer,
        layer: CAMetalLayer,
        galaxy: GalaxyMap?,
        marketData: StationMarketData?,
        screenModel: ScreenModel,
        initialState: SimulationState,
        writer: SaveWriter?
    ) {
        self.state = initialState
        self.previousPose = ShipPose(initialState.playerShip)
        self.writer = writer
        self.saveTriggers = SaveTriggers(docked: initialState.docked != nil)
        self.renderer = renderer
        self.layer = layer
        self.galaxy = galaxy
        self.marketData = marketData
        self.screenModel = screenModel
        // Assume 60 Hz until the display tells us otherwise.
        #if SWIFTSKY_INSTRUMENTATION
        self.instrumentation = Instrumentation(budgetSeconds: 1.0 / 60.0, stallProbe: stallProbe)
        #else
        self.instrumentation = Instrumentation(budgetSeconds: 1.0 / 60.0)
        #endif
        super.init()
    }

    #if SWIFTSKY_INSTRUMENTATION
    /// The instrumented-builds-only construction (025 FR-012, contract C20; 027 FR-011, contract
    /// D1): the same loop, plus the `--debug-docked` (and quiet twin) launch condition — the only
    /// thing that ever starts the simulation docked — and the commodity ids the trade log lines
    /// resolve their commodity field through (028 trade.md C16), a launch-path load only these
    /// builds make. Every other build constructs through the plain initialiser above and its
    /// state starts flying, the declaration default. A convenience initialiser rather than a
    /// conditional parameter: `#if` cannot appear in a parameter list, and this way the plain
    /// signature carries no trace of the debug arguments at all (FR-012).
    ///
    /// The simulation **starts docked** (027 FR-011): the docked-state transition 026 defines,
    /// applied at the dockable body nearest the ship's launch position — bypassing only 026's
    /// docking condition, never the channel (contract D1). Recording the target on the fresh state
    /// is the whole transition here: a launch state has no order, no path and exact rest already,
    /// so every invariant `dock(at:)` establishes holds by construction, and the ship stays at its
    /// launch position exactly as a real docking leaves it (which never moves the ship either, 026
    /// FR-007). No dockable body — no system, or a system with none — starts flying: the safe
    /// degradation `setOrder(to:system:)` gives too. `dockedLogged` stays `true`, so the launch
    /// docking logs no `docked` line: it was not a dock order (026 FR-013, one line per dock
    /// order), and a later real docking still logs its own.
    convenience init(
        renderer: Renderer,
        layer: CAMetalLayer,
        galaxy: GalaxyMap?,
        marketData: StationMarketData?,
        screenModel: ScreenModel,
        initialState: SimulationState,
        writer: SaveWriter?,
        commodityIDs: [String],
        startDocked: Bool
    ) {
        self.init(
            renderer: renderer,
            layer: layer,
            galaxy: galaxy,
            marketData: marketData,
            screenModel: screenModel,
            initialState: initialState,
            writer: writer
        )
        // The trade log lines' commodity ids (028 trade.md C16), set once here on the main
        // thread before `start()`, read only on the loop thread afterwards — the
        // `debugShipSpin` hand-off shape.
        self.commodityIDs = commodityIDs
        guard startDocked,
              let system = galaxy?.systems.first?.system,
              let target = Docking.nearestDockTarget(to: state.playerShip.position, in: system)
        else { return }
        state.docked = target
    }
    #endif

    // MARK: - Main-thread API

    /// Hands an event to the loop. Enqueues and returns immediately — the main thread never waits for a
    /// frame, so UI responsiveness cannot be coupled to the frame budget (FR-029).
    public func post(_ event: SurfaceEvent) {
        if case .willTerminate = event {
            stopAndDrain()
            return
        }
        pendingEvents.withLock { $0.append(event) }
    }

    /// Starts the loop. Safe to call once; subsequent calls are ignored.
    public func start() {
        guard thread == nil else { return }
        drained.withLock { $0 = false }
        #if SWIFTSKY_INSTRUMENTATION
        stallProbe.install()
        #endif

        // A dedicated Thread rather than a DispatchQueue: `CAMetalDisplayLink` attaches to a RunLoop
        // (`add(to:forMode:)`) and a DispatchQueue has none. research.md R4 originally specified a
        // serial queue, which cannot host the display link — corrected during implementation.
        let loopThread = Thread { [weak self] in self?.runLoopMain() }
        loopThread.name = "com.swiftsky.frameLoop"
        loopThread.qualityOfService = .userInteractive
        loopThread.stackSize = 1 << 20  // State copies for saves are ~7 KB each; the default is 512 KB.
        thread = loopThread
        loopThread.start()
    }

    /// Stops the loop and waits until no frame is in flight, so graphics resources can then be released
    /// safely (FR-032). Teardown ordering is explicit, never left to deallocation order.
    ///
    /// This is the only call that blocks the caller, and it waits for the drain — not for a frame to be
    /// presented.
    public func stopAndDrain() {
        guard let loopThread = thread else { return }
        #if SWIFTSKY_INSTRUMENTATION
        stallProbe.uninstall()
        #endif
        loopThread.cancel()

        // Bounded wait. A loop that will not drain must not hang the app on exit.
        let started = Date()
        let deadline = started.addingTimeInterval(Self.saveWaitSeconds)
        while !drained.withLock({ $0 }), Date() < deadline {
            RunLoop.current.run(mode: .default, before: Date().addingTimeInterval(0.005))
        }

        // The final save the loop handed over, in what is left of the same bound (032 FR-012).
        _ = writer?.waitUntilDone(by: .now() + max(0, deadline.timeIntervalSinceNow))

        // SKY-97 (FR-006d/FR-032): make the drain observable, so a termination can be shown to have
        // stopped the loop before graphics resources were released. Written here on the main thread,
        // after the stall probe was uninstalled, so the line itself is outside any counted stretch.
        // Debug and instrumented Release only; plain Release carries none of it (001 check 27).
        #if SWIFTSKY_INSTRUMENTATION
        let didDrain = drained.withLock { $0 }
        let outcome = didDrain ? "drained" : "timed out"
        let elapsedMs = Date().timeIntervalSince(started) * 1000
        Self.log.notice("drain \(outcome, privacy: .public) elapsed=\(elapsedMs, privacy: .public)ms")
        #endif

        thread = nil
    }

    /// Saves the game as it is now and waits for the files, at most 1 s in all (032 FR-010,
    /// FR-012). The loop serves the request on its next run-loop turn, with or without a frame, and
    /// never waits on the caller. A no-op with no loop or nothing to save.
    func saveNow() {
        guard thread != nil, let writer else { return }
        let deadline = DispatchTime.now() + Self.saveWaitSeconds
        let done = DispatchSemaphore(value: 0)
        saveRequest.withLock { $0 = done }
        // After a timeout the loop may still signal later, which is harmless.
        guard done.wait(timeout: deadline) == .success else { return }
        _ = writer.waitUntilDone(by: deadline)
    }

    // MARK: - Loop thread

    private func runLoopMain() {
        #if SWIFTSKY_INSTRUMENTATION
        installAllocationCounter()
        // The quiet measurement mode's channel suppression (025 C31, research R10), applied here on
        // the loop thread before the display link can deliver a frame — the `debugShipSpin`
        // hand-off shape: set on the main thread before `start()`, read here once.
        screenChannel.suppressed = debugScreenChannelSuppressed
        #endif

        let link = CAMetalDisplayLink(metalLayer: layer)
        link.delegate = self
        // Pace to the display's actual refresh rate (FR-020). Leaving the range at its default lets
        // the system pick, which is what makes variable-refresh displays and Low Power Mode work with
        // no special handling.
        link.add(to: .current, forMode: .default)
        displayLink = link

        // The run loop needs at least one source to avoid returning immediately; the display link is
        // that source. `Thread.isCancelled` is checked each turn so cancellation is honoured promptly.
        while !Thread.current.isCancelled {
            RunLoop.current.run(mode: .default, before: Date().addingTimeInterval(0.1))
            // A paused link delivers no frames, and events are otherwise applied only inside one — so the
            // `visibilityChanged(true)` that should resume it would wait forever, and the loop would stay
            // paused after the window was hidden once (found by 012's Thread Sanitizer run, T014). While
            // paused no frame is in flight, so this turn is itself a frame boundary (FR-031).
            if link.isPaused {
                _ = applyPendingEvents()
                #if SWIFTSKY_INSTRUMENTATION
                writePendingLogLines()
                #endif
                handOffSaves()
            }
            serveSaveRequest()
        }

        link.isPaused = true
        link.remove(from: .current, forMode: .default)
        link.invalidate()
        displayLink = nil

        // On quit, before `drained`, so `stopAndDrain` can wait for the writer (032 FR-010).
        saveCurrentState()

        instrumentation.summary()
        #if SWIFTSKY_INSTRUMENTATION
        sky_alloc_counter_uninstall()
        #endif
        drained.withLock { $0 = true }
    }

    #if SWIFTSKY_INSTRUMENTATION
    /// Installs the draw-path allocation counter for the life of the loop and proves it is counting
    /// (011 research R7, R8). Runs on the loop thread, before the display link delivers a frame.
    ///
    /// The self-test is one counted stretch around exactly one allocation. A counter that is not
    /// counting would report zero allocations on every frame — exactly the result check 25 is looking
    /// for — so its summaries say `allocs=unavailable` unless this passes.
    private func installAllocationCounter() {
        var ready = false
        if sky_alloc_counter_install(nil, 0) {
            sky_alloc_frame_begin()
            sky_alloc_probe()
            let counts = sky_alloc_frame_end()
            ready = counts.app == 1 && counts.graphics == 0
        }
        instrumentation.markAllocationCounter(ready: ready)
    }
    #endif

    // The methods that copy the state are kept apart and never inlined, to bound each stack frame.

    private func serveSaveRequest() {
        guard let done = saveRequest.withLock({ $0.take() }) else { return }
        saveCurrentState()
        done.signal()
    }

    /// Applies what is queued, then saves: dock and undock states first, the current one last.
    @inline(never)
    private func saveCurrentState() {
        guard let writer else { return }
        _ = applyPendingEvents()
        // Never save the destroyed ship (SKY-64): restore the checkpoint
        // first, so the resume write below holds the restored state.
        restoreDestroyedPlayerIfNeeded()
        #if SWIFTSKY_INSTRUMENTATION
        writePendingLogLines()
        #endif
        handOffSaves()
        writer.write(state, to: .resume)
        // As in `handOffSaves()`: the loop keeps running after a save on request (SKY-127).
        state.unshareStorage()
    }

    /// Hands the noted states to the writer. Allocates when there are any, so it is only called
    /// outside the counted stretch (032 FR-013).
    @inline(never)
    private func handOffSaves() {
        // Taken with no writer too: a noted copy left waiting would share the storage with the running
        // state, and the next frames would copy it inside the counted stretch (SKY-60).
        guard let pending = saveTriggers.takePending() else { return }
        if let checkpoint = pending.checkpoint { writer?.write(checkpoint, to: .checkpoint) }
        if let resume = pending.resume { writer?.write(resume, to: .resume) }
        // The writer now shares the ships and shots: copy them here, not inside the next frame (SKY-127).
        state.unshareStorage()
    }

    /// The frame path's restore (SKY-64): waits until the player's explosion
    /// has shown for its full duration, so the destruction is seen instead of
    /// the state swapping to the checkpoint in the same frame. A pause holds
    /// the tick count, so it holds the explosion and the wait with it. The
    /// save paths call `restoreDestroyedPlayerIfNeeded()` directly: quitting
    /// or saving mid-explosion restores at once, never saving the wreck.
    @inline(never)
    private func restoreDestroyedPlayerAfterExplosion() {
        guard state.playerDestroyed else {
            destroyedAtTick = nil
            return
        }
        if destroyedAtTick == nil { destroyedAtTick = state.tickCount }
        guard let destroyedAtTick,
              state.tickCount - destroyedAtTick >= UInt64(ShipExplosion.durationTicks)
        else { return }
        restoreDestroyedPlayerIfNeeded()
    }

    /// Player destruction (SKY-64): everything returns to the docked
    /// checkpoint — progress since then, debt, story, hidden-coordinate and
    /// AI-unlock state included as their tickets add them — and the restored
    /// state is written to the resume slot, so a relaunch loads it too. With
    /// no checkpoint to return to, a new game starts. A no-op while the
    /// player lives. Loop thread only, outside the counted stretch.
    @inline(never)
    private func restoreDestroyedPlayerIfNeeded() {
        guard state.playerDestroyed else { return }
        destroyedAtTick = nil
        if let writer {
            // Reads the checkpoint with the writer queue drained first and
            // writes the restored state to the resume slot (SKY-64).
            guard let restored = writer.restoreAfterDestruction(state) else { return }
            state = restored
        } else {
            // No writer (`--no-save`): no checkpoint to return to.
            state = SimulationState(seed: .random(in: .min ... .max))
        }
        saveTriggers = SaveTriggers(docked: state.docked != nil)
        previousPose = ShipPose(state.playerShip)
        #if SWIFTSKY_INSTRUMENTATION
        loggedHits = state.projectiles.hitCount
        #endif
        state.unshareStorage()
    }

    /// Applies one event while docked, noting an undock with the state before it (032 FR-011).
    @inline(never)
    private func applyNotingUndock(_ event: SurfaceEvent) {
        let before = state
        apply(event)
        saveTriggers.eventApplied(before: before, after: state)
    }

    @inline(never)
    private func noteAdvance() {
        saveTriggers.advanced(to: state)
    }

    /// Applies queued events. Runs at a frame boundary only, which is what makes FR-031 hold rather
    /// than merely being intended.
    ///
    /// Events apply in queue order, so of several move order requests the last one is the order flown
    /// (008 FR-005, FR-006, contracts C12). A request converts through `lastDrawnCamera` — the camera
    /// of the frame the player last **saw**, not the surface as it stands after every earlier event in
    /// the same drain, which since 023 is the intended behaviour even when a resize has changed the
    /// surface underneath (023 FR-008, research R6).
    ///
    /// Allocates nothing when the queue is empty, which is the common case.
    ///
    /// - Returns: whether at least one event was applied, so the frame's allocations can be reported
    ///   apart from those of frames without one (011 FR-004).
    private func applyPendingEvents() -> Bool {
        let events = pendingEvents.withLock { queue -> [SurfaceEvent] in
            guard !queue.isEmpty else { return [] }
            defer { queue.removeAll(keepingCapacity: true) }
            return queue
        }
        guard !events.isEmpty else { return false }

        for event in events {
            if state.docked != nil {
                applyNotingUndock(event)
            } else {
                apply(event)
            }
        }
        return true
    }

    private func apply(_ event: SurfaceEvent) {
        switch event {
        case .resized(let new):
            surface = new
            resizeDrawables(to: new)
        case .backingScaleChanged(let new):
            surface = new
            resizeDrawables(to: new)
            // A backing-property change is the signal that the surface may have moved to another
            // display (FR-031), which may refresh at a different rate. Relearn it rather than
            // keeping a budget belonging to the display we left.
            instrumentation.updateBudget(seconds: displayInterval.forget())
        case .displayRateChanged(let framesPerSecond):
            // The floor of the learned budget (016 FR-005); a slower display forgets it (FR-004).
            if let budget = displayInterval.setMaximumFramesPerSecond(framesPerSecond) {
                instrumentation.updateBudget(seconds: budget)
            }
        case .visibilityChanged(let isVisible):
            displayLink?.isPaused = !isVisible
            #if SWIFTSKY_INSTRUMENTATION
            // Frames from before the pause are not the last second's (003 FR-008).
            if isVisible { instrumentation.restartOverlayWindow() }
            #endif
        case .moveOrderRequested(let request):
            // A tap on the drawn pause button toggles and never orders (033 FR-007).
            if PauseHUDPlacement.buttonContains(
                request.viewPoint, surface: surface,
                showsButton: renderer.showsPauseButton(docked: state.docked != nil)
            ) {
                state.togglePause()
                return
            }
            // The drawn map button likewise (SKY-56).
            if PauseHUDPlacement.mapButtonContains(
                request.viewPoint, surface: surface,
                showsButton: renderer.showsPauseButton(docked: state.docked != nil)
            ) {
                apply(.mapOpenRequested)
                return
            }
            // The drawn boost button likewise (SKY-126).
            if PauseHUDPlacement.boostButtonContains(
                request.viewPoint, surface: surface,
                showsButton: renderer.showsBoostButton(state.boostStatus, docked: state.docked != nil)
            ) {
                state.toggleBoost()
                return
            }
            #if SWIFTSKY_INSTRUMENTATION
            let outcome = request.apply(to: &state, camera: lastDrawnCamera, system: currentSystem)
            // The order's planned path rides along for the Debug log line (010 FR-014), noted now and
            // written after the counted stretch.
            pendingOrderLines.append(OrderLogLine(outcome, viewPoint: request.viewPoint, path: state.plannedPath))
            if case .ordered = outcome { arrivalLogged = false }
            #else
            _ = request.apply(to: &state, camera: lastDrawnCamera, system: currentSystem)
            #endif
        case .zoomRequested(let factor):
            zoom.zoom(by: factor)
        case .screenLeaveRequested:
            // The leave intent's state effect, a logic-layer transition applied at the boundary:
            // the composed transition (027 FR-005, contracts/intents-and-verification.md L2,
            // research R5) — the same undock operation a new order triggers while docked
            // (026 FR-004/FR-009), replacing the bare screen-state close 025 shipped when no
            // docking existed. The docked state *is* the screen state (026 Key Entities), so the
            // one transition clears both: the ship is placed on the docked ray at radius + 1,
            // at exact rest, heading unchanged, no order created — pinned headlessly beside
            // 026's undock tests (LeaveUndockTransitionTests, quickstart check 4). The frame
            // that applies it publishes the cleared state through the publish check below —
            // the round trip closes the screen, never the button (FR-002, FR-005).
            #if SWIFTSKY_INSTRUMENTATION
            // Noted for the log line, written after the counted stretch (L5). Only a leave that
            // actually undocked notes one: a leave applied while not docked — a racing or
            // repeated press — is 026 FR-009's not-docked no-op and logs nothing (L3).
            if state.docked != nil { pendingScreenLeave = true }
            #endif
            state.undock()
        case .openMarketRequested:
            // The market's opening handshake (027 FR-006 → 028 spec FR-012, contracts/trade.md
            // C11, research R5): the intent opens the market only while the ship is docked at
            // a station whose table is loaded. The drain applies the logic transition with the
            // loaded market data and the launch system — the docked body's kind and id resolve
            // through the system, exactly the resolution the snapshot makes (seam T002(c)) —
            // and the market data a failed launch hands in is the empty value: no table, so
            // Trade opens nothing (market-data.md C3). The market-open publish rides the
            // channel's open-state change below, never the button (025 FR-011).
            #if SWIFTSKY_INSTRUMENTATION
            pendingTradeLines.append(.marketOpen)
            #endif
            state.openMarket(markets: marketData ?? .empty, system: currentSystem)
        case .closeMarketRequested:
            // The market's back control (028 spec FR-012, contracts/trade.md C12): the
            // idempotent close transition, applied in queue order like every intent —
            // closing while closed, or after an undock already cleared the flag, changes
            // nothing. The closing publish is the channel's open-state change below.
            #if SWIFTSKY_INSTRUMENTATION
            pendingTradeLines.append(.marketClose)
            #endif
            state.closeMarket()
        case .tradeRequested(let request):
            // One applied trade (028 spec FR-006/FR-007, contracts/trade.md C13, C14): the
            // request is a pure mapping onto the logic transition — the state's own docked
            // fact decides the station and the outcome, accepted or the named rejection,
            // lands in the receipt the publish carries to the screen (FR-015). With the
            // empty market data every trade reports `notDockedAtStation` (C3).
            #if SWIFTSKY_INSTRUMENTATION
            let outcome = request.apply(to: &state, market: marketData ?? .empty, system: currentSystem)
            pendingTradeLines.append(.trade(request: request, outcome: outcome))
            #else
            _ = request.apply(to: &state, market: marketData ?? .empty, system: currentSystem)
            #endif
        case .jumpRequested(let reduceMotion):
            // The jump key and Fly route (SKY-56): a refusal is shown like a refused jump order.
            jumpStatusPublisher.noteOrder(state.flyRoute(reduceMotion: reduceMotion))
        case .mapOpenRequested:
            // No galaxy, no map.
            if galaxy != nil { state.openMap() }
        case .mapCloseRequested:
            state.closeMap()
        case .routePlotRequested(let systemIndex):
            if let galaxy { state.plotRoute(to: systemIndex, galaxy: galaxy) }
        case .emergencyJumpRequested(let reduceMotion):
            if let galaxy {
                jumpStatusPublisher.noteOrder(
                    state.setEmergencyJumpOrder(galaxy: galaxy, reduceMotion: reduceMotion)
                )
            }
        case .refuelRequested:
            state.refuel()
        case .jumpHUDChanged(let texture):
            renderer.jumpHUD = texture
        case .pauseToggleRequested:
            state.togglePause()
        case .boostToggleRequested:
            state.toggleBoost()
        case .pauseHUDChanged(let textures):
            renderer.pauseHUD = textures
        case .reduceMotionChanged(let reduceMotion):
            renderer.reduceMotion = reduceMotion
            // A route's jumps use it too, a loaded one included (SKY-56).
            state.setRouteReduceMotion(reduceMotion)
        #if SWIFTSKY_INSTRUMENTATION
        case .debugShields(let action):
            pendingShieldLines.append(action.apply(to: &state))
        case .debugGunToggled:
            pendingGunLines.append(DebugGunLogLine(togglingGunOf: &state))
        #endif
        case .willTerminate:
            // Handled on the main thread by `post`, which routes it to `stopAndDrain`.
            break
        }
    }

    #if SWIFTSKY_INSTRUMENTATION
    /// Writes the order, leave, market, arrival and docked lines noted inside a counted stretch,
    /// after it has closed: orders (step 1), then the applied intents the same drain applied (step
    /// 1, their own lines — grouped after the orders rather than interleaved, since an intent line
    /// carries no data to order by): first the leave, then the market intents in the order the
    /// drain applied them (028 trade.md C16), then the arrival (step 4a), then the docking (step
    /// 4a) beside it. Called once the stretch has closed, and after the paused loop's own event
    /// drain.
    private func writePendingLogLines() {
        if !pendingOrderLines.isEmpty {
            for line in pendingOrderLines {
                instrumentation.recordOrder(line)
            }
            pendingOrderLines.removeAll(keepingCapacity: true)
        }
        if pendingScreenLeave {
            pendingScreenLeave = false
            instrumentation.recordScreenLeaveApplied()
        }
        if !pendingTradeLines.isEmpty {
            for line in pendingTradeLines {
                switch line {
                case .marketOpen:
                    instrumentation.recordMarketOpen()
                case .marketClose:
                    instrumentation.recordMarketClose()
                case .trade(let request, let outcome):
                    // The commodity's id, resolved through the loaded list at write time — the
                    // docked line's name resolution through the launch system (C13's shape), the
                    // index the honest fallback either way. Unresolvable only when the list
                    // failed to load or the request named a stale index, which the rejection
                    // names anyway. All after the counted stretch, like the line itself.
                    let index = request.commodityIndex
                    let commodity = commodityIDs.indices.contains(index)
                        ? commodityIDs[index]
                        : "commodity \(index)"
                    instrumentation.recordTrade(request: request, outcome: outcome, commodity: commodity)
                }
            }
            pendingTradeLines.removeAll(keepingCapacity: true)
        }
        if !pendingShieldLines.isEmpty {
            for line in pendingShieldLines {
                instrumentation.recordDebugShields(line)
            }
            pendingShieldLines.removeAll(keepingCapacity: true)
        }
        if !pendingGunLines.isEmpty {
            for line in pendingGunLines {
                instrumentation.recordDebugGun(line)
            }
            pendingGunLines.removeAll(keepingCapacity: true)
        }
        while loggedHits < state.projectiles.hitCount {
            if let hit = state.projectiles.hit(loggedHits) { instrumentation.recordHit(hit) }
            loggedHits += 1
        }
        if let arrival = pendingArrival {
            pendingArrival = nil
            instrumentation.recordArrival(position: arrival.position, tickCount: arrival.tickCount)
        }
        if let docked = pendingDocked {
            pendingDocked = nil
            // The body's name, resolved through the loaded system — the platform layer's only holder
            // of it (C13) — the way the debug overlay's cargo names resolve (022, C17). Unresolvable
            // only if no system or a stale index, which the docked state cannot produce; the index is
            // the honest fallback either way. All after the counted stretch, like the line itself.
            let body = currentSystem.flatMap { system in
                system.bodies.indices.contains(docked.bodyIndex) ? system.bodies[docked.bodyIndex].name : nil
            } ?? "body \(docked.bodyIndex)"
            instrumentation.recordDocked(body: body, tickCount: docked.tickCount)
        }
    }
    #endif

    /// The loop → main publish check, one frame's transition of the channel (025 FR-003–FR-005,
    /// contracts C4–C10, data-model §2): feeds the channel the state's open flag, a candidate builder
    /// and the frame's timestamp, then hops any publish across as **one** unstructured
    /// `Task { @MainActor }` carrying the channel's monotonic sequence (C9) — the model drops any
    /// sequence it has already met or passed, so two publishes close together cannot apply out of
    /// order. Data publishes are cadenced at ≥ 1.0 s and open-state changes prompt (C6, C7); an
    /// equal candidate never publishes, so the whole call costs one `Bool` compare in steady state
    /// (C4, C5). The hop's allocation is outside the counted stretch by construction — the only
    /// place this is called from (C10, FR-006). Loop thread only; the model reference is touched
    /// only inside the hop (C12).
    private func publishScreenSnapshot() {
        guard let snapshot = screenChannel.decide(
            // A screen is open while docked or while the map is (SKY-56). The docked screen is
            // visible exactly while the state names a body (contracts/snapshot-and-model.md S1–S2). The candidate carries the
            // market's fields too (028 market-screen.md C1–C4), resolved against the loaded market
            // beside the loaded system — the same immutable values the drain's applies use; the
            // snapshot builds its market rows only while the state's market-open flag is set, so
            // the closed frame's candidate costs what it did before the feature (C4).
            stateOpen: state.docked != nil || state.mapOpen,
            candidate: { ScreenSnapshot(state: state, system: currentSystem, market: marketData ?? .empty) },
            timestamp: frameTimestamp
        ) else { return }
        let sequence = screenChannel.sequence
        let model = screenModel
        Task { @MainActor in
            model.apply(snapshot, sequence: sequence)
        }
    }

    /// Publishes the pause flag on the first frame and when it changed (033 FR-008), beside the screen snapshot and, like it,
    /// outside the counted stretch: one `Bool` compare in steady state, the hop only on a change.
    private func publishPaused() {
        let paused = state.paused
        guard pausePublisher.shouldPublish(paused) else { return }
        let sequence = DispatchTime.now().uptimeNanoseconds
        let model = screenModel
        Task { @MainActor in
            model.apply(paused: paused, sequence: sequence)
        }
    }

    /// Publishes the boost status as `publishPaused()` does the pause flag (SKY-126), so an empty battery's
    /// stop is announced too.
    private func publishBoost() {
        let boost = state.boostStatus
        guard boost != publishedBoost else { return }
        publishedBoost = boost
        #if SWIFTSKY_INSTRUMENTATION
        instrumentation.recordBoost(boost, charge: state.playerShip.energy.charge, tickCount: state.tickCount)
        #endif
        let sequence = DispatchTime.now().uptimeNanoseconds
        let model = screenModel
        Task { @MainActor in
            model.apply(boost: boost, sequence: sequence)
        }
    }

    /// Publishes the jump status on this loop's first frame and on every change (SKY-116).
    private func publishJumpStatus() {
        guard let status = jumpStatusPublisher.next(state: state, galaxy: galaxy, timestamp: frameTimestamp)
        else { return }
        let sequence = DispatchTime.now().uptimeNanoseconds
        let model = screenModel
        Task { @MainActor in
            model.apply(jumpStatus: status, sequence: sequence)
        }
    }

    /// Sizes the layer's drawables to the surface, on the loop thread (012 T016). Releasing the old
    /// drawables is synchronous GPU-resource teardown; done here it costs the loop an event frame, where on
    /// the main thread it stalled live resize. The frame that applies the event still draws into the
    /// drawable the display link handed it at the old size; the next one gets the new size.
    private func resizeDrawables(to new: RenderSurface) {
        guard new.isRenderable else { return }
        layer.drawableSize = CGSize(width: Double(new.widthPixels), height: Double(new.heightPixels))
    }

    /// How far a frame got: what step 6 records for it.
    private enum FrameOutcome {
        /// Step 2 found no surface to draw into. Counted as skipped; the summary cadence does not advance.
        case notRenderable
        /// The renderer declined the frame (FR-027a, FR-027b). Counted as skipped.
        case skipped
        /// Drawn and presented, in `seconds`.
        case presented(seconds: Double)
    }
}

// MARK: - CAMetalDisplayLinkDelegate

extension FrameLoop: CAMetalDisplayLinkDelegate {
    /// One frame. The normative ordering is in contracts/frame-loop.md and is deliberately literal
    /// here: events, renderability, one clock read, the debug overlay's snapshot (003), simulation,
    /// draw, instrumentation.
    ///
    /// Since 011, steps 1–5 are one counted stretch: every heap allocation the loop's thread makes in them
    /// is counted, the graphics framework's apart (011 FR-001, FR-003). Step 6 runs after the stretch has
    /// closed, so writing the summary is never counted against the frame (011 FR-006, research R6).
    public func metalDisplayLink(_ link: CAMetalDisplayLink, needsUpdate update: CAMetalDisplayLink.Update) {
        #if SWIFTSKY_INSTRUMENTATION
        sky_alloc_frame_begin()
        let (outcome, appliedEvent) = drawFrame(update)
        let allocations = sky_alloc_frame_end()
        instrumentation.recordFrameAllocations(
            app: allocations.app,
            graphics: allocations.graphics,
            appliedEvent: appliedEvent
        )
        writePendingLogLines()
        #else
        let (outcome, _) = drawFrame(update)
        #endif

        // The loop → main publish check (025 FR-003–FR-006, contract C10, research R1): after the
        // counted stretch in instrumented builds, after `drawFrame` in plain ones, and before step 6
        // — on every build and every frame, whatever the frame's outcome. Unconditional because
        // events apply at step 1, *before* the step-2 renderability guard, so a leave applied on a
        // notRenderable frame still publishes its closed state (FR-005), and the launch edge case —
        // a screen opened at launch, on a first frame that may be skipped — holds too (C6). The
        // check itself allocates nothing: one `Bool` compare while the screen is closed on both
        // sides, a heap-free build-and-compare while it is open (C3, C5); the hop allocates, and it
        // sits here precisely so the counter never sees it (FR-006, SC-003).
        publishScreenSnapshot()
        publishPaused()
        publishBoost()
        publishJumpStatus()
        // Saves noted this frame, outside the counted stretch for the same reason (032 FR-013).
        handOffSaves()
        // The player's destruction (SKY-64) restores the docked checkpoint
        // here, outside the counted stretch: reading the checkpoint file
        // allocates. The restore waits until the explosion has shown, so the
        // player sees their ship go before the state swaps.
        restoreDestroyedPlayerAfterExplosion()

        // 6. Instrumentation. Debug/profiling only, log only, allocation-free (FR-021d–f).
        switch outcome {
        case .notRenderable:
            instrumentation.recordSkipped()
            return
        case .skipped:
            instrumentation.recordSkipped()
        case .presented(let seconds):
            instrumentation.recordPresented(frameSeconds: seconds, tickCount: state.tickCount)
        }

        framesSinceReport += 1
        if framesSinceReport >= Self.reportInterval {
            framesSinceReport = 0
            instrumentation.summary()
        }
    }

    /// Steps 1–5 of one frame: the part the allocation counter counts (011 research R6).
    private func drawFrame(_ update: CAMetalDisplayLink.Update) -> (outcome: FrameOutcome, appliedEvent: Bool) {
        // The publish check's clock value for this frame (025 contract C7): `nil` until step 3 reads
        // it, so a frame that never reaches step 3 cannot fire a cadence tick — but its open-state
        // change still publishes, prompt and clockless (C6). Cleared here, set at step 3, read after
        // the counted stretch.
        frameTimestamp = nil

        // 1. Events, at the frame boundary and nowhere else. A move order applied here is flown by this
        //    frame's step-4 advance (008 FR-005, SC-005).
        let appliedEvent = applyPendingEvents()

        // 2. Nothing to draw into. Recorded as skipped in step 6.
        guard surface.isRenderable else {
            return (.notRenderable, appliedEvent)
        }

        // 3. Read the clock exactly once per frame (FR-033). Every downstream decision uses this one
        //    value, which is what keeps the simulation deterministic regardless of scheduling.
        let now = update.targetTimestamp
        frameTimestamp = now  // The publish check's clock value for this frame (025 contract C7).
        let elapsed: Double
        if let previous = lastTimestamp {
            elapsed = now - previous
        } else {
            elapsed = 0
        }
        lastTimestamp = now
        if let budget = displayInterval.observe(gap: elapsed) {
            instrumentation.updateBudget(seconds: budget)
        }

        // 3a. The debug overlay's statistics, four times a second, from this frame's one timestamp
        //     (003 FR-006, FR-008). A plain value handed across — the renderer never reads the
        //     instrumentation (FR-015). With them, the ship and its order as of the latest completed
        //     tick: `state` before step 4 advances it, never the drawn pose (015 FR-005, 013).
        //     Debug/profiling only.
        #if SWIFTSKY_INSTRUMENTATION
        if let statistics = instrumentation.overlayStatistics(at: now) {
            renderer.updateDebugOverlay(statistics, ship: DebugOverlayShip(state))
        }
        #endif

        // 4. Advance on the fixed timestep. `ticks` may be 0 — the frame still draws (FR-021). In place:
        // advancing a copy would allocate a ship table every frame (SKY-127).
        // Held (paused, or the map open in flight, SKY-56), the accumulator is not fed (033 FR-003,
        // research R2): its unconsumed time, and so the drawn pose, holds, and the clock above moves on,
        // so nothing is caught up on resume.
        let ticks = state.isHeld ? 0 : accumulator.consume(elapsed: elapsed)
        #if SWIFTSKY_INSTRUMENTATION
        // `--debug-ship-spin` uses the explicit-input entry point, which leaves any order alone (006).
        if debugShipSpin {
            Simulation.advance(&state, ticks: ticks, input: Self.spinInput, previousPose: &previousPose)
        } else {
            Simulation.advance(&state, ticks: ticks, previousPose: &previousPose)
        }
        #else
        Simulation.advance(&state, ticks: ticks, previousPose: &previousPose)
        #endif
        // Docking happens inside the advance (032 FR-010). No allocation.
        noteAdvance()

        // 4b. The pose the ship is drawn at: between the last two ticks, by how far the next tick has
        //     progressed (013 FR-006). Up to one tick behind the simulation, never ahead of it.
        #if SWIFTSKY_INSTRUMENTATION
        let interpolates = !debugNoInterpolation
        #else
        let interpolates = true
        #endif
        let tickPose = ShipPose(state.playerShip)
        let tickFraction = interpolates ? accumulator.tickFraction : 1
        let shipPose = interpolates
            ? ShipPose.blended(from: previousPose, to: tickPose, fraction: tickFraction)
            : tickPose
        // The latest tick at or behind the drawn pose, from the same switch, so the order overlay's
        // reached points always agree with the sprite (014 contract C4, FR-012).
        let poseTick = interpolates && state.tickCount > 0 ? state.tickCount - 1 : state.tickCount

        // 4c. The frame's camera: the blended position only, hard-locked — no dead zone, no smoothing,
        //     no lead, and the heading never rotates the view (023 FR-006, R3, contract C14). Built
        //     once here, the only build per frame, and handed to everything drawn (023 FR-007). `nil`
        //     only for a non-finite blended position, which a finite ship cannot produce (023 FR-005).
        // Smoothed here, so it moves while paused too (SKY-45).
        zoom.advance(seconds: elapsed, reduceMotion: renderer.reduceMotion)
        let camera = Camera(surface: surface, centre: shipPose.position, zoom: zoom.current)

        // 4d. The frame's bodies (024 FR-009, contracts C17–C19): one `DrawnBodies` value per frame,
        //     built from the launch system at the frame's last completed tick — the tick the
        //     `--no-interpolation` ship pose uses — never interpolated (contract C18). Fixed-capacity
        //     stack storage, six cos/sin calls for the launch system, nothing allocated; an absent
        //     system (the load-failed launch, FR-008) is the empty value, which draws nothing.
        let bodies = currentSystem?.drawnBodies(atTick: state.tickCount) ?? .empty

        // 4a. Each arrival is logged once (008 FR-015, SC-007b): one comparison and one flag test, in
        //     debug and profiling builds only. Noted here, written after the counted stretch.
        //     Since 026 each docking is logged the same way (FR-013, contract C16): one flag test at
        //     the first frame that sees `state.docked != nil`, once per dock order — the flag clears
        //     when the ship is not docked, so a re-dock after an undock logs its own line.
        #if SWIFTSKY_INSTRUMENTATION
        if state.autopilot.phase == .arrived {
            if !arrivalLogged {
                pendingArrival = (state.playerShip.position, state.tickCount)
                arrivalLogged = true
            }
        } else {
            arrivalLogged = false
        }
        if let docked = state.docked {
            if !dockedLogged {
                pendingDocked = (docked.bodyIndex, state.tickCount)
                dockedLogged = true
            }
        } else {
            dockedLogged = false
        }
        #endif

        // 5. Draw. A `false` return is a skipped frame: retain accumulated time, count it, carry on
        //    (FR-027a, FR-027b). The camera of a presented frame becomes the one input converts
        //    through; a skipped frame was not drawn, so `lastDrawnCamera` keeps the previous frame's
        //    camera — the world the player is still looking at (023 FR-008, contract C16).
        let frameStart = CACurrentMediaTime()
        let presented = renderer.render(
            state: state,
            shipPose: shipPose,
            poseTick: poseTick,
            tickFraction: tickFraction,
            camera: camera,
            bodies: bodies,
            surface: surface,
            drawable: update.drawable,
            timestamp: now
        )
        if presented { lastDrawnCamera = camera }
        let frameSeconds = CACurrentMediaTime() - frameStart
        return (presented ? .presented(seconds: frameSeconds) : .skipped, appliedEvent)
    }
}
