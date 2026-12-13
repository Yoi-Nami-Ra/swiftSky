# Research: The Camera Follows the Ship

Decision record for [plan.md](./plan.md). Each entry: decision, rationale, alternatives considered. Code
names are those of the tree at `8884608`, the commit before any code change for this feature.

## R1 — The camera: a centre, subtracted first

**Decision**: `Camera` gains `public let centre: Vector2` and its initialiser becomes
`public init?(surface: RenderSurface, centre: Vector2)`, with no default. It returns `nil` for what it
returned `nil` for before, and also when `centre.x` or `centre.y` is not finite (FR-005). The mappings:

| Mapping | Code | FR-002 |
|---------|------|--------|
| world → view | `Vector2(x: halfWidth + (world.x - centre.x), y: halfHeight - (world.y - centre.y))` | `(w/2 + (x − cx), h/2 − (y − cy))` |
| view → world | `Vector2(x: centre.x + (view.x - halfWidth), y: centre.y + (halfHeight - view.y))` | `(cx + (vx − w/2), cy + (h/2 − vy))` |
| world → clip | `Vector2(x: (world.x - centre.x) / halfWidth, y: (world.y - centre.y) / halfHeight)` | `((x − cx) ÷ (w/2), (y − cy) ÷ (h/2))` |

**Rationale**:
- The centre is subtracted before the half-extent is added, so `view(fromWorld: centre)` is
  `(halfWidth + 0, halfHeight − 0)`: exactly the surface centre for **every** finite centre, with no
  rounding to argue about (FR-002). Adding the half-extent first, `(halfWidth + x) − cx`, would lose
  low bits at a large `cx`.
- `clip(fromWorld: centre)` is `0 / halfWidth = 0` exactly, and the edges still land on exactly ±1
  (005 R4: division, not a reciprocal).
- With the centre at the origin the results are the ones 005 gave. `x − 0` and `y − 0` are exact, and
  every result is bit-identical (FR-003, SC-005) with one harmless exception: view → world at the
  surface centre was `−0.0` (`vx − w/2` with both equal) and is now `+0.0` (`0 + (−0.0)`). The two compare
  equal, and `Vector2`'s `==` and `setOrder` treat them alike; no test compares bits of a camera
  result (`StateBits` is the logic layer's).
- A non-finite centre is the same kind of unusable input as a bad scale, so the same answer (`nil`)
  keeps every caller's existing "no camera → draw nothing, drop the order" path (FR-005, FR-010).
- The stored `centre` makes `Camera: Equatable` compare centres as well. 005's C4 (two surfaces that
  differ only in safe-area insets give equal cameras) and C5 (the same point size at 1×, 2×, 3× gives
  equal cameras) still hold for the same centre.

**Alternatives considered**:
- *A `centre` property with a default of `.zero`*: forbidden by FR-001; it is exactly the accidental
  fallback to the origin the spec rules out.
- *A mutable centre, or `moved(to:)`*: 005 FR-007 asks for a plain value rebuilt, not updated in place,
  and a rebuild is four `Double`s.
- *A camera protocol with fixed and following implementations*: no second implementation exists
  (Principle V).

## R2 — One camera per frame reaches the sprite, the overlay and the grid

**Decision**: `Renderer.render` builds the frame's camera once, `Camera(surface: surface, centre:
cameraCentre)`, and passes that value to what it draws:

- `ShipSpritePlacement(position:heading:camera:surface:)`, no longer failable;
- `OrderOverlay(state:shipPose:poseTick:camera:surface:)`, still failable (no order, arrived, empty
  path) but no longer for a missing camera;
- `WorldGrid(camera:surface:)` (instrumented builds).

When `Camera(…)` is `nil` the background is still drawn and nothing of the world is, exactly what happens
today when each builder finds no camera (007 FR-012, 014 FR-015). The overlay builds the ship's placement
with the camera it was given, so the ring's centre and the sprite agree by construction (014 R8 still
holds).

**Rationale**:
- FR-008 says everything in the world is drawn through *that one* camera. Building it once and passing
  it makes "the same camera" a fact of the code, not a convention three call sites must keep: no two
  parts can be given different centres.
- The camera is a value of four `Double`s and the `centre`; passing it is free, and building it once
  per frame (not three times) is cheaper than the status quo.
- The failable branches that only existed for "no camera" disappear from the two builders; the case is
  tested once, where it is decided (`CameraTests`).
- The builders still take the `surface`: the sprite needs the pixel size and the backing scale for the
  whole-pixel snap and the clip conversion. The two must come from the same surface; both are built from
  the one `surface` argument of `render`, and the tests build both from one surface.

**Alternatives considered**:
- *Pass `centre` to each builder and let it build its own camera* (three cameras per frame): works, but
  nothing but care stops one of three call sites from passing a different centre, which is the drift
  FR-008 is written against.
- *Make `Camera` carry the surface's pixel size and scale*: would let the builders take the camera alone,
  but widens 005's pure-points camera (005 FR-006: identical results at every scale) with pixel facts.
- *The frame loop builds the camera and passes it to `render`*: puts a rendering type in the loop's
  per-frame path for no gain; the loop only needs the centre (R4).

## R3 — Where the rule "the centre is the drawn position" lives

**Decision**: in `FrameLoop.drawFrame`, step 4b, one line beside the drawn pose and `poseTick`:
`let cameraCentre = shipPose.position`. It is passed to `render(…, cameraCentre:, …)` and, if the frame
was presented, recorded (R4). `render` does not decide it.

**Rationale**: the same reason 014 R2 gave for `poseTick`: only the loop knows which pose it drew
(blended, or the tick's under `--no-interpolation`), and the platform layer is where "follow the ship"
is a policy. Renderer and loop then cannot disagree, since both receive the one value; and no second
place restates the rule (FR-007: the drawn position, never the latest tick's).

**Alternatives considered**: *`render` uses `shipPose.position`, and the loop separately stores
`shipPose.position`*: the rule is written twice, and a later change (a lead, a dead zone, a different
target) would have to remember both.

## R4 — The centre orders are read against

**Decision**: a private stored property of `FrameLoop`, beside `previousPose`:
`private var lastDrawnCentre = ShipPose(SimulationState().ship).position`. Step 5 sets it, right after
`render` returns: `if presented { lastDrawnCentre = cameraCentre }`. Nothing else writes it;
`applyPendingEvents`, which the paused loop's own drain also uses, reads it.

**Rationale**:
- Only a frame that was drawn and presented moves the centre; a skipped frame (`render` returned `false`)
  leaves it, and before the first one it is the ship's starting position (spec Clarifications).
- Events are applied in step 1, before the frame's pose exists, so the centre has to be state from the
  *previous* frame; the loop owns it (FR-015, 001 FR-015: no global).
- A `.notRenderable` frame (step 2) never reaches step 5: unchanged centre, as required.
- The rule is one `if` in a class no headless test can build (it owns a `CAMetalDisplayLink`). It is
  checked by review and by quickstart check 22 (hide, show, order at once). The conversion it feeds is
  pure and tested (R5).

**Alternatives considered**:
- *A `LastDrawnCentre` value type with `frameEnded(presented:centre:)`*, so the `if` can be unit-tested: a
  type, a file and a test suite for one `if` (Principle V).
- *Read the ship's position at apply time*: a different, wrong centre (the latest tick, ahead of what the
  player saw).
- *Have `render` return the centre it drew*: changes its return type for the one caller that already has
  the value.

## R5 — The order conversion

**Decision**: `MoveOrderRequest.apply(to:on:centre:)`, with `centre` required and no default; it builds
`Camera(surface: surface, centre: centre)` and otherwise behaves as before: `nil` camera →
`.noCamera`; a destination `setOrder` rejects → `.invalidDestination`. `FrameLoop.applyPendingEvents`
passes `lastDrawnCentre`. The request itself, `SurfaceEvent.moveOrderRequested`, the iOS recogniser
and the macOS click are unchanged, so both platforms use one conversion (FR-009).

**Rationale**: the conversion stays pure and testable (`MoveOrderRequestTests`); the surface rule of 008
(the surface in effect at the event's place in the queue) is untouched; only the centre is new, and it is
the last drawn one for every event in a drain, so several orders in one frame all convert the same way and
the last wins (spec Edge Cases).

**Alternatives considered**: *convert on the main thread with a published centre*: reintroduces the race
008 R2 removed.

## R6 — Precision: the GPU never sees a far coordinate

**Decision**: every position is made relative to the camera in `Double` on the CPU before it becomes a
`Float`. The sprite, the overlay's points, the marker and the highlight are `halfWidth + (x − cx)` (view
points) times the scale, which is bounded by how far the thing is from the ship, never by how far the ship
is from the origin. The grid sends its `phase`, the centre reduced modulo the spacing
(`centre.x.remainder(dividingBy: 100)`, exact in IEEE, in [−50, 50]), not the centre.

**Round trip (FR-004)**, worst case, for coordinates within ±10⁶: view → world adds `cx` (≤ 10⁶) to a
difference (≤ 10⁶ in size), so the sum is ≤ 2·10⁶ and rounds with error ≤ half an ulp(2·10⁶) =
2⁻³² ≈ 2.3·10⁻¹⁰; world → view subtracts `cx` (exact or ≤ 6·10⁻¹¹ error) and adds `halfWidth`
(≤ 6·10⁻¹¹ for results ≤ 10⁶). The total is below 3.5·10⁻¹⁰, under the 1e-9 the spec asks for. The test
checks it at the extremes, not only in the middle, since that is where the margin is smallest.

**Rationale**: `Float` has 24 bits; at 10⁶ units its spacing is 0.06 and a line drawn from absolute
positions would shimmer. Reducing in `Double` first also keeps the existing overlay shader's
`dot(p − p0, segment)` terms at screen scale.

**Alternatives considered**: *send the centre and subtract in the shader*: `Float` subtraction of two
large nearly equal numbers is the precision loss itself.

## R7 — Drawing the grid: one full-screen quad, or instanced lines

| | A. Full-screen quad, fragment shader | B. Instanced line quads | C. In the background's fragment shader |
|---|---|---|---|
| **New GPU code** | one fragment function, one pipeline state; reuses `swiftsky_quad_vertex` and the quad's vertex buffer | a vertex function (the overlay's line vertex joins consecutive points, so it cannot be reused for separate lines) and a fragment, or the overlay's; a pipeline | edits `swiftsky_quad_fragment`, shared by every build |
| **Per-frame data** | one 48-byte `setFragmentBytes` | a list of line positions (`2 × ⌈size / 100⌉ + 4`) | the same 48 bytes, but into the background draw |
| **Coverage of the whole surface** | always: the quad is the surface, at every size | needs a capacity; a surface wider than capacity × 100 units would leave the grid incomplete, or the code must loop, or a bigger fixed buffer must be chosen for "every size the app supports" | always |
| **Precision far from the origin** | CPU phase (R6); the shader sees offsets of at most half a surface plus one spacing | CPU computes each line's view position in `Double`, then `Float` | the same as A |
| **Cost** | one extra pass over every pixel, 4 vertices; cheap ALU (two `rint`s, two `abs`); `max` blending reads the tile, which is on-chip on Apple GPUs. Debug and instrumented only | fewer fragments (thin strips only), more vertices; each line a quad | folded into an existing pass: cheapest, but not removable |
| **Release (FR-013)** | the function is the only trace; the Swift side is under `#if` | the same, with two functions | the grid code runs in Release and cannot be switched out: **fails FR-013** |
| **Testable placement** | the phase (tested) | each line position (tested) | the phase |

**Decision**: A. It is the smaller change (one function, one pipeline, no vertex data), has no capacity to
get wrong, and its cost is irrelevant to the shipped game because it exists only in instrumented builds.
B's saving of fragment work does not matter at those sizes and costs a capacity decision the spec's "every
size the app supports" makes awkward. C is the simplest of all and is rejected on FR-013.

## R8 — The grid's look, and how it composes with the overlay

**Decision**: `WorldGridStyle`: spacing 100 world units (the spec's choice); line width 1 pt (1 px at 1×,
2 px at 2×, with the same one-pixel anti-aliased edge as the overlay, 014 R4); colour sRGB grey 0.12 in
every component, i.e. linear 0.0134, premultiplied, computed once as `OrderOverlayStyle.colour` is. The
pipeline blends with `max` (RGB and alpha, factors one), like the overlay's, so it is correct over the black
background and never darkens anything it is drawn over.

Per pixel the shader finds, on each axis, the distance in points from the pixel to the nearest line
(`|u − spacing × rint(u ÷ spacing)|` with `u` the offset from the camera centre plus the phase), converts
to pixels, takes coverage `clamp(halfWidthPx + 0.5 − d, 0, 1)` and the larger of the two axes' coverages
(so a crossing is not brighter), and returns `colour × coverage`.

**Rationale**:
- 0.12 sits under FR-012's 0.15 ceiling with room for the shader's own arithmetic, and on black is about
  31/255: faint, but visible when it moves.
- The overlay's darkest component is sRGB 0.35 × 85 % strength, about 0.32 once encoded. With `max`
  blending the stroke wins wherever its own value is larger, which is the stroke's whole interior.
- Exact positions, not snapped to whole pixels (clarification Q3): `centrePixels` is the unrounded surface
  centre, the same continuous mapping the overlay uses, so lines scroll without stepping.

**Where the spec is slightly loose**: SC-006 and US4.4 say the overlay's colour is *unchanged* where the
grid crosses it. At the anti-aliased fringe of a stroke, coverage falls below about 0.16, the stroke's
own value (0.085 × coverage, linear) drops below the grid's 0.0134, and `max` shows the grid's grey
instead of the stroke's fainter value: a difference of at most 0.0134 linear (about 0.12 in sRGB) on
the outermost fraction of a pixel. The interior of every stroke is exactly as without the grid. Treated as
met; quickstart checks 10 and 16 compare stroke centres, not fringes.

**Alternatives considered**: *"over" blending*: would let the grid brighten under overlapping strokes'
fringes differently, and 014 R5 explains why the overlay itself avoids it. *A brighter grid*: breaks
FR-012.

## R9 — FR-013: where "plain Release contains neither" holds, and where it stops

**What is excluded from plain Release**, all under `#if SWIFTSKY_INSTRUMENTATION` (Swift) as the other
debug code is:
- the switch's string `--debug-world-grid`, its parser `DebugWorldGridOption`, the `Renderer`'s
  `drawsWorldGrid` and the call that reads it;
- `WorldGrid`, `WorldGridStyle`, `WorldGridUniforms` and `WorldGridPipeline`, so the pipeline is never
  created and nothing can draw the grid;
- the `centre=` field of the order log line (the log lines are instrumented-only already).

**What is not**: SwiftPM compiles `Shaders.metal` into `default.metallib` for every configuration, and
the Metal compile gets no `SWIFTSKY_INSTRUMENTATION` define: `Package.swift` sets it for Swift and C
only (`layerSettings`, the C target's `cSettings`), and `build-instrumented.sh` adds it through
`SWIFT_ACTIVE_COMPILATION_CONDITIONS` and `GCC_PREPROCESSOR_DEFINITIONS`, neither of which is a Metal
setting. So `swiftsky_grid_fragment` is compiled into the Release shader library. The evidence is that
Release's `swiftSky_SwiftSkyRendering.bundle/Contents/Resources/default.metallib` already contains the
existing `swiftsky_*` function names (45 matches for `swiftsky` in the library of
`.build/release-check`), while the app's executable, the file `verify.sh` reads, does not.

**Decision**: state FR-013's boundary as: *plain Release has no way to select, create or draw the grid, and
no trace of the switch in its executable; its shader library holds one compiled but unreferenced
fragment function, as it holds every shader.* `verify.sh` checks the executable (the switch's string must
be absent from Release and present in the instrumented build) and does not look in the library.

**Rationale**: the alternatives each cost more than the trace is worth, and the trace is inert: no Swift
code in Release names the function, so `makeFunction(name:)` is never called for it.

**Alternatives considered**:
- *Pass a Metal define* (`MTL_PREPROCESSOR_DEFINITIONS`): whether Xcode forwards it to a Swift package's
  Metal compile is unproven here, and the shader file would then differ between the two builds; unneeded
  for the requirement as worded ("the switch and the grid" as a feature, with the check on the switch).
- *A second `.metal` file left out of Release*: `Package.swift` cannot exclude a source per
  configuration.
- *Check the library's strings in `verify.sh`*: would fail on the existing shaders' names for
  every build; there is nothing to check against.

## R10 — The launch switch

**Decision**: `DebugWorldGridOption` in `GameSurfaceView.swift`, inside the existing
`#if SWIFTSKY_INSTRUMENTATION` block, modelled on `DebugCargoOption`: `static let argument =
"--debug-world-grid"`, `var showsGrid: Bool`, `init(arguments:)`. `buildSetup` sets
`renderer.drawsWorldGrid = DebugWorldGridOption(arguments: arguments).showsGrid` beside
`renderer.drawsShip`. `drawsWorldGrid` is `false` by default, independent of every other switch (FR-011).
`DebugWorldGridOptionTests` follows `DebugCargoOptionTests`.

**Rationale**: one boolean, set once before the loop starts, read on the loop thread (the publishing
rule `drawsShip` already relies on). No new channel to the loop.

## R11 — The order log line

**Decision**: `OrderLogLine` gets `let centre: Vector2`, taken in `init(_:viewPoint:centre:path:)` from
`lastDrawnCentre` at the point the loop notes the line (step 1), and `Instrumentation.recordOrder`
appends ` centre=(x, y)` to every variant, applied and dropped: ordered
`order view=(…) world=(…) predicted=(…) ticks=… points=… arrives=… centre=(…)`, and
`order dropped view=(…) reason=… centre=(…)`. Appended at the end so the fields 010 SC-009 compares as
text (`predicted=` against the arrival line) keep their place.

**Rationale**: FR-018; SC-004's check recomputes the world point from the tap and the centre, so it must
be the centre the order was converted with, which is the one noted when the line is built. The line is
still written after the counted stretch. `OrderLogLine` stays scalars only (its test caps it at 128
bytes; one more `Vector2` should stay under that, and the existing test checks it).

## R12 — Allocation, and what Xcode 26.5 allows

**Per frame, the new code is**: `Camera(surface:centre:)` (a stack value), one `Vector2` read, the
`lastDrawnCentre` assignment (two `Double`s), and with the switch a `WorldGrid` value and one
`setFragmentBytes`. None of it creates an array, a closure, a string or a class instance, and none of
it loops. In the conversions that already loop (the overlay's `while`), nothing changes. A `for … in`
over a range stays out of everything that runs in the counted stretch (011 R12). The frame loop's one
existing `for event in events` is over an array and runs only when events were queued, counted as the
event's (011 FR-004).

**Compatibility**: the macOS app, the layers and the platform code must compile with Xcode 26.5 (Swift
6.3) as well as 27. The plan uses `Double.remainder(dividingBy:)`, `setFragmentBytes`, a
`MTLRenderPipelineDescriptor` with `.max` blending, `SIMD` types and `InlineArray`, all already used by
the tree or older than it. Nothing is added from a newer SDK. Only the tests need Xcode 27.

## R13 — Documentation updates (FR-017)

Mirroring how 001 marks "Amended by SKY-13": a short **"Amended by SKY-42 (023): …"** sentence, at the
place of the statement, naming what now holds. The earlier text stays.

**Earlier specs** (statements that no longer hold):
- `specs/005-game-space-camera/spec.md`: a note under the title; at the Overview's "View" bullet and the
  "Camera: fixed" line; FR-003 (fixed, "no … following") and FR-004 (formulas, "built from the render
  surface alone"); the Assumptions "No live wiring yet" (the camera is rebuilt every frame now, not "only
  when the surface changes") and "No world bounds" (the ship can no longer fly off screen and be lost).
- `specs/005-game-space-camera/contracts/camera.md`: the initialiser's signature and C6–C8 (the origin
  maps to the centre: now the camera's centre does); `data-model.md`: the fields.
- `specs/008-tap-to-order-ios/spec.md`: FR-006 and the "centre of the surface → world origin" scenario
  (now the camera's centre, of the last drawn frame); `contracts/tap-to-order.md` and `data-model.md`:
  `apply(to:on:)`.
- `specs/009-click-to-order-macos/spec.md`: the same scenario and the sentence that converts against the
  surface only.
- `specs/007-ship-sprite-rendering/contracts/ship-sprite.md` (and `data-model.md`): the placement's
  initialiser.
- `specs/014-order-overlay/spec.md`: the Out-of-scope line "the camera following the ship" (done by
  023); `contracts/order-overlay.md` C2 and C3 (and `data-model.md`): the initialiser and `render`.

**Left alone on purpose**: every `plan.md`, `research.md` and `tasks.md` of earlier features (records
of their time; 014 added `poseTick` without touching 001's and 002's `render` signatures either), and
001 and 013's contracts for `render`.

**`CLAUDE.md`** (at implementation, not now): the 005 sentence "a fixed camera with the origin at the
centre … nothing wired in yet" → pointer; a sentence for 023 in the built-so-far paragraph; the Camera /
GameSpace bullet (centre, `init?(surface:centre:)`, the camera built once per frame in `Renderer`); the
ship-placement, order-overlay and `MoveOrderRequest` bullets; the loop's `lastDrawnCentre`; a bullet for
`WorldGrid`; `--debug-world-grid` in the debug-launch-arguments bullet; the Release-strings sentence.

**Stale comments in code** (found by reading; the implementer re-greps `fixed`, `never moves`, `origin`
and `camera` across `Sources/`):
- `Camera.swift` (type doc: "The fixed mapping", "The camera never moves: the world origin sits at the
  centre", the `world` table, `view`, `world(fromView:)`, `clip`);
- `ShipSpritePlacement.swift` (step 1 of the type doc);
- `OrderOverlay.swift` (the initialiser's doc);
- `MoveOrderRequest.swift` (type doc: "against the surface the loop has applied", and `apply`'s doc;
  the sentence "What SKY-11 has left to do" has been stale since 009 and is not part of this change);
- `Renderer.swift` (type doc's drawing order; `render`'s doc, which gains `cameraCentre`);
- `Shaders.metal` (the header's drawing order);
- `FrameLoop.swift` (the class doc's list of what the loop owns; `drawFrame`'s numbered steps, step 4b and
  5; `applyPendingEvents`' doc).

## R14 — The before/after measurement (Principle III)

**Decision**: the baseline is the instrumented Release build of the commit before the first code change
on the branch (`8884608`, recorded at implementation start with `git rev-parse HEAD`), built in a
separate `git worktree` under `.claude/worktrees/` (git-ignored, where this
repository keeps its worktrees) so no branch is switched and both builds can sit side by side. The same
procedure runs on both builds, on both platforms: "the method of SKY-3" (`specs/011-draw-allocation-counter/
quickstart.md`), 60 s, with orders clicked or tapped every 5–8 s so the ship is flying for most of it,
and the figures recorded are `allocs=` and `allocframes=` (must be 0 in every summary but the first of
the run), `eventallocs=`, `mean=`, `worst=`, `budget=` and `gfxallocs ÷ frames`. After this feature the
run repeats with `--debug-world-grid`. The plan's reading of SC-007's "within the existing budget": `worst`
under `budget`, and a mean frame time reported against the baseline, with any rise over 0.1 ms
explained.

**Rationale**: the baseline moves (fixed camera, ship leaving the screen) differ in what is drawn
from the "after", and the comparison is only fair if both are flown by orders the same way.

## Spec observations

None of these changes a decision; they are reported so the spec's owner can choose.

1. **FR-013 and SC-006 ("no trace of the switch")**: met for the switch and the grid's code; not for the
   compiled shader function in the library (R9). The wording "contains neither the switch nor the grid"
   is achievable only in the sense stated there.
2. **SC-006 / US4.4 "overlay's colour is unchanged"**: exact in the strokes' interiors, off by at most
   0.0134 linear on the fringe's outermost fraction of a pixel (R8).
3. **SC-001's "the surface's centre pixel"**: on a surface with an odd pixel count the centre falls
   between two pixels, and the sprite's whole-pixel snap picks one deterministically (007 FR-006a). The
   tests take "the centre pixel" to mean what 007's placement gives for a ship at the origin on the same
   surface, which is what US1's "exactly where it was before this feature" asks for.
4. **005's assumption "rebuilt only when the surface changes and never per frame"** is no longer true;
   a camera is rebuilt every frame (four `Double`s). FR-017 covers its pointer.
5. **The spec has no contradiction** among its requirements that stops the plan. FR-004's 1e-9 bound is
   reachable (R6), and FR-009's last-drawn-centre rule is implementable as stated (R4).
