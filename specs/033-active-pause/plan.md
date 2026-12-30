# Implementation Plan: Active Pause (033, SKY-94)

**Branch**: `033-active-pause` | **Spec**: [spec.md](spec.md)
**Docs**: [research.md](research.md), [quickstart.md](quickstart.md) (no data model or contracts)

## Summary

One flag, `SimulationState.paused`, obeyed by both `advance` overloads; the frame loop stops feeding the
accumulator and publishes changes; "Paused" and the iOS button are quads in the sprite pipeline.

## Technical Context

Swift 6, iOS 26 / macOS 26. Metal, CoreText, CoreGraphics, SwiftUI; no new dependency, no new shader.
Nothing is saved. Tests: Swift Testing through `swift test` (`verify.sh`), no Metal device.

## Constitution Check (v1.1.0)

| Principle | Result |
|---|---|
| I. Architecture | PASS: rule in Simulation; placement and drawing in Rendering, which gets bitmaps and no wording; input, text and accessibility in Platform |
| II. Tests | PASS: rule, placement, key default, strings and model ordering are tested; drawing and wiring by hand |
| III. Performance | PASS if measured: no per-frame allocation; SC-004 `allocs=0`, frame times before and after |
| IV. Accessibility | PASS: announcement, surface value, custom action, magic tap; Dynamic Type on iOS (research R8) |
| V. Simplicity | PASS: one flag, one key struct the spec asks for, no settings screen |

Re-checked after design: unchanged.

## Design and signatures

Logic: `public internal(set) var paused` (false in `init`) on `SimulationState`, and in new
`Pause.swift` `public mutating func togglePause()`, which does nothing while docked. Both `inout previousPose` overloads of `Simulation.advance` (the other two call them) start with
`guard ticks > 0, !state.paused else { return state }`. `==` includes the flag; `StateBits.bits` adds it.
`SavedGame` is unchanged, so a load is unpaused.

Rendering, new files:

```swift
public enum PauseHUDPlacement {          // pure; rects in view points, top-left origin
    public static let buttonSide = 44.0, margin = 16.0
    public static func buttonRect(surface: RenderSurface) -> CGRect
    public static func buttonContains(_ viewPoint: Vector2, surface: RenderSurface) -> Bool
    public static func labelRect(size: CGSize, surface: RenderSurface, showsButton: Bool) -> CGRect
}
public struct PauseHUDImages: Sendable { word, pause, resume: CGImage; wordSize: CGSize }
public final class PauseHUDTextures: @unchecked Sendable, Equatable   // immutable; == is identity
public struct PauseHUDBuilder: Sendable {                             // device + command queue
    public func textures(_ images: PauseHUDImages) throws(RendererError) -> PauseHUDTextures
}
// Renderer: public let pauseHUDBuilder; public var pauseHUD: PauseHUDTextures?
```

- Button: top right, inside the insets plus margin. Label: centred in the safe width, at the top
  margin; moved 8 pt below the button if the two would overlap (large text, narrow window).
  Origins are rounded to whole pixels; corners go to clip space as in `BodySpritePlacement`.
- Encoded after the jump fade and before the debug text: the label while `state.paused`; on iOS the
  button while `state.docked == nil` (pause symbol running, resume symbol paused).
- `ShipImageBitmap` gets an `init` from a `CGImage` (moved out of its URL init) for `SpriteTexture.make`.
- New `RendererError.pauseHUDUnavailable(reason:)`: fails setup; a failed rebuild keeps the old ones.
- Instrumented builds: `--no-pause-hud` draws neither (research R6).

Platform:

```swift
struct KeyBindings { var pause: KeyEquivalent = .space }             // KeyBindings.swift
enum PauseHUDBitmaps { @MainActor static func images(...) -> PauseHUDImages }  // PauseHUDBitmaps.swift
// SurfaceEvent: case pauseToggleRequested, pauseHUDChanged(PauseHUDTextures)
// ScreenModel:  private(set) var paused = false
//               func apply(paused: Bool, sequence: UInt64)          // own last-applied sequence
```

- Bitmaps at 3x: the word in white on a dark rounded plate, `.title2` preferred font (`UIFont` for the
  current content size; `NSFont` on macOS); the two symbols drawn with CoreGraphics on the same plate.
- `buildSetup` builds the first textures. `.onChange(of: dynamicTypeSize)` rebuilds on the main thread
  and posts `pauseHUDChanged`; the loop swaps `renderer.pauseHUD` at the frame boundary.
- `FrameLoop`: `apply` handles the two cases (`state.togglePause()`, the swap). Step 4 is
  `let ticks = state.paused ? 0 : accumulator.consume(elapsed: elapsed)`; the clock is still read and
  `lastTimestamp` updated. Beside `publishScreenSnapshot()`: when `PausePublisher` says so (first
  frame, then changes), hop `model.apply(paused:sequence:)` (research R9). Not through `ScreenChannel`.
- `GameSurfaceView`: holds `KeyBindings`; `.onKeyPress(keys.pause, phases: .down)` beside `j`, so a
  held key toggles once; on `model.paused` change posts `AccessibilityNotification.Announcement`.
- `MetalSurface` gains `paused`; `update…View` sets the value ("Paused" or `nil`) and one custom action
  (Pause or Resume) on both platforms. iOS: `accessibilityPerformMagicTap` posts the toggle.
- iOS `tapped(_:)` posts every tap as a move order; the loop toggles instead when the drawn button contains
  it (`Renderer.showsPauseButton`, also the draw's condition), so an undrawn button takes no taps.
- Strings (`UserFacingText`, catalog): `pause.paused`, `pause.resumed`, `pause.action.pause`,
  `pause.action.resume`, `failure.pauseHUDUnavailable`.

## Files

```text
Sources/SwiftSkySimulation/  Pause (new); SimulationState, Simulation
Sources/SwiftSkyRendering/   PauseHUDPlacement, PauseHUD (new); Renderer, ShipImageBitmap, RendererError
Sources/SwiftSkyPlatform/    KeyBindings, PauseHUDBitmaps, PausePublisher (new); SurfaceEvent, FrameLoop, ScreenModel,
                             GameSurfaceView, MetalSurface{Representable,View}, UserFacingText, catalog
Tests (three targets), Scripts/verify.sh (Release strings: no-pause-hud), 021 probe.sh, CLAUDE.md
```

## Tests

- Simulation: no tick in either overload (state bits and `previousPose` unchanged, mid-jump and with
  damaged shields too); an order given while paused is flown on resume, a dock order at the ship's own
  dock docks then; refused while docked; new and loaded states are unpaused.
- Placement: wide, tall, square, narrow at 1x, 2x, 3x, with and without insets; hit edges; no overlap;
  whole-pixel origins.
- Platform: the key default, the strings, a stale pause sequence dropped, the `--no-pause-hud` option.

## Memory and performance

Textures with mips: under 1.5 MB at the largest text size. No per-frame allocation: at most two quads,
only while needed. Toggle and swap frames count as `eventallocs`; the publish hop is not counted.

## Complexity Tracking

| Addition | Why needed | Simpler alternative rejected |
|---|---|---|
| Textures built off the loop thread and posted | Text size changes at run time (FR-006) | Building on the loop thread stalls a frame |
| Second publish sequence in the model | Pause is published whether or not a screen is involved | `ScreenChannel` publishes only around docking |
| `--no-pause-hud` | The iOS button adds a draw that 001 checks 4, 5 and the black-surface checks do not expect | Loosening those checks |
