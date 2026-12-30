# Research: Active Pause (033)

**R1 Where the flag lives.** Decision: `SimulationState.paused`, obeyed inside `advance`. Why: FR-002 says
"any entry point", and it is testable without a loop. `internal(set)`, so `togglePause` is the only way in.
No paused game can become docked, since docking happens only inside a tick. Rejected: a frame-loop flag.

**R2 Holding the drawn ship.** Decision: do not feed the `TimeAccumulator` while paused. Why: it keeps
`unconsumed`, so `tickFraction`, `previousPose` and the drawn pose are bit-identical; `lastTimestamp`
still moves, so nothing is caught up. Orders never move the ship (only `undock`, which cannot happen).
Rejected: passing 0 elapsed (same result, less clear); resetting the accumulator (a visible step).

**R3 Input while paused.** Unchanged: events are applied at the frame boundary as always. A move order
predicts its path and the overlay draws it. A jump order is accepted but, as in flight, draws nothing
while aligning. Mid-transition orders are still refused, and the fade and jump effect hold.

**R4 Publishing.** Decision: a `Bool` compare after the counted stretch and a hop with its own sequence.
Why: `ScreenChannel` returns early unless docked, and `ScreenModel.apply` drops any sequence not above
the last one, so sharing a counter would drop publishes. Rejected: a field in `ScreenSnapshot`.

**R5 HUD textures.** Decision: platform makes `CGImage`s, rendering makes textures through
`SpriteTexture.make` and draws with `ship.pipelineState`. Why: 001 FR-007a, and the rendering layer holds
no wording. `MTLTexture` is not `Sendable` in the SDK, hence the immutable `@unchecked Sendable` class;
`MTLDevice` and `MTLCommandQueue` are, so the builder can run on the main thread while the loop draws.
`SpriteTexture.make` takes `ShipImageBitmap`, which only reads files, hence the `CGImage` initialiser.
Rejected: the glyph atlas (13 pt debug font, no Dynamic Type); SwiftUI text over the surface (FR-007a).

**R6 The black-surface checks.** `specs/021-.../probe.sh` expects one draw and one pipeline binding per
present on iOS, and 001/002 expect a black surface with the `--no-*` arguments. The iOS button breaks
both. Decision: `--no-pause-hud`, the `--no-ship` precedent. macOS draws no HUD unless paused.

**R7 Key.** `onKeyPress(_:phases:)` with `.down` only ignores key repeat. The surface has focus exactly
when not docked; on the docked screen Space goes to the focused control, and the toggle would be refused.

**R8 Dynamic Type.** iOS follows the content size, also while running. macOS has no app-wide Dynamic
Type: `dynamicTypeSize` does not change and `NSFont.preferredFont` gives a fixed size. FR-006's "follows
the text size" is therefore met on iOS; macOS shows the standard `.title2` size.

**R9 Model across a loop restart.** `ScreenModel` outlives `FrameLoop`, and a loaded game is never paused,
so a new loop has to replace the flag the old one left. Decision: `PausePublisher` publishes on a loop's
first frame as well as on a change, and the sequence is the system uptime in nanoseconds, so a new loop's
publishes always follow the old one's, one still on its way included. Rejected: resetting the model when a
loop starts (such a late publish would then apply). The docked publishes still count from 1 in every loop
(025); that is left as it is.
