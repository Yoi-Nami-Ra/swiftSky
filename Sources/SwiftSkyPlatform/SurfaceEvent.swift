import SwiftSkyRendering

/// Something the frame loop must react to, originating on the main thread: a change to the surface,
/// or the player's input (008).
///
/// Surface changes and input travel through this one channel, so the loop applies them in the order
/// they happened — a tap posted after a resize is read against the new size (008 FR-005, research R1).
///
/// The main thread never touches the loop's state directly. It posts one of these and returns
/// immediately, so UI responsiveness is never coupled to the frame budget (FR-029). The loop applies
/// them at a frame boundary and nowhere else, which is what makes FR-031's "never mid-draw" guarantee
/// hold rather than being a hope.
///
/// Every payload is a value type, so the transfer across isolation domains is safe by construction
/// rather than by annotation (FR-030, FR-012d).
public enum SurfaceEvent: Sendable, Equatable {
    /// The drawable's dimensions changed — a window resize, an orientation change, or an iPad
    /// multitasking size change.
    case resized(RenderSurface)

    /// The backing scale changed, typically because the surface moved to a display of different
    /// pixel density. The drawable dimensions must be updated to stay sharp.
    case backingScaleChanged(RenderSurface)

    /// The maximum frame rate of the screen the surface is on, posted before the geometry event of the
    /// same change whenever it differs from the last one posted; 0 when unknown (016).
    ///
    /// The frame budget never goes below this display's fastest interval, so gaps the display cannot
    /// produce — a live resize's half intervals, a faster display's gaps after a move — are not learned
    /// (016 FR-005, research R3).
    case displayRateChanged(maximumFramesPerSecond: Int)

    /// Content became visible or stopped being visible — backgrounded, minimised, occluded, or the
    /// scene disconnected. Drives loop start/stop (FR-008, FR-021).
    case visibilityChanged(isVisible: Bool)

    /// The player asked for the ship to fly to a point on the surface: a tap on iOS (008), a click on
    /// macOS (SKY-11).
    ///
    /// Carried as a view position and converted in the loop, against the surface as it stands after
    /// every earlier event in the queue, so it is never read against stale geometry (008 FR-004 to
    /// FR-006, research R2).
    case moveOrderRequested(MoveOrderRequest)

    /// The player asked to leave the open management screen (025 FR-010, contract C21): the first
    /// screen intent. A bare case, no payload — an intent case carries a `Sendable` payload only when
    /// the intent has data to deliver, and leave has none.
    ///
    /// Posted from the main thread through this one queue and applied at a frame boundary, in queue
    /// order with every other event (C22, C23); since 027 the drain answers it with the composed
    /// transition — the same `SimulationState.undock()` a new order triggers (026 FR-004/FR-009,
    /// 027 FR-005, contracts L2) — so the screen closes only when the state — and then the
    /// published snapshot — says undocked (C24). Later tickets' intents (trade) arrive as further
    /// cases the same way.
    case screenLeaveRequested

    /// The player asked to zoom the view (SKY-45): the factor to multiply the view's scale by, above
    /// 1 to zoom in. A factor rather than a scroll delta, so a pinch can post it too. Applied at the
    /// frame boundary to the loop's `CameraZoom`, which clamps it.
    case zoomRequested(factor: Double)

    /// The player asked to open the market while docked at a station (027 FR-006, contracts T1–T4,
    /// research R4): the docked screen's Trade entry, the seam specs/028's market screen answers.
    /// A bare case, no payload — the docked state already names the station, and an intent case
    /// carries a `Sendable` payload only when the intent has data to deliver (T3, 025 FR-010's
    /// rule).
    ///
    /// Posted from the main thread through this one queue and applied at a frame boundary, in
    /// queue order with every other event (T1). Since specs/028 the drain's answer is the
    /// market-open transition (trade.md C11): the market opens only while the ship is docked at
    /// a station whose table is loaded, and the press is the opening handshake (FR-012).
    case openMarketRequested

    /// The player asked to close the open market (028 spec FR-012, contracts/trade.md): the
    /// market screen's Back control. A bare case, no payload — closing has no data to deliver
    /// (025 FR-010's rule).
    ///
    /// Posted from the main thread through this one queue and applied at a frame boundary, in
    /// queue order with every other event, like every screen intent (trade.md C16's preamble).
    /// The drain applies `SimulationState.closeMarket()`; the market closes only when the
    /// published snapshot says so, never at the button (025 FR-011's rule). Closing while
    /// closed — or the undock transition clearing the flag first — changes nothing (trade.md
    /// C12).
    case closeMarketRequested

    /// The player asked to trade at the docked station (028 spec FR-014, contracts/trade.md):
    /// the market screen's Buy and Sell actions, one event per action, each naming its
    /// direction, commodity row and whole items in the `TradeRequest` payload.
    ///
    /// Posted from the main thread through this one queue — the payload is built on the posting
    /// thread, so posting allocates there and never on the loop's (025 FR-010) — and applied at
    /// a frame boundary, in queue order with every other event (001 FR-031): several trades
    /// posted together apply first-posted-first, each against the state the previous left, so a
    /// stale-screen double-tap can neither overdraw the wallet nor overload the hold (trade.md
    /// C13). The request owns no rule: the drain maps it onto the logic transition and the
    /// outcome — accepted or the named rejection — reaches the screen through the receipt
    /// (FR-015).
    case tradeRequested(TradeRequest)

    /// The player asked to fly the plotted route (SKY-56): the jump key and the map's Fly route. Carries the
    /// Reduce Motion setting read on the main thread. The drain applies `SimulationState.flyRoute`.
    case jumpRequested(reduceMotion: Bool)

    /// The player asked to open the galaxy map (SKY-56). The drain applies `SimulationState.openMap`, which
    /// refuses over the market and in a jump's transition.
    case mapOpenRequested

    /// The map's Close (SKY-56). The drain applies `SimulationState.closeMap()`.
    case mapCloseRequested

    /// The player selected a system on the map (SKY-56). The drain applies `SimulationState.plotRoute`.
    case routePlotRequested(systemIndex: Int)

    /// The player asked for the emergency jump home (SKY-116). The drain applies
    /// `SimulationState.setEmergencyJumpOrder`, which refuses while the fuel covers the way home.
    case emergencyJumpRequested(reduceMotion: Bool)

    /// The docked screen's Refuel (SKY-116). The drain applies `SimulationState.refuel()`.
    case refuelRequested

    /// A new jump fuel plate, built on the main thread for a new status or text size (SKY-116).
    case jumpHUDChanged(JumpHUDTexture)

    /// The player asked to pause or resume (033 FR-005, FR-008): the key or the accessibility action.
    /// The drain applies `SimulationState.togglePause()`, which refuses while docked.
    case pauseToggleRequested

    /// The player asked to start or stop boosting (SKY-126): the key or the accessibility action. The drain
    /// applies `SimulationState.toggleBoost()`, which refuses without an order in flight.
    case boostToggleRequested

    /// New pause HUD textures, built on the main thread for a new text size (033 FR-006). The drain
    /// swaps them in at the frame boundary.
    case pauseHUDChanged(PauseHUDTextures)

    /// The Reduce Motion setting, read on the main thread (031 FR-006, SKY-41):
    /// posted at start and whenever it changes, applied to the renderer at a
    /// frame boundary so the flames steady or flicker accordingly.
    case reduceMotionChanged(Bool)

    #if SWIFTSKY_INSTRUMENTATION
    /// The `--debug-shields` keys (SKY-120): one hit on the ship, or one on-demand regeneration. Nothing
    /// in the game does either by itself yet.
    case debugShields(DebugShieldAction)

    /// The `--debug-gun` key (SKY-60): starts or stops the gun, which no player control does yet.
    case debugGunToggled
    #endif

    /// The app is about to terminate. The only case the main thread waits on, and it waits for the
    /// loop to drain rather than for a frame to be presented (FR-032).
    case willTerminate
}
