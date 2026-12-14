# Research: Camera Follows the Ship

**Feature**: `023-camera-follows-ship` | **Date**: 2026-12-13 | **Spec**: [spec.md](./spec.md)

The spec answered its own clarifications in its Clarifications section (instrumented builds only; a
frame is always drawn before input converts; the camera stays a plain value). The items below are the
unknowns the Technical Context surfaced, resolved from the repo's own code and specs — no network
access was needed or used. Every decision follows the Decision / Rationale / Alternatives format.

## R1 — The centre on `Camera`: a required parameter, the old initialiser replaced

- **Decision**: `Camera.init?(surface: RenderSurface, centre: Vector2)` — the only initialiser; the
  005 signature `init?(surface:)` is **removed**, not kept alongside. The centre is stored as
  `public let centre: Vector2`, making the camera a 32-byte value (four `Double`s). A centre that is
  not finite in either coordinate returns `nil`, exactly like an unusable surface (FR-001, FR-005).
- **Rationale**: FR-001 asks for a required parameter with no default "so every caller states which
  world point sits at the centre of the surface". Keeping a defaulting `init?(surface:)` would leave
  a second way to build a camera that silently means (0, 0) — precisely the fixed camera this
  feature replaces. There are exactly three production callers (`ShipSpritePlacement`,
  `OrderOverlay`, `MoveOrderRequest`) plus `FrameLoop` (new) and the tests; all are updated in this
  feature, so nothing is left compiling against the old shape. `Vector2` carries the centre for the
  same reason 005 research R2 chose it for the other spaces: it is already the type of the ship's
  position, so 013's blended pose feeds the camera without conversion, and `Double` end to end is
  what keeps the 1e-9 round trip reachable.
- **Alternatives considered**: keeping `init?(surface:)` as a (0, 0) convenience (rejected: FR-001
  forbids the default, and 005 equivalence is one explicit `centre: .zero` away in the tests);
  storing `centreX` / `centreY` as two bare `Double`s (rejected: the centre is one point and is
  compared and passed as one — a `Vector2` reads better and costs nothing); a `Camera` subclass or
  variant per mode (rejected under Principle V: no mode exists — the centre is just a value).

## R2 — The mappings: subtract the centre, in an order that keeps 005 bit-identical

- **Decision**: with centre c = (cx, cy) and half-extents w/2, h/2 (unchanged from 005):
  - world → view: `(w/2 + x − cx, h/2 − (y − cy))`
  - view → world: `(cx + vx − w/2, cy + h/2 − vy)`
  - world → clip: `((x − cx) ÷ (w/2), (y − cy) ÷ (h/2))` — subtract first, then divide, as 005
    research R4 divided rather than multiplying by a reciprocal.
- **Rationale**: the algebra closes: the world point c maps to `(w/2, h/2)`, the centre of the whole
  surface (FR-002), and `world(fromView: view(fromWorld: p))` returns p up to the same few ulps 005
  had — the added subtract is exact-magnitude arithmetic on values within ±10⁶ points, so FR-003's
  1e-9 bound holds with the same margin 005 research R5 computed. With c = (0, 0) every formula
  reduces to the 005 one **bit for bit**: `x − 0` is `x` (signed zeros included: `−0 − 0 = −0`),
  so `w/2 + x − 0` is 005's `w/2 + x` exactly, and `(x − 0) ÷ (w/2)` is 005's division on the same
  operands — FR-004's "reproduces the corresponding 005 result exactly" is structural, not merely
  tested. The view centre stays the whole surface's centre (`halfWidth`, `halfHeight` from 005
  FR-003/FR-004); `safeAreaInsets` is still not read.
- **Alternatives considered**: mapping via a composed translate-then-project step object (rejected
  under Principle V: an abstraction over two subtractions); carrying the centre as a matrix (rejected:
  the project has no matrix machinery, and 005 chose explicit arithmetic over matrices for exactly
  this testability).

## R3 — Who sets the centre: the frame loop, every frame, from the blended pose

- **Decision**: `FrameLoop.drawFrame` gains step 4c, after the blended pose (step 4b) and before the
  draw (step 5): `let camera = Camera(surface: surface, centre: shipPose.position)`. The centre is
  the ship's **blended position only** (013's `ShipPose.blended`); the heading is ignored, so the
  view never rotates (FR-006). Under `--no-interpolation` the tick pose is the drawn pose, and the
  centre follows it the same way.
- **Rationale**: FR-006 names the frame loop as the setter, and the loop is where the drawn pose
  already exists — one line, no new state. Building the camera once per frame and handing it down
  (R5) makes FR-007's "the same camera with the same centre" a structural fact: there is exactly one
  camera per frame, so the sprite, the overlay and the grid cannot disagree. Rebuilding rather than
  updating in place is 005 FR-007's rule, carried over verbatim (spec Clarifications). The build is
  four divisions and a 32-byte store — allocation-free (FR-010), the same cost 005's initialiser
  already had, now paid once per frame instead of three times (sprite, overlay, input) as today.
- **Alternatives considered**: the renderer deriving the centre from the `shipPose` it already
  receives (rejected: it hides FR-006's decision inside the renderer, and the frame loop still needs
  the camera for input — the centre would be set in two places); the renderer owning an updatable
  camera mutated per frame (rejected: 005 FR-007 and the spec's Clarifications both say no);
  setting the centre from `state.ship.position` instead of the blended pose (rejected: FR-006 says
  the blended pose — the drawn ship is what must stay centred).

## R4 — The last drawn camera: kept by the frame loop, no locking

- **Decision**: `FrameLoop` gains one loop-thread stored property, `private var lastDrawnCamera:
  Camera?`. It is written in step 5 when `renderer.render` returns `true` (the frame was drawn and
  presented) and read in step 1's `applyPendingEvents` to convert a `MoveOrderRequest`. `nil` until
  the first presented frame. No mutex, queue or atomic is added.
- **Rationale**: FR-008 and the spec's Key Entities make "the camera the last frame was drawn with"
  a loop-owned value, and the spec's Assumptions say it must be available "without new locking or
  queueing". That is already true: both the write (step 5) and the read (step 1, at the frame
  boundary) happen on the loop thread inside `metalDisplayLink(_:needsUpdate:)`, inside the same
  isolation discipline `FrameLoop` documents — every `private var` is touched only on the loop's
  run loop (FR-029, FR-031). Updating only on a *presented* frame is what "the last frame was
  **drawn** with" says: frames the renderer skipped (no drawable) were not drawn, so the player is
  still looking at the previous frame, and a tap must convert through that frame's camera. In
  practice `lastDrawnCamera` is non-`nil` whenever input can arrive (the spec's Clarification: the
  loop draws from launch), and `nil` merely yields the existing `.noCamera` outcome (R6).
- **Alternatives considered**: storing just the centre and rebuilding the camera against the current
  surface at conversion time (rejected: after a resize in the same event drain, the surface is no
  longer the one the drawn frame used — the tap would convert against geometry the player never
  saw; the stored `Camera` is the exact transform, surface and centre in one value); a
  mutex-guarded property or atomic (rejected: no second thread ever touches it); storing the camera
  even for skipped frames (rejected: a skipped frame was not drawn — the rule is the *drawn* frame's
  camera, and the distinction costs one `if`).

## R5 — Drawing through the camera they are handed

- **Decision**: `Renderer.render` gains a `camera: Camera?` parameter (after `poseTick`);
  `encodeShip` and `encodeOrderOverlay` take the camera; `ShipSpritePlacement` becomes
  `init?(position:heading:camera:surface:)` and `OrderOverlay` `init?(state:shipPose:poseTick:camera:surface:)`
  — each receives the camera instead of building one, and each returns `nil` when the camera is
  `nil`. A `nil` camera changes what the frame draws, not whether it draws: the background quad and
  text still present; no world content does.
- **Rationale**: the spec says the sprite and the overlay "draw through the camera they are handed".
  With R3 there is one camera per frame, so handing it down replaces three per-frame camera builds
  (sprite, overlay's own placement, input) with one. Each placement still needs the `surface` —
  `ShipSpritePlacement` uses `surface.backingScale` for whole-pixel rounding and the pixel extents
  for clip space, which the camera does not carry — so both parameters are passed; the redundancy is
  honest (the camera is the frame's transform, the surface is the frame's raster target). A `nil`
  camera is FR-005's "no camera" and reuses the precedent 007 FR-012 already set — no camera, no
  placement, the frame still presents — rather than inventing a new skip path. It cannot happen in
  practice (the ship's position is finite, so the blended position is finite), which is exactly why
  the cheap, uniform response is right.
- **Alternatives considered**: skipping the frame when the camera is `nil` (rejected: the skip path
  is for surfaces that cannot be drawn at all; a usable drawable should not freeze on the last
  frame); a non-optional `Camera` parameter with the loop pre-skipping (rejected: it moves FR-005's
  "no camera" case into a second place, and the renderer already handles nil placements);
  `ShipSpritePlacement` building its own `Camera(surface:centre:)` from a passed centre (rejected:
  three builds per frame to no gain, and the "same camera" guarantee becomes a convention again).

## R6 — Input through the drawn camera: `apply(to:camera:)`

- **Decision**: `MoveOrderRequest.apply` becomes `func apply(to state: inout SimulationState, camera:
  Camera?) -> MoveOrderOutcome`. The surface parameter is removed. `nil` camera → `.noCamera`, state
  unchanged; otherwise `destination = camera.world(fromView: viewPoint)` and the outcome is
  unchanged. The frame loop's step 1 calls `request.apply(to: &state, camera: lastDrawnCamera)`.
- **Rationale**: the camera value *is* the transform the last frame was drawn with — its
  half-extents are the drawn frame's surface, its centre is the drawn frame's centre — so the tap
  lands on the world point that was under the finger in the frame the player saw (FR-008, SC-002,
  the "tap between frames" edge case). This deliberately changes 008's rule that a request converts
  "against the surface as it stands after every earlier event in the same drain": the surface can
  now change under a camera that did not, and the spec resolves the conflict in the camera's favour
  (the player saw the drawn frame, not the event queue's current surface). The outcome enum keeps
  `.noCamera` — its meaning shifts from "the surface had no camera" to "no frame has been drawn
  with a camera yet or the drawn frame had none", which is the same visible contract: the request
  is dropped, the state is unchanged. The request stays a pure, allocation-free function the tests
  check.
- **Alternatives considered**: keeping `apply(to:on:)` and adding a centre parameter (rejected:
  rebuilds the camera against the *current* surface — the geometry the player never saw); having
  the main thread convert to world before posting (rejected: it would need the camera on the main
  thread, adding the cross-thread read the spec's Assumptions forbid); applying the order with the
  *next* frame's camera (rejected: the spec's edge case explicitly calls the last drawn frame's
  world "the intended behaviour").

## R7 — The debug grid: procedural, in a fragment shader

- **Decision**: the grid is one new fragment function, `swiftsky_debug_grid_fragment`, reusing
  `swiftsky_quad_vertex` (the background quad's vertex shader) through a new pipeline state built
  once in `Renderer.init` under `#if SWIFTSKY_INSTRUMENTATION`. Per frame it receives 16 bytes of
  fragment uniforms via `setFragmentBytes` — the world point at surface pixel (0, 0), the world
  units per pixel (`1 / backingScale`), and the spacing — and computes, per pixel, the distance
  from the pixel's world point to the nearest grid line on each axis, drawing an `fwidth`-antialiased
  faint line where it is within half a pixel. A new `DebugWorldGrid` type in
  `Sources/SwiftSkyRendering/Debug/` holds the style constants, the pipeline and the encode call;
  `Renderer` exposes `public var drawsWorldGrid = false` (instrumented builds only), set once before
  the loop starts. A pipeline-creation failure is a `RendererError`, like the quad's and the ship's.
- **Rationale**: FR-009 folds in 011's check-25 rules — built once, no per-frame
  allocation — and the shader satisfies them by construction: no geometry, no vertex buffers, no
  capacity to reason about, nothing on the CPU hot path but one `setFragmentBytes` of a 16-byte
  stack value. The grid is world-fixed for free: the uniforms carry the camera, so the lines stay
  put in the world while the camera moves — exactly the scrolling effect the feature needs to show.
  The fragment cost is two `fmod`s and an `fwidth` per pixel over one fullscreen draw, negligible
  next to the fragment work the text and overlay already do. Making a failure fatal like the quad's
  (rather than optional like text's) is right for a developer build: a debug aid that silently fails
  makes the feature unverifiable, and instrumented builds are never shipped. Drawing order:
  background, grid, order overlay, ship, text — the aid sits under the gameplay elements it is
  there to make legible.
- **Alternatives considered**: CPU-computed line segments through the order overlay's line pipeline
  (rejected: needs a fixed inline capacity sized against every surface the app can ever show, adds
  per-frame loops to the counted stretch, and is more code for the same picture — the higher-risk
  option for check 25); drawing the grid as text glyphs (rejected: the text pipeline is
  screen-fixed, not world-fixed); enabling the grid in Debug builds generally rather than by
  argument (rejected: FR-009 makes the argument the switch, and the visible-output checks of
  001–003 expect their argument-less surfaces unchanged); excluding `swiftsky_debug_grid_fragment`
  from non-instrumented builds (rejected: SwiftPM compiles `Shaders.metal` into one shared
  metallib for every configuration — there is no per-configuration Metal compile to hang a
  `#if` on, and `Scripts/verify.sh:50-58` already records the repo's position that changing the
  shader build machinery is not worth it (there, to silence a build warning); the debug text
  pattern sets the actual precedent — instrumented-only Swift code drawing through shaders the
  shared metallib carries for every build (`DebugTextPattern.swift:8`) — so
  FR-009's exclusion is enforced on the Swift side — argument, parsing, pipeline and draw call —
  where the fragment function is unreachable without them; recorded in the plan's Complexity
  Tracking).

## R8 — The grid's look: 100-unit spacing, faint grey, uniform lines

- **Decision**: lines every **100 world units** (2.5 ship lengths), at multiples of 100 from the
  world origin, so world (0, 0) — where SKY-40's planet will sit — lies on a line crossing. Colour:
  faint grey, encoded sRGB (0.55, 0.55, 0.60) at 25 % strength, converted once to linear
  premultiplied exactly as `OrderOverlayStyle.colour` converts (014 research R5), blended `one` /
  `oneMinusSourceAlpha` over the black background. One-pixel antialiased lines. No major/minor
  distinction, no origin emphasis, no axis labels.
- **Rationale**: the spec fixes only "a faint grid fixed to the world" — the numbers are this
  feature's to choose and to keep in one place (`DebugWorldGrid`, like `OrderOverlayStyle`). 100
  units puts 5–20 lines on any realistic surface (a 1,001 × 667 window shows ~10 × 7): dense enough
  that motion is obvious in every direction, sparse enough not to strobe at the ship's ~200 pt/s²
  acceleration. Grey-blue over black reads as "scaffolding", visually distinct from the cyan-green
  gameplay overlay; 25 % strength is faint but visible on both an XDR and an sRGB panel. Uniform
  lines are the YAGNI answer: nothing in the spec asks for axes or emphasis, and the planet's own
  feature (SKY-40) will mark the origin far better than a brighter crossing could.
- **Alternatives considered**: 50-unit spacing (rejected: at speed the lines flicker past too fast
  to read as a stable grid); 250-unit (rejected: a small window shows fewer than a dozen lines and
  slow motion is hard to see); adaptive spacing by zoom (rejected: no zoom exists — SKY-45);
  distinguishing the origin axes (rejected: no requirement, double the style surface).

## R9 — The argument: parsed where the other debug arguments are

- **Decision**: `DebugWorldGridOption` — a one-flag option type exactly like `DebugCargoOption` —
  added to `GameSurfaceView.swift` under `#if SWIFTSKY_INSTRUMENTATION`, with
  `static let argument = "--debug-world-grid"` and `init(arguments: [String])` reading
  `arguments.contains`. Parsed in `buildSetup()` beside the other debug arguments;
  `renderer.drawsWorldGrid = option.draws`. Nothing exists outside the conditional, so plain
  Release has neither the string nor the parsing — the `verify.sh` Release-instrumentation check
  (001 check 27) keeps passing untouched.
- **Rationale**: the spec's Clarification points at the existing precedent
  (`GameSurfaceView.swift`'s debug launch arguments) and names the reason: only the instrumented
  build runs 011's check 25, which must see the grid to prove it allocates nothing. Double-dash
  arguments, like all the others, so AppKit's `-Key value` domain never reads them and nothing
  persists between launches. The type is testable because `swift test` builds Debug, which carries
  `SWIFTSKY_INSTRUMENTATION` (`Package.swift`: `.define("SWIFTSKY_INSTRUMENTATION",
  .when(configuration: .debug))`) — the same reason `DebugShipOptionsTests` and
  `DebugCargoOptionTests` exist and run headless today.
- **Alternatives considered**: an environment variable (rejected: every existing debug switch is a
  launch argument; a second mechanism is complexity); parsing in the renderer (rejected: the
  renderer is handed its configuration, it does not read the process — all five existing arguments
  are parsed in the platform layer); `UserDefaults` (rejected: persists between launches, the
  opposite of what a debug aid wants).

## R10 — Tests: extend the existing suites, one new file for the option

- **Decision**:
  - `CameraTests` (rendering): every existing test gains an explicit centre (`.zero` keeps each 005
    expectation as its own case — FR-004 tested, not assumed); new cases for the world point c
    mapping to the surface centre, the round trip at non-zero centres (including 1,001 × 667 at
    1×, 2×, 3×), clip edges offset by a centre, and `nil` for NaN/±∞ centres in either coordinate.
  - `ShipSpritePlacementTests`: centre = ship position → the sprite's centre at the surface centre
    for any ship position; `nil` camera → `nil` placement; centre (0, 0) keeps the existing
    expectations.
  - `OrderOverlayTests`: the camera is passed in (the helper builds one); expectations unchanged —
    with a centre that is not the ship's position the overlay's points move with it.
  - `MoveOrderRequestTests` (platform): a tap at the surface centre orders the camera's centre; a
    tap at view offset d orders `c + (dx, −dy)`; `nil` camera → `.noCamera`, state unchanged; a
    non-finite destination still → `.invalidDestination`.
  - `DebugWorldGridOptionTests` (platform, new): `draws` true only with the argument; independent
    of the other arguments; the argument string matches the contract.
  - `./Scripts/verify.sh` is unchanged — it already builds every destination and runs all of these.
- **Rationale**: the new logic is exactly where the existing suites already live, and 005/008/013
  established the pattern of extending a suite in place when a type's contract extends. The mapping
  tests need no GPU (Principle II); the grid's *drawing* is shader code, exempt as purely visual and
  validated by the quickstart's instrumented-build checks instead. FR-009's "does not exist in
  non-instrumented builds" is a structural check (by reading, like 013's check 11) plus the existing
  Release-instrumentation `strings` check in `verify.sh`.
- **Alternatives considered**: a new `CameraFollowTests` suite (rejected: the centre is `Camera`'s
  contract, not a separate concept — splitting scatters one type's guarantees); testing through
  `FrameLoop` (rejected: it is Metal-bound and untestable headless, which is why 008 put conversion
  in `MoveOrderRequest` in the first place).

## R11 — Performance evidence: the measurement the feature owes

- **Decision**: structural evidence plus the before/after measurement Principle III requires: run
  011's check 25 by "the method" on both platforms — `main` before the change, this branch after —
  using `./Scripts/build-instrumented.sh` and 60-second runs with orders, recording the frame
  summaries' `allocs=` and frame times (quickstart check 14).
- **Rationale**: this feature touches the hottest path there is — every frame now builds a camera
  and (with the grid on) submits one more draw call — so SC-003 and FR-010 demand the numbers, not
  the argument. The structural case: `Camera` is a struct of four `Double`s with no reference or
  growable storage, built by four divisions; `lastDrawnCamera` is a 32-byte store on the loop
  thread; `apply(to:camera:)` is pure arithmetic; the grid's encode is one `setFragmentBytes` of a
  stack value. Nothing allocates by construction — the measurement is there to prove nothing
  *else* regressed (e.g. an accidental copy or the grid's pipeline state being consulted per frame).
- **Alternatives considered**: structural evidence alone (rejected: 005 could stop at structure
  because it touched no hot path — this one does; the constitution's before/after clause applies).
