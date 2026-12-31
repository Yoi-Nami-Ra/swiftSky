import CoreText
import Metal
import QuartzCore
import SwiftSkySimulation
import os

/// Draws the visible surface: the space background (SKY-35), the star system's bodies (024), the order
/// overlay (014), the ship at its pose
/// (007), and any text. Owns
/// Metal, the shaders, the colours and the images.
///
/// Knows nothing about windows, views, scenes, or app lifecycle — only a `CAMetalLayer` to present
/// into and a `RenderSurface` describing its size (FR-010, FR-014). That is what lets the same code
/// serve a resizable Mac window and a full-screen iOS surface with no branching.
///
/// Every failure mode lives in `init`. Once a `Renderer` exists it is a working renderer, so the
/// per-frame path has no initialisation errors to handle — only the transient drawable-unavailable
/// case, which is not an error (FR-027a).
public final class Renderer {
    private let device: any MTLDevice
    private let commandQueue: any MTLCommandQueue
    private let quad: FullscreenQuad

    /// The space background's pipeline and texture, built once (SKY-35). A failure is a `RendererError`,
    /// as for the ship.
    private let background: BackgroundSprite

    /// The ship's pipeline and texture, built once (007 FR-011). The ship is part of the game, not an
    /// optional extra, so a failure here is a `RendererError` (007 FR-005), unlike text.
    private let ship: ShipSprite

    /// The hostile ship's texture (SKY-63), from SKY-87's `npc-ship.png`, built once through
    /// the ship's pipeline like the bodies. Part of the game like the ship: a missing or
    /// unreadable bundled copy fails `init`, never a silent fallback to the ship's texture.
    private let npcShipTexture: any MTLTexture

    /// The bodies' three textures and their encode (024 FR-011, contracts C25, C27, research R8).
    /// Part of the game like the ship, drawn in every build — plain Release included (contract C32)
    /// — so a failure here is a `RendererError` too (024 FR-012, contract C28): a load or creation
    /// failure names the image. Built once, through the ship's own pipeline state.
    private let bodyTextures: BodySprites

    /// The order overlay's pipelines, built once (014 FR-013). Gameplay UI, so a failure here is a
    /// `RendererError`, as for the ship.
    private let orderOverlay: OrderOverlayPipelines

    /// The jump transition's fade pipeline, built once (029 FR-006).
    private let jumpFade: JumpFade

    /// Makes the pause HUD's textures, also off the loop thread (033).
    public let pauseHUDBuilder: PauseHUDBuilder

    /// The pause HUD, built by the platform layer: set at setup, then only by the frame loop. `nil`
    /// draws none.
    public var pauseHUD: PauseHUDTextures?

    /// The jump fuel plate (SKY-116), set by the frame loop; `nil` draws none.
    public var jumpHUD: JumpHUDTexture?

    /// Whether the surface has an on-screen pause button (033 FR-007), and with it the map button (SKY-56). Set at setup by the platform
    /// layer, which also takes its taps, while `showsPauseButton(docked:)` says it is drawn.
    public var hasPauseButton = false

    /// The engine flames' pipeline, built once (031 FR-005, SKY-41).
    private let engineFlames: EngineFlames

    /// The off-screen arrow's pipeline, built once (034 FR-004, SKY-40).
    private let offScreenArrow: OffScreenArrow

    /// The shots and hit flashes (SKY-62).
    private let projectileSprites: ProjectileSprites

    /// Whether Reduce Motion is on (031 FR-006): flames hold steady instead of
    /// flickering. Set by the platform layer through a surface event, from the
    /// setting read on the main thread; the renderer never reads it itself.
    public var reduceMotion = false

    /// The GPU side of text, or `nil` if it could not be set up. Text is not essential: a failure is
    /// logged and the renderer carries on without it — it never becomes a `RendererError` (FR-018).
    private let text: TextRenderer?

    /// The one text store for the whole run. Created on the first frame, once the backing scale is
    /// known, and kept; a scale change only replaces its metrics (research.md R8).
    private var textBuffer: TextBuffer?

    /// Set when building or rebuilding the atlas failed. Text stays off for the rest of the run rather
    /// than being retried every frame, and is never shown at the wrong density (FR-018).
    private var textDisabled = false

    /// FR-011 asks for the first overflow in a run to be logged — once, not every frame.
    private var hasReportedOverflow = false

    private static let textLog = Logger(subsystem: "com.swiftsky.app", category: "text")

    /// Whether text can be drawn: set-up succeeded and no atlas build has failed since.
    public var isTextAvailable: Bool { text != nil && !textDisabled }

    #if SWIFTSKY_INSTRUMENTATION
    /// The debug world grid's pipeline, built once (023 FR-009, contract C23). Instrumented builds
    /// only, like everything grid: a creation failure is a `RendererError`, like the quad's and the
    /// ship's and not optional like text's — a debug aid that silently fails makes the feature
    /// unverifiable (023 research R7).
    private let worldGrid: DebugWorldGrid

    /// The debug text to draw, chosen by the platform layer from the launch arguments. Set once, before
    /// the loop starts; `nil` — the default — draws no text, so the surface stays black (FR-015).
    public var debugTextPattern: DebugTextPattern?

    /// The live debug overlay, drawn when no test string is (003 FR-001, FR-012). Set once, before the
    /// loop starts, by the platform layer; `nil` — `--no-debug-overlay` — draws nothing.
    public var debugOverlay: DebugOverlay?

    /// Hands the overlay the frame loop's latest snapshot: the frame statistics and the ship and order at
    /// the same moment. Loop thread only, like `render`; called four times a second, and the overlay
    /// redraws it every frame until the next one (003 FR-006, FR-015; 015 FR-005).
    public func updateDebugOverlay(_ statistics: DebugOverlayStatistics, ship: DebugOverlayShip) {
        debugOverlay?.statistics = statistics
        debugOverlay?.ship = ship
    }

    /// Whether to draw the ship. Set once, before the loop starts, by the platform layer: `false` for
    /// `--no-ship`, so that with `--no-debug-overlay` the surface is uniformly black again and the
    /// 001–003 checks that expect it still apply (007 FR-014). The simulation is unaffected.
    public var drawsShip = true

    /// Whether to draw the debug world grid: the faint world-fixed grid that makes movement visible
    /// while the camera follows the ship. Set once, before the loop starts, by the platform layer:
    /// `true` only for the grid's launch argument, `false` — the default — otherwise (023 FR-009,
    /// contracts C20, C21). Instrumented builds only — in plain Release neither this flag nor the
    /// argument exists, so no launch can put a grid on screen (023 contract C22).
    public var drawsWorldGrid = false

    /// Whether to draw the bodies (024 FR-016, contracts C30–C32). Set once, before the loop starts,
    /// by the platform layer: `false` for `--no-bodies`, so that with `--no-ship` and
    /// `--no-debug-overlay` the surface is the uniformly black one 001's and 002's visible-output
    /// checks expect. The off-screen arrow hides with the bodies (034): it points at the star.
    /// Instrumented builds only — in plain Release neither this flag nor the
    /// argument exists, and bodies are always drawn (contract C32).
    public var drawsBodies = true

    /// Whether to draw the space background (SKY-35). `false` for `--no-background`, which draws the
    /// black quad instead, for the checks that expect a uniformly black surface. Instrumented builds only.
    public var drawsBackground = true

    /// Whether to draw the pause HUD (033) and the jump fuel plate (SKY-116). `false` for `--no-pause-hud`, for the checks that expect
    /// no draw beyond their own or a uniformly black surface. Instrumented builds only.
    public var drawsPauseHUD = true
    #endif

    /// Reused every frame so the draw path does not build one (FR-020).
    private let passDescriptor: MTLRenderPassDescriptor

    /// The most recent tick count handed across the layer boundary.
    ///
    /// Read every frame purely to prove the hand-off carries live state (FR-012a, SC-020). It must
    /// never influence what is drawn — FR-012b — which is why nothing below consults it.
    public private(set) var lastObservedTickCount: UInt64 = 0

    /// Compiles shaders, creates the pipeline states, and allocates the quad geometry and text buffers —
    /// all exactly once (FR-002b, 002 FR-004). The glyph atlas waits for the first frame, where the
    /// backing scale is known.
    ///
    /// - Parameter textFont: the 13-point system monospaced font. Resolved by the platform layer,
    ///   because the system's monospaced design is only reachable through AppKit/UIKit, which this
    ///   layer does not import (002 research.md R1).
    /// - Throws: `RendererError` for every failure of the quad path, each carrying a human-readable
    ///   description for the FR-024 notice and a stable code for the FR-026 diagnostic. Text failures
    ///   never throw (002 FR-018).
    public init(device: any MTLDevice, pixelFormat: MTLPixelFormat, textFont: CTFont) throws {
        self.device = device

        guard let queue = device.makeCommandQueue() else {
            throw RendererError.noGraphicsDevice
        }
        queue.label = "swiftSky.commandQueue"
        self.commandQueue = queue
        self.pauseHUDBuilder = PauseHUDBuilder(device: device, commandQueue: queue)

        // SwiftPM compiles Shaders.metal into default.metallib inside this target's resource bundle.
        guard let library = try? device.makeDefaultLibrary(bundle: Bundle.module) else {
            throw RendererError.shaderLibraryUnavailable
        }

        self.quad = try FullscreenQuad(device: device, library: library, pixelFormat: pixelFormat)
        self.background = try BackgroundSprite(
            device: device, library: library, pixelFormat: pixelFormat, commandQueue: queue
        )
        self.ship = try ShipSprite(
            device: device,
            library: library,
            pixelFormat: pixelFormat,
            commandQueue: queue,
            image: Self.loadShipImage()
        )
        // The bodies' three textures, decoded and built once through the same shared steps
        // (024 FR-011, contract C27) — the ship's pipeline state, no pipeline of their own.
        self.bodyTextures = try BodySprites(
            device: device,
            commandQueue: queue,
            pipelineState: ship.pipelineState
        )
        self.npcShipTexture = try Self.loadNPCShipTexture(device: device, commandQueue: queue)
        self.orderOverlay = try OrderOverlayPipelines(device: device, library: library, pixelFormat: pixelFormat)
        self.jumpFade = try JumpFade(device: device, library: library, pixelFormat: pixelFormat)
        self.engineFlames = try EngineFlames(device: device, library: library, pixelFormat: pixelFormat)
        self.offScreenArrow = try OffScreenArrow(device: device, library: library, pixelFormat: pixelFormat)
        self.projectileSprites = try ProjectileSprites(
            device: device, library: library, pixelFormat: pixelFormat, commandQueue: queue
        )

        #if SWIFTSKY_INSTRUMENTATION
        self.worldGrid = try DebugWorldGrid(device: device, library: library, pixelFormat: pixelFormat)
        #endif

        do {
            self.text = try TextRenderer(device: device, library: library, pixelFormat: pixelFormat, font: textFont)
        } catch {
            Self.textLog.error("text disabled: \(String(describing: error), privacy: .public)")
            self.text = nil
        }

        let descriptor = MTLRenderPassDescriptor()
        // Black clear colour as belt-and-braces only. The quad covers every pixel, so this is never
        // what the user sees — FR-002a requires the draw call, and FR-027 forbids a non-pipeline
        // surface from standing in for one.
        descriptor.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1)
        descriptor.colorAttachments[0].loadAction = .clear
        descriptor.colorAttachments[0].storeAction = .store
        self.passDescriptor = descriptor
    }

    /// Draws and presents one frame into an already-acquired drawable.
    ///
    /// The drawable is supplied by the caller rather than acquired here. `CAMetalDisplayLink` hands one
    /// to its delegate with each update and owns acquisition itself, so calling `nextDrawable()` here
    /// would conflict with it. FR-027a's skip-on-unavailable behaviour is therefore satisfied partly by
    /// the display link — it simply does not deliver an update when no drawable is ready — and partly
    /// by the `false` returns below.
    ///
    /// - Returns: `false` when the frame was skipped: a zero-area surface, or command buffer/encoder
    ///   creation failing. Both are transient and neither is an error (FR-027a, FR-027b). Never blocks.
    ///
    /// On allocation (FR-020, SC-004): this method allocates nothing itself — no arrays, no strings,
    /// no closures, and the pass descriptor and geometry are reused. Metal's own
    /// `makeCommandBuffer`/`makeRenderCommandEncoder` do allocate internally, which is inherent to the
    /// API and cannot be avoided while still submitting work. See the note on SC-004 in quickstart.md.
    ///
    /// - Parameter timestamp: the frame's timestamp, read once per frame by the loop (FR-033). Used only
    ///   to measure the debug text's FPS; nothing else here reads the clock (002 FR-014).
    /// - Parameter shipPose: where to draw the ship: the frame loop's blend of its last two ticks
    ///   (013 FR-006, FR-007). Everything else drawn from the ship's pose must use this one too, so it
    ///   never drifts from the sprite. Read only, never written back.
    /// - Parameter poseTick: the latest tick at or behind `shipPose`: the tick before the latest when the
    ///   pose is blended, the latest under `--no-interpolation` (014 contract C4). The order overlay draws
    ///   only the planned-path points after it, so the line never runs behind the ship (014 FR-007).
    /// - Parameter tickFraction: how far `shipPose` is from the tick before the latest to the latest, 1
    ///   under `--no-interpolation`: the shots are drawn at that moment too (SKY-62).
    /// - Parameter camera: the frame's camera, built once per frame by the loop from the blended ship
    ///   position (023 FR-006, FR-007, contract C15). Handed down to everything drawn in the world;
    ///   `nil` draws no world content — the background quad and text still present, and the frame
    ///   still returns `true` (023 contract C15, 007 FR-012's precedent).
    /// - Parameter bodies: the frame's bodies — one `DrawnBody` per body of the launch system, kind,
    ///   size and world position at the frame's last completed tick (024 FR-009, contracts C17–C19).
    ///   A value handed across the layer boundary: the renderer never computes orbits, ids or names.
    ///   Drawn above the background and the grid and below the order overlay and the ship
    ///   (024 FR-010, contract C26); a `nil` camera draws none of them (contract C21).
    @discardableResult
    public func render(
        state: SimulationState,
        shipPose: ShipPose,
        poseTick: UInt64,
        tickFraction: Double,
        camera: Camera?,
        bodies: DrawnBodies,
        surface: RenderSurface,
        drawable: any CAMetalDrawable,
        timestamp: Double
    ) -> Bool {
        // Prove the hand-off is live (FR-012a) without letting it affect output (FR-012b).
        lastObservedTickCount = state.tickCount

        guard surface.isRenderable else { return false }

        let textToDraw = prepareText(for: surface, timestamp: timestamp)

        // A slot is taken only when there is text, and before any GPU work, so running out of slots
        // skips the frame cleanly (002 research.md R5).
        var textSlot: Int?
        if let textToDraw, textToDraw.count > 0 {
            guard let slot = text?.acquireSlot() else { return false }
            textSlot = slot
        }

        passDescriptor.colorAttachments[0].texture = drawable.texture

        guard
            let commandBuffer = commandQueue.makeCommandBuffer(),
            let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: passDescriptor)
        else {
            // Detach the texture so a failed frame cannot leave the descriptor holding a drawable.
            passDescriptor.colorAttachments[0].texture = nil
            if textSlot != nil { text?.releaseUnusedSlot() }
            return false
        }

        encodeBackground(surface: surface, encoder: encoder)

        #if SWIFTSKY_INSTRUMENTATION
        // The debug world grid over the background and under the order overlay, the ship and the
        // text — the aid sits under the gameplay elements it is there to make legible (023 FR-009,
        // research R7). Instrumented builds only, through the frame's one camera: `nil` draws no
        // grid, like every other world content (023 contract C15).
        if drawsWorldGrid {
            worldGrid.encode(camera: camera, surface: surface, quad: quad, encoder: encoder)
        }
        #endif

        // The bodies over the background and the grid, under the order overlay and the ship — the
        // frame's order (024 FR-010, contract C26) — in data order, a later body over an earlier
        // one, in every build (contract C25). A `nil` camera draws none (contract C21).
        encodeBodies(bodies, camera: camera, surface: surface, encoder: encoder)

        // The order overlay over the background and under the ship, in every build (014 FR-003, FR-009),
        // drawn through the frame's one camera (023 FR-007).
        encodeOrderOverlay(
            state: state, shipPose: shipPose, poseTick: poseTick, camera: camera, surface: surface, encoder: encoder
        )

        // The other ships (SKY-63) under the player's, through the same camera: a hostile
        // with its own sprite, any other ship with the ship's.
        encodeOtherShips(
            state: state, camera: camera, surface: surface, tickFraction: tickFraction, encoder: encoder
        )

        // The ship over the background, at this frame's drawn pose (007 FR-001, FR-009; 013 FR-006),
        // through the same camera (023 FR-007). Nothing here writes back to the logic layer. A
        // destroyed player ship is not drawn (SKY-64): it has exploded, and only the explosion
        // shows until the checkpoint is restored, as for any other ship.
        if !state.playerDestroyed {
            encodeShip(
                at: shipPose, state: state, camera: camera, surface: surface,
                timestamp: timestamp, encoder: encoder
            )
        }

        // The shots, hit flashes, canisters and explosions over the ships, so a hit shows on its
        // ship and a wreck's loot shows where it drifts (SKY-62, SKY-64).
        if let camera {
            projectileSprites.encode(
                ProjectilePlacement(
                    projectiles: state.projectiles, loot: state.loot, explosions: state.explosions,
                    tickCount: state.tickCount, tickFraction: tickFraction,
                    camera: camera, surface: surface, reduceMotion: reduceMotion
                ),
                surface: surface, encoder: encoder
            )
        }

        // The jump fuel plate over the world (SKY-116); the radar layer keeps clear of it.
        encodeJumpHUD(surface: surface, encoder: encoder)

        // The radar layer over the world, under the text (034 FR-001, SKY-44): an edge indicator for
        // each off-screen body. No distance label.
        encodeRadar(
            bodies: bodies, camera: camera, surface: surface, docked: state.docked != nil,
            boost: state.boostStatus, encoder: encoder
        )

        // The combat target (SKY-61) over the world with the radar layer: the red ring and
        // its shield, armour and hull bars on screen, or the red arrow at the edge while the
        // target's disc is off screen.
        encodeTargetOverlay(
            state: state, camera: camera, surface: surface, tickFraction: tickFraction, encoder: encoder
        )

        // The jump transition (029 FR-006): the SKY-87 effect at the ship while
        // transitioning (never under Reduce Motion, whose transition is the fade
        // alone), then the black fade over the world, under the text. Both read
        // only the state's jump progress; steady-state frames draw neither.
        if let jump = state.jump, !jump.reduceMotion, let progress = jump.transitionProgress {
            bodyTextures.encodeJump(
                at: shipPose.position, progress: progress,
                camera: camera, surface: surface, encoder: encoder
            )
        }
        if state.jumpFadeAlpha > 0 {
            jumpFade.encode(alpha: state.jumpFadeAlpha, quad: quad, encoder: encoder)
        }

        // The pause HUD over the world and the fade, under the text (033 FR-006, FR-007).
        encodePauseHUD(state: state, surface: surface, encoder: encoder)

        // Text on top of the background, in the same pass (002 FR-001).
        if let textSlot, let textToDraw, let text {
            text.encode(textToDraw, slot: textSlot, surface: surface, encoder: encoder, commandBuffer: commandBuffer)
        }
        encoder.endEncoding()

        commandBuffer.present(drawable)
        commandBuffer.commit()

        passDescriptor.colorAttachments[0].texture = nil
        return true
    }

    /// Draws the space background, fixed to the screen, or, in instrumented builds under
    /// `--no-background`, the black quad (SKY-35).
    private func encodeBackground(surface: RenderSurface, encoder: any MTLRenderCommandEncoder) {
        #if SWIFTSKY_INSTRUMENTATION
        if !drawsBackground {
            encoder.setRenderPipelineState(quad.pipelineState)
            encoder.setVertexBuffer(quad.vertexBuffer, offset: 0, index: 0)
            encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: FullscreenQuad.vertexCount)
            return
        }
        #endif
        background.encode(surface: surface, encoder: encoder)
    }

    /// Whether the pause and map buttons are drawn: the one condition for the draw and for their taps
    /// (033 FR-007, SKY-56).
    public func showsPauseButton(docked: Bool) -> Bool {
        #if SWIFTSKY_INSTRUMENTATION
        guard drawsPauseHUD else { return false }
        #endif
        return hasPauseButton && pauseHUD != nil && !docked
    }

    /// Whether the boost button takes taps (SKY-126): with an on-screen pause button, while boost can be
    /// started or stopped.
    public func showsBoostButton(_ status: BoostStatus, docked: Bool) -> Bool {
        showsPauseButton(docked: docked) && status != .unavailable
    }

    /// Draws the jump fuel plate, or nothing before it is set or, in instrumented builds, under
    /// `--no-pause-hud`.
    private func encodeJumpHUD(surface: RenderSurface, encoder: any MTLRenderCommandEncoder) {
        #if SWIFTSKY_INSTRUMENTATION
        guard drawsPauseHUD else { return }
        #endif
        jumpHUD?.encode(surface: surface, pipelineState: ship.pipelineState, encoder: encoder)
    }

    /// Where the jump fuel plate is drawn, or `nil` when `encodeJumpHUD` draws none.
    private func jumpPlateRect(surface: RenderSurface) -> CGRect? {
        #if SWIFTSKY_INSTRUMENTATION
        guard drawsPauseHUD else { return nil }
        #endif
        return jumpHUD?.rect(surface: surface)
    }

    /// Draws the pause HUD, or nothing before it is set or, in instrumented builds, under
    /// `--no-pause-hud`.
    private func encodePauseHUD(state: SimulationState, surface: RenderSurface, encoder: any MTLRenderCommandEncoder) {
        #if SWIFTSKY_INSTRUMENTATION
        guard drawsPauseHUD else { return }
        #endif
        pauseHUD?.encode(
            paused: state.paused, showsButton: showsPauseButton(docked: state.docked != nil), surface: surface,
            pipelineState: ship.pipelineState, encoder: encoder
        )
        if drawsBoost(state.boostStatus) {
            pauseHUD?.encodeBoost(
                state.boostStatus, surface: surface, pipelineState: ship.pipelineState, encoder: encoder
            )
        }
    }

    /// Whether the boost picture is drawn (SKY-126). Without a button (macOS) it shows only that boost is on
    /// or ran the battery empty.
    private func drawsBoost(_ status: BoostStatus) -> Bool {
        #if SWIFTSKY_INSTRUMENTATION
        guard drawsPauseHUD else { return false }
        #endif
        return pauseHUD != nil && status != .unavailable && (hasPauseButton || status != .ready)
    }

    /// Draws the frame's bodies, through the frame's `camera`, or nothing when there is no camera
    /// (024 FR-013, contract C21) or, in instrumented builds, when the bodies switch hid them
    /// (024 FR-016) — the `encodeShip` pattern. Everything per body is the stack placement and the
    /// encoder calls (024 FR-017, contract C29); the textures and the pipeline were built once, at
    /// setup.
    private func encodeBodies(
        _ bodies: DrawnBodies,
        camera: Camera?,
        surface: RenderSurface,
        encoder: any MTLRenderCommandEncoder
    ) {
        #if SWIFTSKY_INSTRUMENTATION
        guard drawsBodies else { return }
        #endif
        bodyTextures.encode(bodies: bodies, camera: camera, surface: surface, encoder: encoder)
    }

    /// Draws the radar layer: one edge indicator for each body of the current
    /// system with nothing of it on screen (034 FR-001, SKY-44), clear of the
    /// pause and map buttons, the jump fuel plate (SKY-116) and the boost button (SKY-126) while they are drawn. Nothing without a camera or, in
    /// instrumented builds, under `--no-bodies` with the bodies it points to.
    /// Allocation-free: the placement is a stack value.
    private func encodeRadar(
        bodies: DrawnBodies,
        camera: Camera?,
        surface: RenderSurface,
        docked: Bool,
        boost: BoostStatus,
        encoder: any MTLRenderCommandEncoder
    ) {
        #if SWIFTSKY_INSTRUMENTATION
        guard drawsBodies else { return }
        #endif
        let radar = RadarPlacement(
            bodies: bodies, camera: camera, surface: surface,
            // One rectangle round the pause and map buttons (SKY-56).
            pauseButton: showsPauseButton(docked: docked)
                ? PauseHUDPlacement.buttonRect(surface: surface)
                    .union(PauseHUDPlacement.mapButtonRect(surface: surface))
                : nil,
            jumpPlate: jumpPlateRect(surface: surface),
            boostButton: drawsBoost(boost) ? PauseHUDPlacement.boostButtonRect(surface: surface) : nil
        )
        var index = 0
        while index < radar.count {
            if let indicator = radar.indicators[index] {
                offScreenArrow.encode(indicator, encoder: encoder)
            }
            index += 1
        }
    }

    /// Draws the selected combat target (SKY-61), or nothing with no target or no camera:
    /// the ring and the three bars through the order overlay's ring and line pipelines — a bar
    /// is one thick segment, its dim track under its brighter fill, which the pipelines' `max`
    /// blending composes — and, while the target is off screen, the arrow pipeline in the
    /// target's red. Allocation-free: the placement and every uniform are stack values.
    private func encodeTargetOverlay(
        state: SimulationState,
        camera: Camera?,
        surface: RenderSurface,
        tickFraction: Double,
        encoder: any MTLRenderCommandEncoder
    ) {
        guard let overlay = TargetOverlay(
            state: state, camera: camera, surface: surface, tickFraction: tickFraction
        ) else { return }
        if let arrow = overlay.arrow {
            offScreenArrow.encode(arrow, colour: TargetOverlayStyle.colour, encoder: encoder)
            return
        }

        let scale = overlay.scale
        func uniforms(colour: SIMD4<Float>, lineHalfWidth: Double) -> OrderOverlayUniforms {
            OrderOverlayUniforms(
                surfacePixels: SIMD2(Float(overlay.surfaceWidthPixels), Float(overlay.surfaceHeightPixels)),
                lineHalfWidth: Float(lineHalfWidth),
                colour: colour
            )
        }
        func setUniforms(_ value: inout OrderOverlayUniforms) {
            withUnsafeBytes(of: &value) { bytes in
                encoder.setVertexBytes(bytes.baseAddress!, length: bytes.count, index: 1)
                encoder.setFragmentBytes(bytes.baseAddress!, length: bytes.count, index: 0)
            }
        }

        var ringUniforms = uniforms(colour: TargetOverlayStyle.colour, lineHalfWidth: 0)
        setUniforms(&ringUniforms)
        var ring = OrderOverlayRing(
            centre: SIMD2(Float(overlay.centrePixels.x), Float(overlay.centrePixels.y)),
            radius: Float(TargetOverlayStyle.ringRadius * scale),
            halfWidth: Float(TargetOverlayStyle.ringStroke / 2 * scale)
        )
        encoder.setRenderPipelineState(orderOverlay.targetRing)
        withUnsafeBytes(of: &ring) { bytes in
            encoder.setVertexBytes(bytes.baseAddress!, length: bytes.count, index: 0)
        }
        encoder.drawPrimitives(
            type: .triangleStrip, vertexStart: 0, vertexCount: OrderOverlayPipelines.vertexCount,
            instanceCount: 1
        )

        // The bars, shields over armour over hull: each track first, then its fill.
        let fills = (TargetOverlayStyle.shieldColour, TargetOverlayStyle.armourColour, TargetOverlayStyle.hullColour)
        var index = 0
        while index < 3 {
            let bar = overlay.bar(index)
            let fill = index == 0 ? fills.0 : index == 1 ? fills.1 : fills.2
            var trackUniforms = uniforms(
                colour: TargetOverlayStyle.trackColour,
                lineHalfWidth: TargetOverlayStyle.barHeight / 2 * scale
            )
            setUniforms(&trackUniforms)
            var track = (
                SIMD2<Float>(Float(bar.start.x), Float(bar.start.y)),
                SIMD2<Float>(Float(bar.trackEnd.x), Float(bar.trackEnd.y))
            )
            encoder.setRenderPipelineState(orderOverlay.targetLine)
            withUnsafeBytes(of: &track) { bytes in
                encoder.setVertexBytes(bytes.baseAddress!, length: bytes.count, index: 0)
            }
            encoder.drawPrimitives(
                type: .triangleStrip, vertexStart: 0, vertexCount: OrderOverlayPipelines.vertexCount,
                instanceCount: 1
            )
            // An empty bar draws no fill: at fraction 0 the segment degenerates to a
            // point, which the overlay shader would draw as a coloured disc.
            if bar.fillEnd.x > bar.start.x {
                var fillUniforms = uniforms(
                    colour: fill,
                    lineHalfWidth: TargetOverlayStyle.barHeight / 2 * scale
                )
                setUniforms(&fillUniforms)
                var filled = (
                    SIMD2<Float>(Float(bar.start.x), Float(bar.start.y)),
                    SIMD2<Float>(Float(bar.fillEnd.x), Float(bar.fillEnd.y))
                )
                withUnsafeBytes(of: &filled) { bytes in
                    encoder.setVertexBytes(bytes.baseAddress!, length: bytes.count, index: 0)
                }
                encoder.drawPrimitives(
                    type: .triangleStrip, vertexStart: 0, vertexCount: OrderOverlayPipelines.vertexCount,
                    instanceCount: 1
                )
            }
            index += 1
        }
    }

    /// Draws every ship that is not the player's (SKY-63), in slot order, through the
    /// frame's `camera`, or nothing when there is no camera or, in Debug, when
    /// `--no-ship` hid the ships. A hostile draws with SKY-87's NPC sprite, any
    /// other ship with the ship's texture.
    ///
    /// Allocation-free: the other ships arrive in one fixed-capacity value, each
    /// placement is a value, and its corners go to the GPU through `setVertexBytes`,
    /// exactly as the player's ship is drawn. Each ship is drawn at the frame's moment
    /// between ticks, backed along its velocity by the unticked fraction — the same
    /// blend the player's pose gets, without keeping a previous pose per ship.
    private func encodeOtherShips(
        state: SimulationState,
        camera: Camera?,
        surface: RenderSurface,
        tickFraction: Double,
        encoder: any MTLRenderCommandEncoder
    ) {
        #if SWIFTSKY_INSTRUMENTATION
        guard drawsShip else { return }
        #endif
        guard camera != nil else { return }
        let others = state.otherShips
        guard others.count > 0 else { return }
        encoder.setRenderPipelineState(self.ship.pipelineState)
        var index = 0
        while index < others.count {
            defer { index += 1 }
            let other = others[index]
            guard let placement = ShipSpritePlacement(
                position: BetweenTicks.position(
                    other.position, velocity: other.velocity, tickFraction: tickFraction
                ),
                heading: BetweenTicks.heading(
                    other.heading, angularVelocity: other.angularVelocity, tickFraction: tickFraction
                ),
                camera: camera, surface: surface
            )
            else { continue }
            let (a, b, c, d) = placement.clipCorners
            var corners = (
                SIMD2<Float>(Float(a.x), Float(a.y)),
                SIMD2<Float>(Float(b.x), Float(b.y)),
                SIMD2<Float>(Float(c.x), Float(c.y)),
                SIMD2<Float>(Float(d.x), Float(d.y))
            )
            withUnsafeBytes(of: &corners) { bytes in
                encoder.setVertexBytes(bytes.baseAddress!, length: bytes.count, index: 0)
            }
            encoder.setFragmentTexture(
                other.isHostile ? npcShipTexture : self.ship.texture,
                index: 0
            )
            encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: ShipSprite.vertexCount)
        }
    }

    /// Draws the ship at its pose, through the frame's `camera`, or nothing when there is no camera
    /// (007 FR-012, 023 FR-005, contract C15) or, in Debug, when `--no-ship` hid it.
    ///
    /// Allocation-free (007 FR-011): the placement is a value, and its four corners go to the GPU as 32
    /// bytes through `setVertexBytes`, which copies them into the command stream.
    private func encodeShip(
        at pose: ShipPose,
        state: SimulationState,
        camera: Camera?,
        surface: RenderSurface,
        timestamp: Double,
        encoder: any MTLRenderCommandEncoder
    ) {
        #if SWIFTSKY_INSTRUMENTATION
        guard drawsShip else { return }
        #endif
        // The engine flames first, from the same blended pose and the last tick's
        // recorded activity, so the sprite covers the nozzle roots (031 FR-004).
        // `--no-ship` above hides flames with the ship.
        if let flames = EngineFlamePlacement(
            position: pose.position, heading: pose.heading, camera: camera, surface: surface,
            activity: state.lastEngineActivity,
            maxAngularAcceleration: state.playerShip.limits.maxAngularAcceleration
        ) {
            engineFlames.encode(
                flames, surface: surface, time: timestamp, flicker: !reduceMotion && !state.paused, encoder: encoder
            )
        }
        guard let placement = ShipSpritePlacement(
            position: pose.position, heading: pose.heading, camera: camera, surface: surface
        )
        else { return }

        let (a, b, c, d) = placement.clipCorners
        var corners = (
            SIMD2<Float>(Float(a.x), Float(a.y)),
            SIMD2<Float>(Float(b.x), Float(b.y)),
            SIMD2<Float>(Float(c.x), Float(c.y)),
            SIMD2<Float>(Float(d.x), Float(d.y))
        )
        encoder.setRenderPipelineState(self.ship.pipelineState)
        withUnsafeBytes(of: &corners) { bytes in
            encoder.setVertexBytes(bytes.baseAddress!, length: bytes.count, index: 0)
        }
        encoder.setFragmentTexture(self.ship.texture, index: 0)
        encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: ShipSprite.vertexCount)
    }

    /// Draws the current order's marker, highlight and remaining path, through the frame's `camera`,
    /// or nothing when `OrderOverlay` gives none (014 FR-001, FR-015; 023 contract C15).
    ///
    /// Allocation-free (014 FR-013): the overlay and the copies below are stack values, and all of it
    /// goes to the GPU through `setVertexBytes` — at most 2,064 bytes of points, 32 of rings or 24 of
    /// brackets, and 32 of uniforms, each under the 4 KB limit (research R6).
    private func encodeOrderOverlay(
        state: SimulationState,
        shipPose: ShipPose,
        poseTick: UInt64,
        camera: Camera?,
        surface: RenderSurface,
        encoder: any MTLRenderCommandEncoder
    ) {
        guard let overlay = OrderOverlay(
            state: state, shipPose: shipPose, poseTick: poseTick, camera: camera, surface: surface
        )
        else { return }

        let scale = overlay.scale
        var uniforms = OrderOverlayUniforms(
            surfacePixels: SIMD2(Float(overlay.surfaceWidthPixels), Float(overlay.surfaceHeightPixels)),
            lineHalfWidth: Float(OrderOverlayStyle.lineWidth / 2 * scale),
            colour: OrderOverlayStyle.colour
        )

        var points = InlineArray<258, SIMD2<Float>>(repeating: .zero)
        var index = 0
        while index < overlay.lineCount {
            let point = overlay.linePoints[index]
            points[index] = SIMD2(Float(point.x), Float(point.y))
            index += 1
        }

        let marker = overlay.markerCentre
        let highlight = overlay.highlightCentre
        var highlightRing = OrderOverlayRing(
            centre: SIMD2(Float(highlight.x), Float(highlight.y)),
            radius: Float(OrderOverlayStyle.highlightRadius * scale),
            halfWidth: Float(OrderOverlayStyle.highlightStroke / 2 * scale)
        )

        withUnsafeBytes(of: &uniforms) { bytes in
            encoder.setVertexBytes(bytes.baseAddress!, length: bytes.count, index: 1)
            encoder.setFragmentBytes(bytes.baseAddress!, length: bytes.count, index: 0)
        }

        encoder.setRenderPipelineState(orderOverlay.line)
        withUnsafeBytes(of: &points) { bytes in
            encoder.setVertexBytes(
                bytes.baseAddress!, length: overlay.lineCount * MemoryLayout<SIMD2<Float>>.stride, index: 0
            )
        }
        encoder.drawPrimitives(
            type: .triangleStrip, vertexStart: 0, vertexCount: OrderOverlayPipelines.vertexCount,
            instanceCount: overlay.lineCount - 1
        )

        // The marker is the order's own: corner brackets for a dock order, the circle for a plain
        // move order — the same colour either way, the shape alone the distinction (026 FR-011, C18).
        // The highlight ring draws in both shapes of the frame.
        encoder.setRenderPipelineState(orderOverlay.ring)
        if overlay.isDockOrder {
            withUnsafeBytes(of: &highlightRing) { bytes in
                encoder.setVertexBytes(bytes.baseAddress!, length: bytes.count, index: 0)
            }
            encoder.drawPrimitives(
                type: .triangleStrip, vertexStart: 0, vertexCount: OrderOverlayPipelines.vertexCount,
                instanceCount: 1
            )
            var brackets = OrderOverlayBrackets(
                centre: SIMD2(Float(marker.x), Float(marker.y)),
                halfExtent: Float(OrderOverlayStyle.bracketHalfExtent * scale),
                armLength: Float(OrderOverlayStyle.bracketArmLength * scale),
                halfWidth: Float(OrderOverlayStyle.markerStroke / 2 * scale)
            )
            encoder.setRenderPipelineState(orderOverlay.brackets)
            withUnsafeBytes(of: &brackets) { bytes in
                encoder.setVertexBytes(bytes.baseAddress!, length: bytes.count, index: 0)
            }
            encoder.drawPrimitives(
                type: .triangleStrip, vertexStart: 0, vertexCount: OrderOverlayPipelines.vertexCount,
                instanceCount: 8
            )
        } else {
            var rings = (
                highlightRing,
                OrderOverlayRing(
                    centre: SIMD2(Float(marker.x), Float(marker.y)),
                    radius: Float(OrderOverlayStyle.markerRadius * scale),
                    halfWidth: Float(OrderOverlayStyle.markerStroke / 2 * scale)
                )
            )
            withUnsafeBytes(of: &rings) { bytes in
                encoder.setVertexBytes(bytes.baseAddress!, length: bytes.count, index: 0)
            }
            encoder.drawPrimitives(
                type: .triangleStrip, vertexStart: 0, vertexCount: OrderOverlayPipelines.vertexCount,
                instanceCount: 2
            )
        }
    }

    /// Decodes the bundled ship image, turning each way it can fail into the one renderer error
    /// (007 FR-005, research R7).
    private static func loadShipImage() throws(RendererError) -> ShipImageBitmap {
        guard let url = ShipImageBitmap.bundledURL else {
            throw .shipImageUnavailable(reason: "ship.png is missing from the app")
        }
        do {
            return try ShipImageBitmap(contentsOf: url)
        } catch {
            switch error {
            case .missing:
                throw .shipImageUnavailable(reason: "ship.png is missing from the app")
            case .undecodable:
                throw .shipImageUnavailable(reason: "ship.png is not a readable image")
            case .wrongSize(let width, let height):
                throw .shipImageUnavailable(reason: "ship.png is \(width)×\(height) pixels, and 80×80 is expected")
            }
        }
    }

    /// Builds the hostile ship's texture from the bundled copy of SKY-87's
    /// `npc-ship.png` (SKY-63). A missing, unreadable or wrong-sized copy is a
    /// `RendererError`, like the ship's image: no silent fallback.
    private static func loadNPCShipTexture(
        device: any MTLDevice, commandQueue: any MTLCommandQueue
    ) throws(RendererError) -> any MTLTexture {
        guard let url = Bundle.module.url(forResource: "npc-ship", withExtension: "png") else {
            throw .shipImageUnavailable(reason: "npc-ship.png is missing from the app")
        }
        let image: ShipImageBitmap
        do {
            image = try ShipImageBitmap(contentsOf: url)
        } catch {
            switch error {
            case .missing:
                throw .shipImageUnavailable(reason: "npc-ship.png is missing from the app")
            case .undecodable:
                throw .shipImageUnavailable(reason: "npc-ship.png is not a readable image")
            case .wrongSize(let width, let height):
                throw .shipImageUnavailable(
                    reason: "npc-ship.png is \(width)×\(height) pixels, and 80×80 is expected"
                )
            }
        }
        return try SpriteTexture.make(
            device: device,
            commandQueue: commandQueue,
            image: image,
            label: "swiftSky.npcShipImage",
            unavailable: { .shipImageUnavailable(reason: $0) }
        )
    }

    /// Makes sure the atlas matches this frame's backing scale, writes this frame's text, and returns the
    /// buffer to draw — or `nil` when text is unavailable.
    ///
    /// On an ordinary frame this is one `Double` comparison plus the pattern write, and allocates
    /// nothing. The first frame, and a frame after a scale change, rebuild the atlas: the one-off
    /// allocation FR-010 permits.
    private func prepareText(for surface: RenderSurface, timestamp: Double) -> TextBuffer? {
        guard let text, !textDisabled else { return nil }

        if textBuffer?.metrics.scale != surface.backingScale {
            do {
                let metrics = try text.prepareAtlas(scale: surface.backingScale)
                if let textBuffer {
                    textBuffer.metrics = metrics
                } else {
                    textBuffer = TextBuffer(metrics: metrics)
                }
                #if SWIFTSKY_INSTRUMENTATION
                Self.textLog.notice(
                    """
                    text atlas scale=\(metrics.scale, privacy: .public) \
                    cell=\(metrics.cellWidthPixels, privacy: .public)×\(metrics.cellHeightPixels, privacy: .public)px \
                    capHeight=\(metrics.capHeightPoints, privacy: .public)pt
                    """
                )
                #endif
            } catch {
                // Never show text at the wrong density: turn it off and say why (FR-018).
                textDisabled = true
                textBuffer = nil
                Self.textLog.error("text disabled: \(String(describing: error), privacy: .public)")
                return nil
            }
        }

        guard let textBuffer else { return nil }

        #if SWIFTSKY_INSTRUMENTATION
        // At most one of the two is set (the platform layer's launch-argument parsing), and the test
        // string wins if both ever were, so its checks are never disturbed (003 FR-012).
        if let debugTextPattern {
            textBuffer.clear()
            debugTextPattern.write(into: textBuffer, surface: surface, timestamp: timestamp)
        } else if let debugOverlay {
            textBuffer.clear()
            debugOverlay.write(into: textBuffer, surface: surface)
        }
        #endif

        if textBuffer.didOverflow, !hasReportedOverflow {
            hasReportedOverflow = true
            Self.textLog.notice("text exceeded the 1,024-character capacity; the excess was dropped")
        }

        return textBuffer
    }
}
