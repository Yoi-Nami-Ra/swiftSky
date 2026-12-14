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
            MetalSurface(device: ready.device) { layer in
                // The loop is created HERE, with the layer that is actually on screen. Creating it
                // earlier against a placeholder layer would leave the display link driving an
                // offscreen surface — a bug indistinguishable from success, since both render black.
                host.start(ready, layer: layer)
                return { [host] event in host.post(event) }
            }
            // Fill the screen edge to edge, including under the safe-area insets, on iOS (FR-003).
            .ignoresSafeArea()

        case .failure(let error):
            RendererFailureNotice(error: error) {
                Self.quit()
            }
        }
    }

    /// Device and renderer — everything that can fail, resolved before the loop exists.
    struct Setup {
        let device: any MTLDevice
        let renderer: Renderer

        /// The launch system (024 FR-008, contract C20): the bundled file's first system, loaded once
        /// by `buildSetup()` in every build — plain Release included, because every build draws
        /// bodies (024 contract C32). `nil` when the load failed: the game runs with none.
        var launchSystem: StarSystem?

        #if SWIFTSKY_INSTRUMENTATION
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
            let created = FrameLoop(
                renderer: setup.renderer,
                layer: layer,
                launchSystem: setup.launchSystem
            )
            #if SWIFTSKY_INSTRUMENTATION
            created.debugShipSpin = setup.debugShipSpin
            created.debugNoInterpolation = setup.debugNoInterpolation
            #endif
            loop = created
            created.start()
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

        func post(_ event: SurfaceEvent) {
            loop?.post(event)
        }

        func stopAndDrain() {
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

    private static func buildSetup() -> Result<Setup, RendererError> {
        guard let device = MTLCreateSystemDefaultDevice() else {
            let error = RendererError.noGraphicsDevice
            RendererFailureReporter.report(error)
            return .failure(error)
        }

        do {
            let renderer = try Renderer(device: device, pixelFormat: .bgra8Unorm_srgb, textFont: textFont())

            // The star system, loaded once at launch (024 FR-008, research R4) — deliberately OUTSIDE
            // the instrumentation conditional: every build draws bodies (024 contract C32). A failure
            // is a content bug surfaced by one log line, the commodity precedent's exact shape, and
            // the game runs with no bodies: the empty `DrawnBodies` draws nothing.
            var launchSystem: StarSystem?
            do {
                launchSystem = try StarSystemList.load().systems.first
            } catch {
                Logger(subsystem: "com.swiftsky.app", category: "frame")
                    .error("star system unavailable: \(String(describing: error), privacy: .public)")
            }

            #if SWIFTSKY_INSTRUMENTATION
            let arguments = ProcessInfo.processInfo.arguments
            let debugMode = DebugTextMode(arguments: arguments)
            renderer.debugTextPattern = debugMode.pattern
            renderer.debugOverlay = debugMode.overlay
            if debugMode == .overlay {
                // The commodity names for the overlay's cargo lines. A missing or bad commodities.json is
                // logged once, here, and the overlay shows `?` for names; a missing resource bundle stops
                // the process in `Bundle.module` (022 research R5).
                var names: [String] = []
                do {
                    names = try CommodityList.load().commodities.map(\.name)
                } catch {
                    Logger(subsystem: "com.swiftsky.app", category: "frame")
                        .error("commodity list unavailable: \(String(describing: error), privacy: .public)")
                }
                let overlay = DebugOverlay(commodityNames: names)
                overlay.showsCargo = DebugCargoOption(arguments: arguments).showsCargo
                renderer.debugOverlay = overlay
            }
            let shipOptions = DebugShipOptions(arguments: arguments)
            renderer.drawsShip = !shipOptions.hidesShip
            renderer.drawsWorldGrid = DebugWorldGridOption(arguments: arguments).draws
            renderer.drawsBodies = !DebugBodiesOption(arguments: arguments).hidesBodies
            var setup = Setup(device: device, renderer: renderer)
            setup.launchSystem = launchSystem
            setup.debugShipSpin = shipOptions.spins
            setup.debugNoInterpolation = !shipOptions.interpolates
            if DebugMainStall(arguments: arguments).isRequested {
                DebugMainStall.schedule()
            }
            return .success(setup)
            #else
            var setup = Setup(device: device, renderer: renderer)
            setup.launchSystem = launchSystem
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
/// The live overlay is the default. `--no-debug-overlay` turns it off, leaving the black surface with
/// the ship on it. Add `--no-ship` (`DebugShipOptions`) for the uniformly black surface that 001's and
/// 002's visible-output checks expect. Either test-string argument replaces the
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

#endif
