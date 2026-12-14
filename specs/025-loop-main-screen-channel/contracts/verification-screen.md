# Contract: The Verification Screen and Its Arguments

The instrumented-builds-only proof of the whole mechanism (spec FR-012 – FR-014): the screen, its
two launch arguments, its strings, and the surface's VoiceOver hiding. C27–C33. Evidence: research
[R9, R10, R11](../research.md).

## The screen

- **C27 — Placement and gating**: `Sources/SwiftSkyPlatform/Screens/VerificationScreen.swift` — a
  SwiftUI management screen under 001 FR-007a (source only in `Screens/`, shown over the surface,
  drawing nothing into or under the game world), compiled only under `SWIFTSKY_INSTRUMENTATION`.
  Neither the screen, nor either argument, nor the quiet mode exists in any other build
  (FR-012; 023's `--debug-world-grid` pattern, GameSurfaceView.swift:187, 353). When 027's real
  docked screen lands it takes this screen's place and the `--debug-docked` argument with it, per
  027 FR-011 ("keep it working and point it at the real screen").
- **C28 — Content**: title, the ship's current speed (the changing field — live data), the hold's
  rows and capacity (the static fields), and a Leave control posting `screenLeaveRequested` (C21).
  All data comes from the screen model only; commodity names are resolved once on the main thread
  from `CommodityList` — the existing overlay-names path (GameSurfaceView.swift:176–181) — keyed by
  the slot index the snapshot's hold carries. No live tick counter, no scheduled text; numeric text
  uses fixed-width digits (FR-004, FR-013).
- **C29 — Strings and accessibility**: every user-facing string goes through the catalog — a key
  in `Localizable.xcstrings`, a member in `UserFacingText`, no `defaultValue`, English only
  (SKY-15, Sources/SwiftSkyPlatform/UserFacingText.swift:4–8). The screen meets Principle IV:
  Dynamic Type, VoiceOver labels, contrast not by colour alone (FR-013).

## The arguments

- **C30 — `--debug-docked`**: the simulation starts with `screenOpen = true` (the C20 initial
  condition); the model starts closed; the first frame's open-state change publishes under C6 and
  the screen appears within a frame or two of launch (the launch edge case). Instrumented builds
  only.
- **C31 — `--debug-docked-quiet`**: the same initial condition, plus the channel fully suppressed
  (no publish ever fires) and the model created open (C15's exception) — so the screen's presence is
  measurable apart from the channel's cost, SKY-91's A/B method. Instrumented builds only.
  Both arguments are parsed where the existing debug launch arguments are parsed and are absent —
  string and behaviour — from non-instrumented builds, which `Scripts/verify.sh`'s Release strings
  check enforces the way it does for 001 check 27's strings.

## The surface's VoiceOver hiding

- **C32 — The rule**: while a screen is open, the surface is hidden from assistive technology —
  `accessibilityElementsHidden = true` on the `UIView` (iOS), `setAccessibilityHidden(true)` on
  the `NSView` (macOS) — set at the platform representable level, driven by the model's `isOpen`
  (C16); when the screen closes, the surface's 001 FR-009 accessible description returns unchanged
  (FR-014). The view hidden is `MetalSurfaceView`, today's accessibility element
  (MetalSurfaceView.swift:83–87).
  *Amendment (SKY-92 phase 7, 2026-12-14): this originally named
  `setAccessibilityElementsHidden(true)` on the `NSView`, a method AppKit does not have; the landed
  code applies the same tested mapping through `setAccessibilityHidden`, AppKit's actual
  accessibility-hidden attribute (surfacing as the `AXHidden` attribute quickstart check 12
  verified) — phase 5's disclosed deviation, folded in.*
- **C33 — The pure mapping**: `surfaceHidden(screenOpen:) → Bool` — `true` while open, `false` while
  closed — is a pure platform-layer value, headless-testable; the representable's
  `updateUIView`/`updateNSView` apply it (FR-014). The mapping is the contract; the per-platform
  spelling is the mechanism named in C32.
