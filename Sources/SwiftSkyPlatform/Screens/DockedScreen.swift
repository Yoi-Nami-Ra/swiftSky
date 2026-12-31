import SwiftSkySimulation
import SwiftUI

/// The docked screen (027 FR-001–FR-004, FR-007, contracts/docked-screen.md C1–C4, C9, C13–C14,
/// research R1, R7, R8): the first management screen under 001 FR-007a — a SwiftUI view the
/// surface host shows over the Metal surface as a plain conditional layer, never a modal
/// presentation (FR-002, R1). The host's single conditional is the whole of the visibility rule:
/// this view exists exactly while the model's published docked flag is true, and nothing here
/// shows, hides or dismisses anything — only a published snapshot's flag closes the screen (C1,
/// M1). No animation or transition exists anywhere in this view (C13): insertion without one is
/// what makes Reduce Motion a no-op by construction, not by suppression.
///
/// The screen owns no state (FR-007, C14): every value it shows is a read of the model, one
/// property per snapshot field; there is no timer, no clock, no tick counter and no direct
/// simulation, loop or renderer reference — static by construction while its snapshot is
/// unchanged. The strings are the catalog members `UserFacingText` defines (SKY-15, R7): this
/// file is their only reader among views.
///
/// The actions land with their stories (Principle V — nothing is pre-built here): Leave with US2
/// (T016, landed), the Trade entry — offered only at a station — with US3 (T019, landed), and the
/// focus-to-title accessibility mechanics with US4 (T021, landed). They post through `poster`, the
/// host's main-thread event path (the same queue and drain the surface's move orders ride, 025
/// FR-010); no action will ever close the screen itself (C7, FR-002). The opaque full-scene cover
/// was decided by the user (2026-12-14, FR-001): the world is not visible behind it and nothing
/// shows through. The layer is the input isolation (C9, R8): taps and clicks land on it and the
/// surface's recognizers receive nothing while it exists — the layer's own hit-testing is the
/// whole of the mechanism, no filtering code.
///
/// Accessibility (FR-010, contracts C3/C11, research R7, US4): every element carries its catalog
/// accessibility label — the title announces where the ship is, the actions announce what they
/// do, richer than their visible words. The reading order is the visual order the layout gives
/// (top to bottom in the stack); this spec fixes no element sequence and none is imposed. When
/// the layer appears, assistive focus moves to the title (C3): the `@AccessibilityFocusState`
/// below is set in the layer's `onAppear`, so the open is announced rather than silent — a UI-focus mechanic
/// named by research R7, not a copy of the snapshot's data (C14 governs data and scheduling:
/// nothing here is scheduled, published or read off the model on any cadence). The text styles are
/// the platform's own (no fixed sizes), so Dynamic Type scales through the largest accessibility
/// size (C11); contrast comes from the platform-standard controls and nothing is conveyed by
/// colour alone (there is no colour state to convey).
struct DockedScreen: View {
    /// The channel's main-thread landing (025 FR-007, 027 contracts/snapshot-and-model.md
    /// M1–M3). The screen's only data source: read-only, `private(set)` on the model — only a
    /// published snapshot writes it.
    let model: ScreenModel

    /// Posts the screen's intents — the host's main-thread event path, the same sink the
    /// surface's taps use (`GameSurfaceView`'s `LoopHost.post`, 025 FR-010): one queue, applied
    /// at a frame boundary in queue order. Carried from the start so the host's wiring does not
    /// change when the actions land (US2's Leave reads it; US3's Trade joins it); no action
    /// closes the screen through it — only a published snapshot does.
    let poster: (SurfaceEvent) -> Void

    /// The assistive-focus landing on the title (FR-010, contracts C3, research R7): set in the
    /// layer's `onAppear` — the layer exists exactly while the model's docked flag is true, so
    /// setting it there is "the focus state set as the layer enters". This is the accessibility
    /// focus state (`@AccessibilityFocusState`, VoiceOver's own focus), not the keyboard's: the
    /// contract asks where assistive focus lands, and the two move independently on macOS — a
    /// keyboard `@FocusState` was measured leaving the AX focus on the window/container, never
    /// on the title. UI focus mechanics, not a copy of the snapshot's data: nothing schedules
    /// it, publishes it or reads it back on any cadence (C14), and it resets with the view when
    /// the layer leaves the hierarchy.
    @AccessibilityFocusState private var titleFocused: Bool

    var body: some View {
        ZStack {
            // The opaque cover (FR-001, decided 2026-12-14): a solid colour, full-scene including
            // under the safe-area insets exactly like the surface beneath (001 FR-003), so the
            // world is not visible behind it and nothing shows through. Near-black rather than
            // black so the cover is distinguishable from the surface's own black sky in the
            // quickstart's screenshots — the opacity's visible proof.
            Color(white: 0.12)
                .ignoresSafeArea()

            // The title (FR-004) and the Leave action (FR-005, contracts C7, C8, C10, L1). Default
            // text styles follow Dynamic Type (R7) — no fixed sizes to fight; the wrapping proof is
            // a quickstart check (C11 lands with US4). The layer declares the dark colour scheme
            // for its content: the cover is a fixed dark colour whatever the system appearance, so
            // its text must stay light whatever the appearance too — the simulator's light mode
            // otherwise renders the default primary colour (black) unreadably on the dark cover.
            // Scrolls when large text makes it taller than the screen, and stays centred when it is not.
            ScrollView {
                VStack(spacing: 24) {
                    Text(Self.title(name: model.dockedBodyName))
                        .font(.title2)
                        .multilineTextAlignment(.center)
                        // The title's accessibility label (FR-010, R7): the format member with the
                        // snapshot's name — the focused element announces where the ship is. The
                        // fallback case names no body and so announces the fallback wording alone,
                        // exactly as the visible title does (C4's rule, never a blank or dangling
                        // "Docked at").
                        .accessibilityLabel(Self.titleAccessibilityLabel(name: model.dockedBodyName))
                        // The focus target (C3): the accessibility focus state set in the layer's
                        // `onAppear` below, so assistive focus lands here the moment the layer
                        // appears. The title is already an accessibility element (text); nothing else
                        // about it changes.
                        .accessibilityFocused($titleFocused)

                    // The actions, in reading order: Trade — where a market exists — then Leave, the
                    // way out. Both post through the poster and do **nothing else**: no optimistic
                    // hide, no local state (C7) — the screen closes only when a published snapshot
                    // says undocked, the drain's apply being the composed undock (027 FR-005).

                    // The Trade entry (FR-006, contracts C5–C6, research R3): shown exactly while the
                    // model's `dockedBodyKind` is station — the pure derivation below, never a local
                    // choice; the entry appears and disappears only because a published snapshot's
                    // kind says so. The 2026-12-14 user decision: wherever a market exists the entry
                    // is present **and enabled** — no disabled state, no conditional action, and the
                    // planet case (C6) shows no entry at all rather than a greyed one. Its press posts
                    // the `openMarketRequested` intent — the seam specs/028 answers — and does nothing
                    // else: until that feature lands the drain's apply is a logged no-op (T2), so the
                    // press visibly changes nothing and the market opens only through the state
                    // transition specs/028 defines, never by direct presentation (T1).
                    if Self.offersTrade(kind: model.dockedBodyKind) {
                        Button(UserFacingText.dockedTrade) {
                            poster(.openMarketRequested)
                        }
                        // The Trade entry's accessibility label (FR-010, R7): announces what the
                        // action does — opening the market — richer than its visible word, in the
                        // reading order the layout gives (before Leave, its visual neighbour).
                        .accessibilityLabel(UserFacingText.dockedTradeAccessibilityLabel)
                    }

                    // The jump fuel and its refill (SKY-116), at any docked body: refuelling is free, so
                    // the button only has to say when there is nothing to fill.
                    if let status = model.jumpStatus {
                        Text(UserFacingText.jumpFuel(status.fuel, capacity: status.capacity))
                            .monospacedDigit()
                        Button(UserFacingText.dockedRefuel) {
                            poster(.refuelRequested)
                        }
                        .accessibilityLabel(UserFacingText.dockedRefuelAccessibilityLabel)
                        .disabled(status.fuel >= status.capacity)
                    }

                    // The galaxy map (SKY-56), which opens over this screen.
                    Button(UserFacingText.mapTitle) {
                        poster(.mapOpenRequested)
                    }
                    #if os(macOS)
                        .keyboardShortcut(KeyBindings().map, modifiers: [])
                    #endif

                    // Leave posts the leave intent — `screenLeaveRequested`, 025's case (L1) — through
                    // the poster, the host's main-thread event path, and does **nothing else**: no
                    // optimistic hide, no local state (C7) — the screen closes only when a published
                    // snapshot says undocked, the drain's apply being the composed undock (027 FR-005).
                    // The button never disables itself on a local guess: a repeated or racing press
                    // posts again and the drain's second apply is 026 FR-009's not-docked no-op (C8) —
                    // one undock per docking, decided by the state. On macOS, Escape activates Leave
                    // as the button's keyboard shortcut — the platform's expected dismissal key — and
                    // the screen has no other shortcut (C10).
                    Button(UserFacingText.dockedLeave) {
                        poster(.screenLeaveRequested)
                    }
                    // The Leave control's accessibility label (FR-010, R7): announces what the
                    // action does — undocking and returning to flight — richer than its visible
                    // word; the last element in the layout's reading order.
                    .accessibilityLabel(UserFacingText.dockedLeaveAccessibilityLabel)
                    #if os(macOS)
                        // Escape activates Leave only while the market screen is closed (028
                        // contracts/market-screen.md C10): while the market covers this screen —
                        // still open beneath it — the market's own Back control owns the Escape
                        // key, and the same key press can never undock the ship from behind the
                        // market. The published market flag drives the shortcut's presence, so
                        // the open state the model carries (M1's rule) is its only source — no
                        // local copy of the market's state exists here.
                        .modifier(EscapeShortcut(active: !model.marketOpen && !model.mapOpen))
                    #endif
                }
                .padding(24)
                .frame(maxWidth: .infinity)
                // The focus move (C3, R7): the layer enters the hierarchy exactly when the model's
                // docked flag turns true, and this is the "onAppear-equivalent of the layer" research
                // R7 names — the state set as it enters, landing on the title above, so VoiceOver
                // announces the open rather than the screen appearing silently over a hidden surface.
                .onAppear { titleFocused = true }
            }
            .defaultScrollAnchor(.center, for: .alignment)
        }
        .colorScheme(.dark)
    }

    /// The title derivation (C4, FR-004): the localized "Docked at %@" format with the snapshot's
    /// name — or the localized "Docked" alone when the name is empty or absent, never a blank
    /// title. The fallback is defensive (024 validates every name non-empty at load) but it is
    /// the contract: a nameless docked body still names where the ship is. Pure, so the
    /// derivation is headless-testable (quickstart check 3) and this view is its only caller.
    static func title(name: String?) -> String {
        if let name, !name.isEmpty {
            UserFacingText.dockedTitle(name)
        } else {
            UserFacingText.dockedTitleFallback
        }
    }

    /// The title's accessibility label (C3, FR-010, research R7): the localized label format
    /// with the snapshot's name — the element that receives assistive focus on open announces
    /// where the ship is. The fallback mirrors the visible title's (C4): a nameless docked body
    /// still announces the localized "Docked" wording alone, never a dangling format. Pure, so
    /// the derivation is headless-testable, and this view is its only caller.
    static func titleAccessibilityLabel(name: String?) -> String {
        if let name, !name.isEmpty {
            UserFacingText.dockedTitleAccessibilityLabel(name)
        } else {
            UserFacingText.dockedTitleFallback
        }
    }

    /// The Trade-entry derivation (C5, C6, FR-006, research R3): the entry is offered exactly
    /// while the published kind is station — a planet, a star, or no docked kind at all offers
    /// nothing, and the entry is never shown disabled: the non-station case has no entry (C6),
    /// the station case's is present and enabled (the user's 2026-12-14 decision). Pure, so the
    /// derivation is headless-testable (quickstart checks 3 and 5, `TradeEntryTests`) and this
    /// view is its only caller: the entry appears and disappears only because a published
    /// snapshot's kind says so — never a local choice.
    static func offersTrade(kind: BodyKind?) -> Bool {
        kind == .station
    }
}

#if os(macOS)
/// The Escape shortcut, applied only while `active` — the docked screen's Leave owns the
/// platform's dismissal key exactly while no other screen covers it (028 contracts/market-
/// screen.md C10): while the market is open over this screen, its Back control carries the
/// Escape shortcut instead, so a key press can never reach the covered screen's undock. A
/// `ViewModifier` because a keyboard shortcut cannot be "absent" through a parameter — the
/// modifier applies it or passes the view through, and the view rebuilds when the model's
/// published market flag changes (025 FR-007's per-field rule).
private struct EscapeShortcut: ViewModifier {
    /// Whether this control is the window's Escape target.
    let active: Bool

    func body(content: Content) -> some View {
        if active {
            content.keyboardShortcut(.escape, modifiers: [])
        } else {
            content
        }
    }
}
#endif
