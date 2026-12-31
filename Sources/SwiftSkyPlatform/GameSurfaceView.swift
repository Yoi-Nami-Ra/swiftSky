import CoreText
import Metal
import QuartzCore
import OSLog
import SwiftUI
import SwiftSkyRendering
import SwiftSkySimulation

#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// The app's entire visible content: a Metal surface, or the failure notice if the renderer could not
/// be built (FR-024).
///
/// Construction order matters and is deliberate (contracts/frame-loop.md): the graphics device and
/// renderer are created on the main thread *before* the loop starts, so every initialisation failure
/// mode is resolved up front. A running loop therefore always has a working renderer, and the per-frame
/// path has no initialisation errors to handle.
///
/// There is no fallback to a plain black view when rendering is unavailable (FR-027) — a total rendering
/// failure must not be able to masquerade as a correct black screen. Note how easily it could: this
/// feature's correct output and its total-failure output are both "a black screen". SC-019's frame
/// capture is what distinguishes them, which is why that check exists.
public struct GameSurfaceView: View {
    @State private var host = LoopHost()

    /// Reduce Motion, read here on the main thread and carried by the jump intent
    /// (029, SKY-55): the loop and logic layer never read accessibility settings.
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Key presses reach `onKeyPress` only while the surface holds keyboard focus (029).
    @FocusState private var surfaceFocused: Bool

    private let keys = KeyBindings()

    /// The text size the "Paused" label follows (033 FR-006). Changes on iOS only.
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    public init() {}

    public var body: some View {
        content
            .onDisappear {
                // Explicit teardown: stop and drain before graphics resources are released (FR-032).
                host.stopAndDrain()
            }
    }

    @ViewBuilder
    private var content: some View {
        // Resolved on first body evaluation, which SwiftUI runs on the main actor — so renderer
        // construction still happens on the main thread before the loop starts (contracts/frame-loop.md).
        //
        // There is deliberately no third "not built yet" branch. An earlier version had one and filled
        // it with `Color.black`, which is a platform-UI view painting the game surface — exactly what
        // 001 FR-001/FR-007 forbid and what SC-002's audit looks for. (Management screens over the
        // surface are allowed by FR-007a, from `Screens/` only; the surface itself never is.)
        // The pre-first-frame appearance is the OS's job instead (FR-004a): the iOS launch screen
        // and the black macOS window background set in `MetalSurfaceView`.
        switch host.setup {
        case .success(let ready):
            MetalSurface(
                device: ready.device,
                screenOpen: ready.screenModel.isScreenOpen,
                paused: ready.screenModel.paused,
                boost: ready.screenModel.boost,
                jumpText: jumpLines(ready).map { $0.joined(separator: "\n") }
            ) { layer in
                // The loop is created HERE, with the layer that is actually on screen. Creating it
                // earlier against a placeholder layer would leave the display link driving an
                // offscreen surface — a bug indistinguishable from success, since both render black.
                host.start(ready, layer: layer)
                // Posted here, after the loop exists: a loaded route does not have the setting (SKY-56).
                host.post(.reduceMotionChanged(reduceMotion))
                return { [host] event in host.post(event) }
            }
            // Fill the screen edge to edge, including under the safe-area insets, on iOS (FR-003).
            .ignoresSafeArea()
            // The surface takes keyboard focus on appearance and takes it back when the docked
            // screen closes, whose buttons held it; no focus ring over the game.
            .focusable()
            .focusEffectDisabled()
            .focused($surfaceFocused)
            .onAppear { surfaceFocused = true }
            .onChange(of: reduceMotion) { _, newValue in
                host.post(.reduceMotionChanged(newValue))
            }
            .onChange(of: ready.screenModel.isDocked) { _, isDocked in
                if !isDocked { surfaceFocused = true }
            }
            // The map takes the keys while it is open (SKY-56): the surface gives up focus, and its key
            // handlers ignore what still reaches them.
            .onChange(of: ready.screenModel.mapOpen) { _, mapOpen in
                surfaceFocused = !mapOpen
            }
            .onKeyPress(keys.map, phases: .down) { _ in
                guard !ready.screenModel.mapOpen else { return .ignored }
                host.post(.mapOpenRequested)
                return .handled
            }
            // Pause and resume (033 FR-005): `.down` only, so a held key toggles once. The logic
            // layer refuses it while docked.
            .onKeyPress(keys.pause, phases: .down) { _ in
                guard !ready.screenModel.mapOpen else { return .ignored }
                host.post(.pauseToggleRequested)
                return .handled
            }
            // Announced from the published flag, whatever asked for the change (033 FR-008).
            .onChange(of: ready.screenModel.paused) { _, paused in
                AccessibilityNotification.Announcement(
                    paused ? UserFacingText.pausePaused : UserFacingText.pauseResumed
                ).post()
            }
            // Boost (SKY-126): `.down` only, and announced from the published status, as the pause is.
            .onKeyPress(keys.boost, phases: .down) { _ in
                guard !ready.screenModel.mapOpen else { return .ignored }
                host.post(.boostToggleRequested)
                return .handled
            }
            .onChange(of: ready.screenModel.boost) { old, new in
                guard let text = UserFacingText.boostAnnouncement(from: old, to: new) else { return }
                AccessibilityNotification.Announcement(text).post()
            }
            // A new text size needs new pause HUD textures, built here and swapped in by the loop
            // (033 FR-006). A failed rebuild keeps the old ones.
            .onChange(of: dynamicTypeSize) { _, size in
                updateJumpHUD(ready, dynamicTypeSize: size)
                do throws(RendererError) {
                    let textures = try ready.renderer.pauseHUDBuilder
                        .textures(PauseHUDBitmaps.images(dynamicTypeSize: size))
                    host.post(.pauseHUDChanged(textures))
                } catch {
                    // Not `RendererFailureReporter`: the renderer works, and it asserts in Debug.
                    Logger(subsystem: "com.swiftsky.app", category: "renderer")
                        .error("pause HUD not rebuilt: \(error.diagnosticCode, privacy: .public)")
                }
            }
            // The jump fuel plate, rebuilt for every new status; a refusal is announced (SKY-116).
            .onChange(of: ready.screenModel.jumpStatus) { old, status in
                updateJumpHUD(ready, dynamicTypeSize: dynamicTypeSize)
                if let rejection = status?.rejection, status?.rejectionCount != old?.rejectionCount {
                    AccessibilityNotification.Announcement(UserFacingText.jumpRejection(rejection)).post()
                }
            }
            .onKeyPress(keys.emergencyJump, phases: .down) { _ in
                guard !ready.screenModel.mapOpen else { return .ignored }
                host.post(.emergencyJumpRequested(reduceMotion: reduceMotion))
                return .handled
            }
            // `j` flies the plotted route (SKY-56); the logic refuses it without one. Ignored while docked, so
            // a key never undocks from behind a screen.
            .onKeyPress(keys.jump) {
                guard !ready.screenModel.mapOpen, !ready.screenModel.isDocked else { return .ignored }
                host.post(.jumpRequested(reduceMotion: reduceMotion))
                return .handled
            }

            #if SWIFTSKY_INSTRUMENTATION
            .onKeyPress(keys.debugHit, phases: .down) { _ in
                guard ready.debugShieldClass != nil, !ready.screenModel.mapOpen else { return .ignored }
                host.post(.debugShields(.hit))
                return .handled
            }
            .onKeyPress(keys.debugRegenerate, phases: .down) { _ in
                guard ready.debugShieldClass != nil, !ready.screenModel.mapOpen else { return .ignored }
                host.post(.debugShields(.regenerate))
                return .handled
            }
            .onKeyPress(keys.debugFire, phases: .down) { _ in
                guard ready.debugGun.isOn, !ready.screenModel.mapOpen else { return .ignored }
                host.post(.debugGunToggled)
                return .handled
            }
            #endif

            // The docked screen over the surface (027 FR-001, FR-002, contracts C1, C2, C9,
            // research R1): a plain conditional opaque layer — never a modal presentation, no
            // presentation state of its own. The view exists exactly while the model's `isDocked`
            // says so, and no other code shows, hides or dismisses it: only a published
            // snapshot's flag closes the screen. The same body re-evaluation carries the
            // surface's hidden flag above (025 FR-014's mechanism, consumed not rebuilt), and
            // the layer is the input isolation (C9, R8): taps and clicks land on it and the
            // surface's recognizers receive nothing while it exists — no filtering code. The
            // host reads `isDocked` only, so a data publish while open re-renders nothing here
            // (M1, M2).
            .overlay {
                if ready.screenModel.isDocked {
                    DockedScreen(
                        model: ready.screenModel,
                        poster: { [host] event in host.post(event) }
                    )
                    // Covered by the market, it stays in the hierarchy but out of reach: neither
                    // assistive technology nor the keyboard can press Leave from behind the market
                    // (028 contracts/market-screen.md C10).
                    .disabled(ready.screenModel.marketOpen || ready.screenModel.mapOpen)
                    .accessibilityHidden(ready.screenModel.marketOpen || ready.screenModel.mapOpen)
                }
            }
            // The market screen over the docked screen (028 FR-012, contracts/market-screen.md
            // C6, C10, C11; 027's overlay pattern): a second plain conditional layer, above the
            // docked screen's, shown exactly while the model's published `marketOpen` says so —
            // and nothing else shows, hides or dismisses it. The docked screen beneath stays in
            // the hierarchy the whole time (its own flag untouched), so the market's Back returns
            // to it; an undock clears both flags in the state, the one publish closes both, and
            // no screen outlives its docking (C11). The same body re-evaluation carries the
            // surface's hidden flag above — the market's open state joined the `screenOpen`
            // argument, so the surface beneath stays hidden from VoiceOver while any screen is
            // open, driven by the same open-state fields (025 FR-014's rule, unchanged); and
            // this layer is the input isolation above it (027 C9): the surface's recognizers
            // receive nothing while it exists.
            .overlay {
                if ready.screenModel.marketOpen {
                    MarketScreen(
                        model: ready.screenModel,
                        poster: { [host] event in host.post(event) }
                    )
                    .disabled(ready.screenModel.mapOpen)
                    .accessibilityHidden(ready.screenModel.mapOpen)
                }
            }
            // The galaxy map over everything (SKY-56), shown exactly while the published `mapOpen` says so.
            // Its opaque cover takes all taps and clicks.
            .overlay {
                if ready.screenModel.mapOpen {
                    GalaxyMapScreen(
                        model: ready.screenModel,
                        poster: { [host] event in host.post(event) }
                    )
                }
            }

        case .failure(let error):
            RendererFailureNotice(error: error) {
                Self.quit()
            }
        }
    }

    /// The jump fuel plate's lines (SKY-116), `nil` before the first status.
    private func jumpLines(_ ready: Setup) -> [String]? {
        #if os(macOS)
        let jumpKey: String? = keys.jump.character.uppercased()
        let emergencyKey: String? = keys.emergencyJump.character.uppercased()
        let mapKey: String? = keys.map.character.uppercased()
        #else
        let jumpKey: String? = nil
        let emergencyKey: String? = nil
        let mapKey: String? = nil
        #endif
        return ready.screenModel.jumpStatus?.lines(jumpKey: jumpKey, emergencyKey: emergencyKey, mapKey: mapKey) { index in
            ready.galaxy?.systems[index].system.name ?? ""
        }
    }

    /// Builds the plate and hands it to the loop. A failed build keeps the old one.
    private func updateJumpHUD(_ ready: Setup, dynamicTypeSize: DynamicTypeSize) {
        guard let lines = jumpLines(ready) else { return }
        do throws(RendererError) {
            let plate = PauseHUDBitmaps.jumpPlate(lines: lines, dynamicTypeSize: dynamicTypeSize)
            host.post(.jumpHUDChanged(try ready.renderer.pauseHUDBuilder.texture(plate)))
        } catch {
            Logger(subsystem: "com.swiftsky.app", category: "renderer")
                .error("jump fuel plate not rebuilt: \(error.diagnosticCode, privacy: .public)")
        }
    }

    /// Device and renderer — everything that can fail, resolved before the loop exists.
    struct Setup {
        let device: any MTLDevice
        let renderer: Renderer

        /// The screen model (025 FR-007, contract C11, research R6): the publish channel's
        /// main-thread landing, created once in `buildSetup()` and carried here to both of its
        /// consumers — the loop (which hops published snapshots into it) and the screens (which
        /// read it). One model per surface host; no singleton, no global (001 FR-015). `@MainActor`
        /// isolation makes the reference `Sendable` (001 FR-030), so `Setup` — already main-thread
        /// by construction — carries it without ceremony.
        let screenModel: ScreenModel

        /// The launch system (024 FR-008, contract C20): the bundled file's first system, loaded once
        /// by `buildSetup()` in every build — plain Release included, because every build draws
        /// bodies (024 contract C32). `nil` when the load failed: the game runs with none.
        var galaxy: GalaxyMap?

        /// The station market (028 FR-001, contracts/market-data.md C1, C6, research R2): the
        /// launch — drawn — system's stations' price tables, loaded once by `buildSetup()` in
        /// every build — plain Release included, because the market is the mechanism, not a
        /// debug aid (unlike the commodity *names* below) — and handed to the frame loop at
        /// construction, immutable for the whole session (fixed prices, spec FR-001). `nil`
        /// when the load failed: the game runs without a market — Trade opens nothing (C3).
        var marketData: StationMarketData?

        /// Where the game is saved (032), and the commodity list a save is read against. No store
        /// when the galaxy or the commodity list failed to load, or under `--no-save`.
        var saveStore: SaveStore?
        var commodities: CommodityList?

        #if SWIFTSKY_INSTRUMENTATION
        /// The commodity names in slot-index order (025 R9, contract C28): loaded once in
        /// `buildSetup()` for the overlay's cargo lines, which key into the list by the snapshot's
        /// slot index. (025's verification screen — the list's second consumer — is retired with
        /// 027's docked screen; the hold returns as specs/028's market data.) Empty when the list
        /// failed to load; the overlay shows `?` for names.
        var commodityNames: [String] = []

        /// The commodity ids in list order (028 trade.md C16, research R8): the trade log lines'
        /// commodity field, handed to the frame loop beside the names — instrumented builds
        /// only, because only they write the lines (trade.md C17). Empty when the list failed
        /// to load; the lines then fall back to the commodity index.
        var commodityIDs: [String] = []

        /// `--debug-docked` (and its quiet twin) makes the simulation **start docked** (027
        /// FR-011, contract D1): the docked-state transition applied at the dockable body nearest
        /// the ship's launch position, handed to the loop when it is created — bypassing only
        /// 026's docking condition, never the channel. After that the screen, its data and its
        /// intents behave exactly as a real docking's.
        var debugStartDocked = false

        /// `--debug-docked-quiet` suppresses the loop's channel entirely (025 C31, research R10):
        /// the model is created docked to match, so the open screen is measurable apart from the
        /// publishing's cost (SKY-91's A/B method) — unchanged in meaning from 025 FR-012 (027
        /// D2).
        var debugScreenChannelSuppressed = false

        /// `--debug-shields`: the shield class a new game starts with, and whether the debug keys work
        /// (SKY-120).
        var debugShieldClass: ShieldClass?

        /// `--debug-jump-fuel`: the fuel a new game starts with (SKY-116).
        var debugJumpFuel: Int?

        /// `--debug-chart`: the chart a new game starts with (SKY-56).
        var debugChart: GalaxyChart?

        /// `--debug-gun`: whether there is a target ship ahead and the debug key works (SKY-60).
        var debugGun = DebugGunOption(arguments: [])

        /// `--debug-hostile`: whether a hostile raider spawns ahead of the ship (SKY-63).
        var debugHostile = DebugHostileOption(arguments: [])

        /// `--debug-ship-spin`, handed to the loop when it is created (007 FR-013).
        var debugShipSpin = false

        /// `--no-interpolation`, handed to the loop when it is created (013 FR-008).
        var debugNoInterpolation = false
        #endif
    }

    /// Owns the loop's lifetime across SwiftUI view-struct recreations.
    ///
    /// A `View` is a value recreated on every state change, so the loop cannot live in it directly.
    /// This reference type is held in `@State` and outlives those recreations, which is what makes the
    /// `onDisappear` drain reliable rather than racy.
    ///
    /// It also owns the one-time renderer construction, so that `body` has a resolved result to switch
    /// on from its very first evaluation and never needs a placeholder branch to draw.
    final class LoopHost {
        /// Built once, on first access from `body`. Discarded `LoopHost` instances from view-struct
        /// recreation never touch it, so laziness keeps them free.
        ///
        /// `@MainActor` on the property alone — not the whole class — is what keeps
        /// contracts/frame-loop.md's "renderer constructed on the main thread before the loop starts"
        /// a compiler-checked fact rather than a comment, while leaving `post(_:)` callable from the
        /// nonisolated surface-event closure.
        @MainActor
        lazy var setup: Result<Setup, RendererError> = GameSurfaceView.buildSetup()

        private var loop: FrameLoop?

        /// Saves when the app goes to the background (iOS) or becomes inactive (macOS), installed
        /// by `start` and removed by `stopAndDrain` (032 FR-010).
        private var saveObserver: NSObjectProtocol?

        #if os(macOS)
        /// The app-termination observer, installed by `start` and removed by `stopAndDrain` (SKY-97).
        /// On macOS closing the window terminates the app (FR-006d), and
        /// `NSApplication.willTerminateNotification` is the last callback before exit, so the FR-032
        /// drain is posted from it — through the same event path as every other surface event.
        private var terminateObserver: NSObjectProtocol?
        #endif

        /// Explicit and `nonisolated` because the synthesised initialiser would otherwise inherit
        /// `setup`'s main-actor isolation, which `@State`'s nonisolated initial value cannot satisfy.
        /// Only the lazy *access* needs the main actor; allocating an empty host does not.
        nonisolated init() {}

        func start(_ setup: Setup, layer: CAMetalLayer) {
            guard loop == nil else { return }
            // Read at every start, so a surface that reappears gets the newest save (032 FR-014).
            let (initialState, writer) = Self.restore(setup)
            // The instrumented build's construction carries the start-docked launch condition too
            // (027 FR-011, contract D1) and the commodity ids the trade log lines resolve
            // through (028 trade.md C16); the plain build's carries the model alone. The split is
            // a compile-time fact, not a runtime flag: the plain signature has no trace of the
            // debug arguments (FR-012). The market data rides in both, beside the launch system
            // (028 FR-001).
            #if SWIFTSKY_INSTRUMENTATION
            var debugState = Self.debugInitialState(setup) ?? initialState
            if setup.debugGun.isOn { DebugGunOption.addTarget(to: &debugState) }
            if setup.debugHostile.isOn { DebugHostileOption.addHostile(to: &debugState) }
            let created = FrameLoop(
                renderer: setup.renderer,
                layer: layer,
                galaxy: setup.galaxy,
                marketData: setup.marketData,
                screenModel: setup.screenModel,
                initialState: debugState,
                writer: writer,
                commodityIDs: setup.commodityIDs,
                startDocked: setup.debugStartDocked
            )
            created.debugShipSpin = setup.debugShipSpin
            created.debugNoInterpolation = setup.debugNoInterpolation
            created.debugScreenChannelSuppressed = setup.debugScreenChannelSuppressed
            #else
            let created = FrameLoop(
                renderer: setup.renderer,
                layer: layer,
                galaxy: setup.galaxy,
                marketData: setup.marketData,
                screenModel: setup.screenModel,
                initialState: initialState,
                writer: writer
            )
            #endif
            loop = created
            created.start()
            #if os(macOS)
            let saveMoment = NSApplication.didResignActiveNotification
            #else
            let saveMoment = UIApplication.didEnterBackgroundNotification
            #endif
            // Synchronous (queue: nil): posted on the main thread, which `saveNow` blocks while it saves.
            saveObserver = NotificationCenter.default.addObserver(
                forName: saveMoment,
                object: nil,
                queue: nil
            ) { [weak created] _ in created?.saveNow() }
            #if os(macOS)
            // Synchronous (queue: nil) on purpose: the notification is posted on the main thread and
            // the process exits right after, so an async main-queue block could arrive too late to drain.
            // Captures the loop itself, not the host: `FrameLoop` is `@unchecked Sendable`, so the
            // `@Sendable` observer closure stays warning-free (SC-015).
            terminateObserver = NotificationCenter.default.addObserver(
                forName: NSApplication.willTerminateNotification,
                object: nil,
                queue: nil
            ) { [weak created] _ in created?.post(.willTerminate) }
            #endif
        }

        #if SWIFTSKY_INSTRUMENTATION
        /// The new game `--debug-shields`, `--debug-gun`, `--debug-jump-fuel`, `--debug-chart` or
        /// `--debug-hostile` asks for, `nil` without any.
        private static func debugInitialState(_ setup: Setup) -> SimulationState? {
            guard setup.debugShieldClass != nil || setup.debugGun.isOn || setup.debugJumpFuel != nil
                || setup.debugHostile.isOn || setup.debugChart != nil
            else { return nil }
            var state = SimulationState(tickCount: 0, ship: Ship(
                shieldClass: setup.debugShieldClass ?? .continuous, weapon: setup.debugGun.weapon
            ))
            if let amount = setup.debugJumpFuel { state.setDebugJumpFuel(amount) }
            if let chart = setup.debugChart { state.chart = chart }
            return state
        }
        #endif

        func post(_ event: SurfaceEvent) {
            loop?.post(event)
        }

        /// A new game with a random seed (SKY-121).
        private static func newGame() -> SimulationState {
            SimulationState(seed: .random(in: .min ... .max))
        }

        /// The state to start from, and the writer unless nothing may be saved (032 FR-014, FR-015).
        private static func restore(_ setup: Setup) -> (SimulationState, SaveWriter?) {
            guard let store = setup.saveStore, let galaxy = setup.galaxy, let commodities = setup.commodities
            else { return (newGame(), nil) }
            let writer = SaveWriter(store: store, galaxy: galaxy, commodities: commodities)
            switch store.load(galaxy: galaxy, commodities: commodities) {
            case .loaded(let state):
                return (state, writer)
            case .newGame(let savingEnabled):
                return (newGame(), savingEnabled ? writer : nil)
            }
        }

        func stopAndDrain() {
            if let saveObserver {
                NotificationCenter.default.removeObserver(saveObserver)
                self.saveObserver = nil
            }
            #if os(macOS)
            if let terminateObserver {
                NotificationCenter.default.removeObserver(terminateObserver)
                self.terminateObserver = nil
            }
            #endif
            loop?.stopAndDrain()
            loop = nil
        }
    }

    /// `@MainActor` because it constructs main-actor-isolated objects (`ScreenModel`, since 025's
    /// channel) and is only ever called from the main-actor `setup` lazy property — the annotation
    /// makes that a compiler-checked fact rather than a convention (001 FR-030).
    @MainActor
    private static func buildSetup() -> Result<Setup, RendererError> {
        guard let device = MTLCreateSystemDefaultDevice() else {
            let error = RendererError.noGraphicsDevice
            RendererFailureReporter.report(error)
            return .failure(error)
        }

        do {
            let renderer = try Renderer(device: device, pixelFormat: .bgra8Unorm_srgb, textFont: textFont())
            renderer.pauseHUD = try renderer.pauseHUDBuilder.textures(PauseHUDBitmaps.images())
            #if os(iOS)
            renderer.hasPauseButton = true
            #endif

            // The star system, loaded once at launch (024 FR-008, research R4) — deliberately OUTSIDE
            // the instrumentation conditional: every build draws bodies (024 contract C32). A failure
            // is a content bug surfaced by one log line, the commodity precedent's exact shape, and
            // the game runs with no bodies: the empty `DrawnBodies` draws nothing.
            var galaxy: GalaxyMap?
            do {
                galaxy = try GalaxyMap.load()
            } catch {
                Logger(subsystem: "com.swiftsky.app", category: "frame")
                    .error("star system unavailable: \(String(describing: error), privacy: .public)")
            }

            // The station market (028 FR-001, contracts/market-data.md C1, C3, research R2),
            // loaded once right beside the star system — in every build, deliberately outside the
            // instrumentation conditional: the market is the mechanism the trade intents apply
            // against, not a debug aid, so this is not the commodity-names pattern below. The
            // launch — drawn — system's station ids ride along (024's ids, resolved from the
            // loaded bodies where `kind == .station`): other systems' stations need no market
            // until jumping exists (market-data.md C1). A failure is a content bug surfaced by
            // one log line, the star system's exact precedent, and the game runs without a
            // market: the frame loop's empty degradation opens nothing — no crash, no partial
            // prices (C3).
            var marketData: StationMarketData?
            do {
                let stationIDs = galaxy?.systems.first?.system.bodies
                    .filter { $0.kind == .station }
                    .map(\.id) ?? []
                marketData = try StationMarketData.load(stationIDs: stationIDs)
            } catch {
                Logger(subsystem: "com.swiftsky.app", category: "frame")
                    .error("station market unavailable: \(String(describing: error), privacy: .public)")
            }

            // The commodity list, loaded once in every build (028 contracts/market-screen.md C12,
            // seam T002(b)): the market is the mechanism, not a debug aid, and the screen model
            // holds the list for the market screen's row names — so the load sits beside the star
            // system and the market, deliberately outside the instrumentation conditional
            // (unlike the overlay-only *names* below, which now read from this same value). A
            // failure is a content bug surfaced by one log line, the commodity precedent's exact
            // shape: the model gets `nil`, so the market screen has no row names — and the market
            // data cannot have loaded without the list either (its loader validates against it),
            // so Trade opens nothing and the degradation is total, never half-priced (C3).
            var commodityList: CommodityList?
            do {
                commodityList = try CommodityList.load()
            } catch {
                Logger(subsystem: "com.swiftsky.app", category: "frame")
                    .error("commodity list unavailable: \(String(describing: error), privacy: .public)")
            }

            // The screen model (025 FR-007, contract C11, research R6): created once here, beside
            // every other one-time device-shaped object, and carried on `Setup` to both the loop
            // (the publish hop's landing) and the screens. Created undocked with a closed market
            // in every build (C15): the single exception is quiet mode's initially-docked creation,
            // which matches the same initial condition `--debug-docked-quiet` gives the simulation
            // (R10) — instrumented builds only, like the argument that triggers it (FR-012). The
            // commodity list rides in at construction (028 C12): immutable, main-thread, the one
            // place the market screen's row names resolve from.
            #if SWIFTSKY_INSTRUMENTATION
            let dockedOption = DebugDockedOption(arguments: ProcessInfo.processInfo.arguments)
            let screenModel = ScreenModel(
                initiallyDocked: dockedOption.quiet, commodities: commodityList, galaxy: galaxy
            )
            #else
            let screenModel = ScreenModel(commodities: commodityList, galaxy: galaxy)
            #endif

            #if SWIFTSKY_INSTRUMENTATION
            let arguments = ProcessInfo.processInfo.arguments
            let debugMode = DebugTextMode(arguments: arguments)
            renderer.debugTextPattern = debugMode.pattern
            renderer.debugOverlay = debugMode.overlay
            // The commodity names and ids, derived from the list loaded above (025 R9, contract
            // C28; 028 trade.md C16): the overlay's cargo lines, keyed by slot index, and the
            // trade log lines' commodity field, keyed by list index. (025's verification screen —
            // the names' second consumer — is retired with 027's docked screen; the hold returns
            // as the market screen's data, which reads the list from the model, not from here.)
            // A missing or bad commodities.json is logged once at the load above; the overlay and
            // the log lines then show `?` / the honest index, as a missing list always did.
            let commodityNames: [String] = commodityList?.commodities.map(\.name) ?? []
            let commodityIDs: [String] = commodityList?.commodities.map(\.id) ?? []
            if debugMode == .overlay {
                // The body names reach the overlay the way the commodity names do (026 contract
                // C17): loaded once here on the launch path, encoded once at construction. The
                // docked order line writes the docked body's name from this table — Cradle — and
                // a missing or failed system load leaves `?`, as the cargo lines do for a missing
                // list. The overlay reads nothing else from the system; the drawn bodies come to
                // it per frame as ever (024 C17–C19).
                let overlay = DebugOverlay(
                    commodityNames: commodityNames,
                    bodyNames: galaxy?.systems.first?.system.bodies.map(\.name) ?? []
                )
                overlay.showsCargo = DebugCargoOption(arguments: arguments).showsCargo
                renderer.debugOverlay = overlay
            }
            let shipOptions = DebugShipOptions(arguments: arguments)
            renderer.drawsShip = !shipOptions.hidesShip
            renderer.drawsWorldGrid = DebugWorldGridOption(arguments: arguments).draws
            renderer.drawsBodies = !DebugBodiesOption(arguments: arguments).hidesBodies
            renderer.drawsBackground = !DebugBackgroundOption(arguments: arguments).hidesBackground
            renderer.drawsPauseHUD = !DebugPauseHUDOption(arguments: arguments).hidesPauseHUD
            var setup = Setup(device: device, renderer: renderer, screenModel: screenModel)
            setup.galaxy = galaxy
            setup.marketData = marketData
            let saveOption = DebugSaveOption(arguments: arguments)
            setup.commodities = commodityList
            if !saveOption.disablesSave {
                setup.saveStore = saveStore(galaxy: galaxy, commodities: commodityList)
            }
            // Once, at launch (032 FR-017). A failed reset, logged by the store, turns saving off.
            if saveOption.resetsSave, (try? setup.saveStore?.reset()) == nil { setup.saveStore = nil }
            setup.commodityNames = commodityNames
            setup.commodityIDs = commodityIDs
            // `--debug-docked` docks the simulation at launch — the dockable body nearest the
            // ship's launch position (027 FR-011, contract D1); its quiet twin sets the same
            // initial condition and, besides it, the channel's suppression and the
            // docked-model creation above (025 C31, research R10; 027 D2).
            setup.debugStartDocked = dockedOption.docked || dockedOption.quiet
            setup.debugScreenChannelSuppressed = dockedOption.quiet
            setup.debugShieldClass = DebugShieldsOption(arguments: arguments).shieldClass
            setup.debugJumpFuel = DebugJumpFuelOption(arguments: arguments).amount
            setup.debugChart = DebugChartOption(arguments: arguments).chart
            setup.debugGun = DebugGunOption(arguments: arguments)
            setup.debugHostile = DebugHostileOption(arguments: arguments)
            setup.debugShipSpin = shipOptions.spins
            setup.debugNoInterpolation = !shipOptions.interpolates
            if DebugMainStall(arguments: arguments).isRequested {
                DebugMainStall.schedule()
            }
            return .success(setup)
            #else
            var setup = Setup(device: device, renderer: renderer, screenModel: screenModel)
            setup.galaxy = galaxy
            setup.marketData = marketData
            setup.commodities = commodityList
            setup.saveStore = saveStore(galaxy: galaxy, commodities: commodityList)
            return .success(setup)
            #endif
        } catch let error as RendererError {
            RendererFailureReporter.report(error)
            return .failure(error)
        } catch {
            let wrapped = RendererError.pipelineStateCreationFailed(underlying: error.localizedDescription)
            RendererFailureReporter.report(wrapped)
            return .failure(wrapped)
        }
    }

    /// The save store, in Application Support/bundle identifier (032 FR-009). `nil` without the
    /// data a save is read against, so no file is ever judged by a half-loaded game.
    private static func saveStore(galaxy: GalaxyMap?, commodities: CommodityList?) -> SaveStore? {
        guard galaxy != nil, commodities != nil,
              let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
        else { return nil }
        let folder = Bundle.main.bundleIdentifier ?? "com.swiftsky.app"
        return SaveStore(directory: support.appendingPathComponent(folder, isDirectory: true))
    }

    /// The 13-point system monospaced font, for the renderer's text (002 FR-002, FR-007).
    ///
    /// Resolved here because the system's monospaced *design* is only reachable through AppKit and
    /// UIKit — Core Text alone offers the user's fixed-pitch font, which is user-configurable and not
    /// the same face (002 research.md R1). Both font classes are toll-free bridged to `CTFont`, so the
    /// rendering layer receives it without importing either framework.
    private static func textFont() -> CTFont {
        #if os(macOS)
        NSFont.monospacedSystemFont(ofSize: 13, weight: .regular) as CTFont
        #else
        UIFont.monospacedSystemFont(ofSize: 13, weight: .regular) as CTFont
        #endif
    }

    private static func quit() {
        #if os(macOS)
        NSApplication.shared.terminate(nil)
        #else
        // iOS has no sanctioned programmatic quit. The notice is the terminal state; the user dismisses
        // the app themselves.
        exit(0)
        #endif
    }
}

#if SWIFTSKY_INSTRUMENTATION

/// Which debug text to draw, from the launch arguments (002 FR-015, FR-015a, research.md R9; 003
/// FR-001, FR-011, FR-012, research.md R7).
///
/// Debug and instrumented Release builds only. In plain Release this type and the parsing do not exist,
/// so no launch argument can put text on screen (002 SC-006, 003 SC-005). Double-dash arguments, so
/// AppKit's `-Key value` argument domain never reads them and nothing persists between launches.
///
/// The live overlay is the default. `--no-debug-overlay` turns it off, leaving the background with
/// the ship on it. Add `--no-ship` (`DebugShipOptions`), `--no-bodies` and `--no-background` for the
/// uniformly black surface that 001's and 002's visible-output checks expect (also `--no-pause-hud`). Either test-string argument replaces the
/// overlay, because both draw in the same corner and the fill needs the whole text capacity.
enum DebugTextMode: Equatable {
    case overlay
    case none
    case testString
    case fill

    static let testStringArgument = "--debug-text"
    static let fillArgument = "--debug-text-fill"
    static let noOverlayArgument = "--no-debug-overlay"

    /// Precedence: `--debug-text-fill` > `--debug-text` > `--no-debug-overlay` > the overlay.
    init(arguments: [String]) {
        if arguments.contains(Self.fillArgument) {
            self = .fill
        } else if arguments.contains(Self.testStringArgument) {
            self = .testString
        } else if arguments.contains(Self.noOverlayArgument) {
            self = .none
        } else {
            self = .overlay
        }
    }

    var pattern: DebugTextPattern? {
        switch self {
        case .overlay, .none: nil
        case .testString: DebugTextPattern(mode: .testString)
        case .fill: DebugTextPattern(mode: .fill)
        }
    }

    var overlay: DebugOverlay? {
        self == .overlay ? DebugOverlay() : nil
    }
}

/// The save switches, from the launch arguments (032 FR-017). Debug and instrumented Release builds
/// only, like `DebugTextMode`.
///
/// The arguments that start the game in a contrived state imply `--no-save`, which wins over
/// `--reset-save`.
struct DebugSaveOption: Equatable {
    static let noSaveArgument = "--no-save"
    static let resetArgument = "--reset-save"

    let disablesSave: Bool
    let resetsSave: Bool

    init(arguments: [String]) {
        let docked = DebugDockedOption(arguments: arguments)
        disablesSave = arguments.contains(Self.noSaveArgument)
            || docked.docked
            || docked.quiet
            || DebugShipOptions(arguments: arguments).spins
            || DebugShieldsOption(arguments: arguments).shieldClass != nil
            || DebugJumpFuelOption(arguments: arguments).amount != nil
            || DebugChartOption(arguments: arguments).chart != nil
            || DebugGunOption(arguments: arguments).isOn
            || DebugHostileOption(arguments: arguments).isOn
        resetsSave = arguments.contains(Self.resetArgument) && !disablesSave
    }
}

/// The ship switches, from the launch arguments (007 FR-013–FR-015, research R9).
///
/// Debug and instrumented Release builds only, like `DebugTextMode`: in plain Release this type, its
/// parsing and both strings do not exist, so a Release build always draws the ship, interpolated, and
/// never spins it. The switches are independent of each other and of the text arguments.
struct DebugShipOptions: Equatable {
    /// `--debug-ship-spin`: every tick gets a full counter-clockwise turn and no thrust, so the ship turns
    /// in place at its top rate — the only way to see it rotate before orders exist.
    var spins: Bool

    /// `--no-ship`: the ship is not drawn. With `--no-debug-overlay` the surface is uniformly black again,
    /// so the earlier black-surface checks still apply. The simulation is untouched.
    var hidesShip: Bool

    /// `false` for `--no-interpolation`: the ship is drawn at its latest tick's pose instead of between
    /// its last two ticks, so the stepping that interpolation removes can be compared (013 FR-008).
    var interpolates: Bool

    static let spinArgument = "--debug-ship-spin"
    static let noShipArgument = "--no-ship"
    static let noInterpolationArgument = "--no-interpolation"

    init(arguments: [String]) {
        spins = arguments.contains(Self.spinArgument)
        hidesShip = arguments.contains(Self.noShipArgument)
        interpolates = !arguments.contains(Self.noInterpolationArgument)
    }
}

/// `--no-debug-cargo` (022 contract C4): the overlay's cargo lines are left out and every other line is
/// unchanged. On by default. Debug and instrumented Release builds only, like the other debug arguments:
/// in plain Release the type and its string do not exist.
struct DebugCargoOption: Equatable {
    static let noCargoArgument = "--no-debug-cargo"

    var showsCargo: Bool

    init(arguments: [String]) {
        showsCargo = !arguments.contains(Self.noCargoArgument)
    }
}

/// `--debug-main-stall` (012 research R8, contract C5): once, 5 seconds after setup, the main thread spins
/// for 50 ms, so the main-thread stall figures can be seen to catch a known stall (012 SC-002).
///
/// A spin on the clock, not a sleep, so the thread is unambiguously busy. Debug and instrumented Release
/// builds only, like the other `--debug-*` arguments.
struct DebugMainStall: Equatable {
    static let argument = "--debug-main-stall"
    static let delaySeconds = 5.0
    static let stallSeconds = 0.050

    var isRequested: Bool

    init(arguments: [String]) {
        isRequested = arguments.contains(Self.argument)
    }

    static func schedule() {
        DispatchQueue.main.asyncAfter(deadline: .now() + delaySeconds) {
            let end = CACurrentMediaTime() + stallSeconds
            while CACurrentMediaTime() < end {}
        }
    }
}

/// `--debug-world-grid` (023 FR-009, contracts C20, C21): a faint grid fixed to the world, so movement is
/// visible in instrumented builds while the camera follows the ship. Off by default; without the argument
/// the surface is as before (023 contract C21). Debug and instrumented Release builds only, like the other
/// debug arguments: in plain Release this type, its parsing and its string do not exist, so the argument
/// has no effect there (023 contract C22, 001 check 27). Independent of every other debug argument.
struct DebugWorldGridOption: Equatable {
    static let argument = "--debug-world-grid"

    var draws: Bool

    init(arguments: [String]) {
        draws = arguments.contains(Self.argument)
    }
}

/// `--debug-docked` / `--debug-docked-quiet` (025 FR-012, contracts C30–C31; 027 FR-011,
/// contracts D1–D2, research R9/R10, R6): the docked screen's two launch arguments, re-pointed at
/// the real docked screen when 027 retires 025's verification screen (027 FR-011 — never a second
/// screen). `--debug-docked` makes the simulation **start docked**: the docked-state transition
/// applied at the dockable body nearest the ship's launch position, bypassing only 026's docking
/// condition, never the channel (D1) — after which the screen, its data and its intents behave
/// exactly as a real docking's; `--debug-docked-quiet` sets the same initial condition and,
/// besides it, suppresses the loop's publish channel and creates the model docked (C15's
/// exception), so the open screen's cost is measurable apart from the publishing's (SKY-91's A/B
/// method).
///
/// Debug and instrumented Release builds only, following `--debug-world-grid`'s rules exactly: in
/// plain Release this type, its parsing and both strings do not exist, so neither argument has any
/// effect there (FR-012, 001 check 27). Each is independent of the other — both together is the
/// quiet mode plus an initial condition it already sets — and of every other debug argument.
struct DebugDockedOption: Equatable {
    static let dockedArgument = "--debug-docked"
    static let quietArgument = "--debug-docked-quiet"

    /// `--debug-docked`: the simulation starts docked at the nearest dockable body (D1).
    var docked: Bool

    /// `--debug-docked-quiet`: the same, plus the channel fully suppressed (D2, C31).
    var quiet: Bool

    init(arguments: [String]) {
        docked = arguments.contains(Self.dockedArgument)
        quiet = arguments.contains(Self.quietArgument)
    }
}

/// `--no-background` (SKY-35): plain black is drawn instead of the space image, so that with `--no-ship`,
/// `--no-bodies` and `--no-debug-overlay` the surface is uniformly black for the checks that expect it.
/// Debug and instrumented Release builds only, like the other debug arguments.
struct DebugBackgroundOption: Equatable {
    static let argument = "--no-background"

    var hidesBackground: Bool

    init(arguments: [String]) {
        hidesBackground = arguments.contains(Self.argument)
    }
}

/// `--no-bodies` (024 FR-016, contracts C30–C32): the star system's bodies are not drawn, so that with
/// `--no-ship` and `--no-debug-overlay` the surface is the uniformly black one 001's and 002's
/// visible-output checks expect. On by default, like the ship; only the argument hides them — the
/// simulation is untouched. It follows `--no-ship`'s rules exactly (007 FR-014, FR-015): Debug and
/// instrumented Release builds only; in plain Release neither this type, its parsing nor its string
/// exists, and bodies are always drawn (024 contract C32). Independent of every other debug argument.
struct DebugBodiesOption: Equatable {
    static let argument = "--no-bodies"

    var hidesBodies: Bool

    init(arguments: [String]) {
        hidesBodies = arguments.contains(Self.argument)
    }
}

/// `--no-pause-hud` (033 research R6): neither the "Paused" label nor the iOS button is drawn, so the
/// checks that count draws or expect a black surface still hold. The pause itself is untouched. Debug
/// and instrumented Release builds only, like the other debug arguments.
struct DebugPauseHUDOption: Equatable {
    static let argument = "--no-pause-hud"

    var hidesPauseHUD: Bool

    init(arguments: [String]) {
        hidesPauseHUD = arguments.contains(Self.argument)
    }
}

#endif
