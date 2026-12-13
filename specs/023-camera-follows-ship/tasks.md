# Tasks: The Camera Follows the Ship

**Input**: Design documents from `/specs/023-camera-follows-ship/`
**Prerequisites**: plan.md, spec.md, research.md (R1–R14), data-model.md, contracts/camera-follows-ship.md (C1–C12), quickstart.md (checks 1–22)

**Tests**: required by the spec (FR-016): the camera's mappings, both placements, the order conversion, the
grid's phase and the switch's parsing get headless Swift Testing tests. Metal drawing is render code and
exempt (Principle II); it is checked by the quickstart. Expected values in existing tests do not change
(SC-005): existing call sites only gain the new argument (`centre: .zero`, `camera:`, `cameraCentre: .zero`).

## Format: `[ID] [P?] [Story] Description`

- **[P]**: can run in parallel (different files, no dependency on an unfinished task)
- **[Story]**: US1–US5 from spec.md. Phase 2 carries the signature changes every story needs, so its tasks
  are labelled with the story they serve.
- **[USER HAND]**: a check an agent cannot do (macOS clicks, live resize, full screen, minimising the
  window). They are all in Phase 6, which is never given to a phase subagent.

## Phase and commit rules (for `/speckit-implement-phased`)

Every phase leaves the tree compiling with `./Scripts/verify.sh` passing and is one commit. Signature
changes and all their call-site edits (sources and tests) are in the same phase (Phase 2). Until Phase 3,
callers pass the origin; Phase 3 makes the view follow the ship and the orders convert against the last
drawn centre in the same commit, so the view never follows while orders still read the origin. Nothing in
this feature edits `.tickets/`; the ticket status is the parent session's.

## Phase 1: Setup — the before/after baseline (research R14)

**Purpose**: record what "before" is, while no code has changed. Changes no source file.

- [x] T001 Record the baseline in the "Results" section of specs/023-camera-follows-ship/quickstart.md: `BASE=$(git rev-parse HEAD)` taken before any code change, and confirm `git diff --stat 8884608 "$BASE" -- Sources Tests Scripts Package.swift swiftSky.xcodeproj` is empty (8884608 is the commit the research names; if only spec or ticket files differ, say so; if code differs, report it). Run `./Scripts/verify.sh` once and note that it passes and the test count (precedent: 014 T001)
- [x] T002 Create the separate, git-ignored worktree: `git worktree add .claude/worktrees/sky-42-baseline "$BASE"` (research R14; no branch is switched in this checkout, the worktree is detached). Do not commit anything from it
- [x] T003 Build the instrumented baseline in the worktree: `(cd .claude/worktrees/sky-42-baseline && ./Scripts/build-instrumented.sh both)`; confirm both `.app` paths in the quickstart's "Paths" table exist under `.claude/worktrees/sky-42-baseline/.build/instrumented/` and record them in the Results section. Do NOT remove the worktree: Phases 5 and 6 need it (T046 removes it)

**Checkpoint**: only quickstart.md changed; `verify.sh` passes; the baseline apps exist.

## Phase 2: Foundation and User Story 3 — the camera, its centre, and everything that takes it (Priority: P2)

**Goal**: `Camera` has a required centre; the sprite placement, the order overlay, `Renderer.render` and
`MoveOrderRequest.apply` take the camera or the centre; every call site and test is updated in this one
commit. Every caller passes the origin, so the app draws and orders exactly as before (the camera is
centred on the origin and the ship starts there).

**Independent Test**: `./Scripts/verify.sh`: the new camera cases pass and every 005, 007, 008, 014 test
passes with its expected values unchanged (quickstart checks 1 and 2).

### Sources (signature changes, one atomic phase)

- [x] T004 [US3] Change `Camera` in Sources/SwiftSkyRendering/Camera.swift per research R1 and contract C1: add `public let centre: Vector2`; `public init?(surface: RenderSurface, centre: Vector2)` with no default (FR-001), `nil` for what it returned `nil` for before and for a non-finite `centre.x` or `centre.y` (FR-005, C1.1–C1.2); mappings with the centre subtracted before the half-extent is added: `view(fromWorld:)` = `(halfWidth + (x − cx), halfHeight − (y − cy))`, `world(fromView:)` = `(cx + (vx − halfWidth), cy + (halfHeight − vy))`, `clip(fromWorld:)` = `((x − cx) / halfWidth, (y − cy) / halfHeight)` (FR-002, FR-003, FR-006; C1.3–C1.9). Equality compares the centre too. Rewrite the stale type and method docs (R13: "The fixed mapping", "The camera never moves: the world origin sits at the centre", the world table, `view`, `world(fromView:)`, `clip`)
- [x] T005 [US1] Change `ShipSpritePlacement` in Sources/SwiftSkyRendering/ShipSpritePlacement.swift to `init(position:heading:camera:surface:)`, no longer failable, mapping `position` through the given camera instead of building one (contract C2, data-model.md; FR-008, SC-001); remove the `Camera(surface:)` guard (line 44) and update step 1 of the type doc
- [x] T006 [US1] Change `OrderOverlay` in Sources/SwiftSkyRendering/OrderOverlay.swift to `init?(state:shipPose:poseTick:camera:surface:)` (contract C3, research R2): `nil` only for no order, `.arrived` or an empty path; every world point (drawn ship, remaining path points, destination) goes through `camera`; the highlight centre is the `ShipSpritePlacement` built with the same camera; remove its own `Camera(surface:)` (line 80). Update the initialiser's doc (FR-008, SC-002)
- [x] T007 [US1] Change `Renderer.render` in Sources/SwiftSkyRendering/Renderer.swift to `render(state:shipPose:poseTick:cameraCentre:surface:drawable:timestamp:)` with `cameraCentre: Vector2` required, no default (contract C4, research R2): build `Camera(surface: surface, centre: cameraCentre)` once per frame and pass that value to `encodeShip` and `encodeOrderOverlay` (both take a `camera:` and no longer fail for a missing camera); with no camera, draw the background and nothing of the world, as today. Keep the draw order and the `Bool` result. Update the type doc's drawing order and `render`'s doc (FR-008, FR-014)
- [x] T008 [US2] Change `MoveOrderRequest.apply` in Sources/SwiftSkyPlatform/MoveOrderRequest.swift to `apply(to:on:centre:)` with `centre: Vector2` required (contract C6, research R5): build `Camera(surface: surface, centre: centre)`; `.noCamera` for no camera or a non-finite centre, `.invalidDestination` as before, state unchanged on both (FR-009, FR-010). Update the type doc ("against the surface the loop has applied") and `apply`'s doc; leave the stale "What SKY-11 has left to do" sentence alone (R13)
- [x] T009 [US1] Keep the app compiling with the origin in Sources/SwiftSkyPlatform/FrameLoop.swift: pass `cameraCentre: .zero` to `renderer.render` (line ~473) and `centre: .zero` to both `request.apply` calls (lines ~296 and ~302), each with a comment saying Phase 3 (T015, T017) replaces it with the drawn position and `lastDrawnCentre`. No other change to the loop in this phase

### Tests (existing call sites change, expected values do not; new cases added)

- [x] T010 [P] [US3] Update Tests/SwiftSkyRenderingTests/CameraTests.swift: every existing `Camera(surface:)` becomes `Camera(surface:centre: .zero)` with its expected values untouched (SC-005, C1.4). Add cases: non-finite centre (NaN and ±∞ on x and on y) gives `nil` on a good surface (C1.2); the centre maps to exactly `(halfWidth, halfHeight)` in the view and `(0, 0)` in clip space for several finite centres including ±10⁶ and fractional ones (C1.3); the three mappings at a non-zero centre against the FR-002 formulas (C1.5); view → world → view within 1e-9 per axis at scales 1, 2, 3 and odd sizes such as 1,001 × 667 for view positions and centres at ±10⁶ extremes as well as the middle (C1.6, FR-004); two cameras differing only in centre are not equal (C1.7); equal cameras at scales 1/2/3 for the same point size and centre, and with differing safe-area insets (C1.7a); one world unit right of the centre is one point right of the surface centre at several centres and scales (C1.8); finite results for inputs below 10¹² (C1.9). These are story 3's four scenarios (FR-016, SC-005)
- [x] T011 [P] [US1] Update Tests/SwiftSkyRenderingTests/ShipSpritePlacementTests.swift: existing cases build `Camera(surface:centre: .zero)` and pass it, expected values untouched. Add cases (contract C2, SC-001): a ship at the camera's centre has `centrePixels` equal to the whole-pixel centre of a ship at the origin on the same surface under centre `.zero`, for centres within ±10⁶ (including ±10⁶, negative and fractional) and for the surface sizes and scales 007's tests use (odd pixel counts included); a ship offset from the centre lands offset by the same number of points; corners and rotation unchanged. The "no camera" case is covered once, in `CameraTests` (R2), so any placement test for it is removed only if it can no longer be written
- [x] T012 [P] [US1] Update Tests/SwiftSkyRenderingTests/OrderOverlayTests.swift: existing cases pass a camera built from the same surface with `centre: .zero`, expected values untouched; the "no camera" case moves to `CameraTests` (R2). Add cases (contract C3, SC-002): with `camera.centre == shipPose.position`, `linePoints[0]` is the surface's centre in pixels and `highlightCentre` equals the placement's `centrePixels`; the last line point equals `markerCentre` (destination view × scale, unrounded), for a path reaching arrival and for a capped one; moving the centre by `d` moves every line point and the marker by `−d` (y flipped) while the highlight's offset from the first line point is unchanged; a centre at ±10⁶ still gives pixel values bounded by the distance from the ship
- [x] T013 [P] [US2] Update Tests/SwiftSkyPlatformTests/MoveOrderRequestTests.swift (18 call sites) to pass `centre: .zero` with expected values untouched (C6.3), and Tests/SwiftSkyPlatformTests/ClickPositionTests.swift (1 call site) the same. Add cases (contract C6, SC-003): a tap at the surface's centre with several finite centres gives `.ordered(destination: centre)` within 1e-9 (C6.1); a tap at offset `(dx, dy)` right and below the centre gives `(cx + dx, cy − dy)` within 1e-9, across scales and odd sizes (C6.2); a non-finite centre and a surface with no camera give `.noCamera` with the state unchanged (C6.4); a non-finite view point and a destination `setOrder` rejects give `.invalidDestination` with the state unchanged (C6.5); a tap outside the surface gives the world point that would be there (C6.6)
- [x] T014 [US3] Run `./Scripts/verify.sh` and the filtered runs of quickstart check 2 (`swift test --build-system swiftbuild --filter Camera`, then `ShipSpritePlacement`, `OrderOverlay`, `MoveOrderRequest`): all pass, no `warning:` lines, no existing expected value edited (`git diff` of the tests shows only call-site arguments and added cases). Record in the Results section (quickstart checks 1 and 2, part)

**Checkpoint**: tree green; the app behaves exactly as before (origin-centred camera, the ship starts at the origin); SC-005 and FR-016 for the camera, placements and order conversion are met.

## Phase 3: User Stories 1 and 2 — the view follows the ship, orders read the last drawn centre (Priority: P1) 🎯 MVP

**Goal**: one commit in which the camera's centre becomes the drawn position and orders convert against
the last drawn centre, with the log line carrying that centre. US1 and US2 ship together: the view must
never follow the ship while orders still convert against the origin.

**Independent Test**: quickstart checks 5, 7, 8, 9, 10 and the iOS part of 22 on the iPhone 17 simulator
without the grid (the grid arrives in Phase 4).

- [x] T015 [US1] In Sources/SwiftSkyPlatform/FrameLoop.swift step 4b (after the drawn `shipPose`, beside `poseTick`) add the single rule `let cameraCentre = shipPose.position` and pass it to `renderer.render(…, cameraCentre:, …)` in place of `.zero` (contract C5, research R3; FR-007: the drawn pose, blended or the tick's under `--no-interpolation`, never `state.ship.position`; no smoothing, lead, delay or dead zone)
- [x] T016 [US2] In Sources/SwiftSkyPlatform/FrameLoop.swift add `private var lastDrawnCentre = ShipPose(SimulationState().ship).position` beside `previousPose` (a plain private property, not a type: research R4, FR-015); in step 5, right after `render` returns, `if presented { lastDrawnCentre = cameraCentre }` and nowhere else (a skipped frame and a `.notRenderable` return at step 2 leave it alone: FR-009, edge cases)
- [x] T017 [US2] In Sources/SwiftSkyPlatform/FrameLoop.swift `applyPendingEvents` (used by step 1 and by the paused loop's own drain) pass `centre: lastDrawnCentre` to both `request.apply` calls in place of `.zero` (contract C5, C6; FR-009: all orders in a drain convert with the same centre, the last wins). Update the class doc's list of what the loop owns, `drawFrame`'s numbered steps (4b and 5) and `applyPendingEvents`' doc (R13). Remove the Phase 2 temporary comments
- [x] T018 [US2] Add the centre to the order log line (contract C7, research R11, FR-018): `let centre: Vector2` and `init(_ outcome:, viewPoint:, centre:, path:)` in Sources/SwiftSkyPlatform/OrderLogLine.swift (scalars only; stays under the existing 128-byte cap), pass `lastDrawnCentre` at the `pendingOrderLines.append(OrderLogLine(…))` call in FrameLoop.swift (line ~299), and in Sources/SwiftSkyPlatform/Instrumentation.swift `recordOrder` append ` centre=(x, y)` last on every variant: `order view=(…) world=(…) predicted=(…) ticks=… points=… arrives=… centre=(…)` and `order dropped view=(…) reason=… centre=(…)`, fields up to `arrives=` unchanged. Still written after the counted stretch (011)
- [x] T019 [US2] Update Tests/SwiftSkyPlatformTests/OrderLogLineTests.swift: the two existing `OrderLogLine(…)` calls gain `centre:` (expected values untouched); add cases that the centre is held for `.ordered`, `.noCamera` and `.invalidDestination`, and that the 128-byte size cap test still passes with the new field (C7). If the line's text is built where an existing test can reach it, assert the ` centre=(x, y)` suffix and that the text up to `arrives=` is unchanged
- [x] T020 [US1] Run `./Scripts/verify.sh`: passes, no warnings; the `--no-ship`/`--no-debug-overlay` black-surface behaviour is unchanged. Then `./Scripts/build-instrumented.sh ios` (agent-doable)
- [x] T021 [US1] Quickstart check 5 on the iOS simulator (agent-doable): launch the after build and the baseline build (worktree path from T003) with `--no-debug-overlay`, no order, `xcrun simctl io booted screenshot` of each; the ship is at the same pixel (compare the two images; US1 scenario 1, SC-001). Also `--no-ship --no-debug-overlay` is uniformly black. Record in Results
- [x] T022 [US1] Quickstart checks 7 and 8 on the iOS simulator without the grid (agent-doable): ten flights towards different edges with taps (the iOS Simulator tool's `tap`, or whatever drives the Simulator window), screenshots mid-flight: the ship's centre pixel is the same in each; the marker stays on its world point and approaches against the ship's motion; the path starts at the ship and ends at the marker; the ring stays around the ship; on the iPad Pro 11-inch (M5) simulator, turn the device between landscape and portrait mid-flight, far from the origin: the ship is at the new centre and nothing scales (the iPhone app is landscape-only, so its surface never changes size) (SC-001, SC-002). Check 6's "grid scrolls" part is done in T034. Record in Results
- [x] T023 [US2] Quickstart check 9 on the iOS simulator (agent-doable): ten taps while the ship is moving with `log stream` on subsystem `com.swiftsky.app`, category `frame` (in the simulator use `xcrun simctl spawn booted log stream`, not `log show`); for each `order … centre=(cx, cy)` line check `x = cx + (vx − 437)` and `y = cy + (201 − vy)` within 0.1 (874 × 402 pt surface), 10 of 10, and that the first order after the ship stopped far from the origin lands where tapped (SC-003, SC-004, FR-018). Record the ten lines' pass/fail in Results
- [x] T024 [US1] Quickstart check 10 and the iOS parts of check 22 on the simulator (agent-doable): no grid without the switch (trivially true until Phase 4: re-check it there too); `--debug-ship-spin` (the view neither moves nor turns), `--no-ship` (the view still follows), `--no-interpolation` (the ship still at the centre, movement per tick), two quick taps (the last wins), a tap on the ship itself (an order to its own position; it overshoots and returns, 006). Record in Results

**Checkpoint**: the view follows the ship on iOS and orders land under the finger (SC-001 to SC-004 on iOS; macOS pending the user). The app is releasable as is.

## Phase 4: User Story 4 — the debug world grid and the Release boundary (Priority: P3)

**Goal**: `--debug-world-grid` draws a world-fixed grid in Debug and instrumented Release only; plain
Release has no way to select, create or draw it and its executable has no trace of the switch.

**Independent Test**: quickstart checks 3, 4, 6, 10, 11 and 17 on iOS; `./Scripts/verify.sh`.

- [x] T025 [P] [US4] Create Sources/SwiftSkyRendering/Debug/WorldGrid.swift under `#if SWIFTSKY_INSTRUMENTATION` (contract C8, research R6–R8, data-model.md): `WorldGridStyle` (spacing 100, line width 1 pt, colour sRGB grey 0.12 as linear premultiplied RGBA, converted once like `OrderOverlayStyle.colour`) and `WorldGrid` with `init(camera:surface:)`, non-failable, holding `phase` (`centre.x.remainder(dividingBy: spacing)` and y, in `Double`), `centrePixels` (`halfWidth × scale`, `halfHeight × scale`, unrounded) and `scale` (FR-011, FR-012, FR-014)
- [x] T026 [US4] Create Sources/SwiftSkyRendering/Debug/WorldGridPipeline.swift under `#if SWIFTSKY_INSTRUMENTATION` (research R7, data-model.md): `WorldGridUniforms` (48 bytes, offsets 0/8/16/20/24/28/32 as in data-model.md, mirroring `swiftsky::GridUniforms`) and `WorldGridPipeline`: one `MTLRenderPipelineState` built once, vertex function `swiftsky_quad_vertex`, fragment function `swiftsky_grid_fragment`, `max` blending with factors one/one like `OrderOverlayPipelines.pipeline`, failing with a `RendererError` as the overlay's does (FR-014)
- [x] T027 [US4] Add `swiftsky_grid_fragment(RasterizerData, constant GridUniforms&)` and `swiftsky::GridUniforms` to Sources/SwiftSkyRendering/Shaders.metal per contract C9 (offset from `centrePixels` in points, `u = (q.x + phase.x, −q.y + phase.y)`, distance to the nearest line `|u − spacing × rint(u ÷ spacing)|`, coverage `clamp(halfWidth + 0.5 − d × pixelsPerPoint, 0, 1)`, result `colour × max(coverageX, coverageY)`); no `#if` (the library is compiled the same for every build, research R9); update the header's drawing order (R13)
- [x] T028 [US4] Wire the grid into Sources/SwiftSkyRendering/Renderer.swift, all under `#if SWIFTSKY_INSTRUMENTATION` (research R9, contract C4): `public var drawsWorldGrid = false`, build `WorldGridPipeline` in `init` (a failure is a `RendererError`), and `encodeWorldGrid(camera:surface:encoder:)` called after the background quad and before the order overlay when `drawsWorldGrid` and a camera exist: one 48-byte `setFragmentBytes` and one 4-vertex strip using the background quad's vertex buffer from `FullscreenQuad.swift`; no loop, no allocation. Update the type doc's drawing order (background, grid, overlay, ship, text)
- [x] T029 [US4] In Sources/SwiftSkyPlatform/GameSurfaceView.swift, inside the existing `#if SWIFTSKY_INSTRUMENTATION` block, add `DebugWorldGridOption` modelled on `DebugCargoOption` (line ~313): `static let argument = "--debug-world-grid"`, `var showsGrid: Bool`, `init(arguments:)` true exactly when the argument is present and independent of every other switch (contract C10, research R10, FR-011); in `buildSetup` set `renderer.drawsWorldGrid = DebugWorldGridOption(arguments: arguments).showsGrid` beside `renderer.drawsShip` (line ~186)
- [x] T030 [P] [US4] Create Tests/SwiftSkyRenderingTests/WorldGridTests.swift under `#if SWIFTSKY_INSTRUMENTATION` (contract C8, FR-016; no Metal device): `phase` is in [−50, 50] for centres including ±10⁶, negative and fractional ones; for each tested centre, the line the shader would put at view x = `halfWidth − phase.x + m × spacing` is within 1e-4 points of `Camera.view(fromWorld:)` for world x = `k × spacing` (and for y with the flipped sign); `centrePixels` is the unrounded surface centre at scales 1, 2, 3 and odd sizes; a centre exactly on a line gives phase 0
- [x] T031 [P] [US4] Create Tests/SwiftSkyPlatformTests/DebugWorldGridOptionTests.swift under `#if SWIFTSKY_INSTRUMENTATION`, following Tests/SwiftSkyPlatformTests/DebugCargoOptionTests.swift (contract C10): `showsGrid` is false with no arguments and with every other debug switch (`--no-ship`, `--no-debug-overlay`, `--no-debug-cargo`, `--debug-ship-spin`, `--no-interpolation`); true with `--debug-world-grid` alone and combined with each of those; and the grid switch changes no other option's result
- [x] T032 [US4] Change Scripts/verify.sh per contract C11 and FR-013: add `debug-world-grid` to the Release strings `grep -E` alternation (line ~270; any hit fails), and in `instrumented_has_instrumentation` (line ~254) also require `debug-world-grid` in the instrumented macOS executable (`strings -a … | grep -q`), so the Release check cannot pass for the wrong reason; update the header comment (line ~6) to name the switch. Do not inspect the shader library (research R9)
- [x] T033 [US4] Run `./Scripts/verify.sh` (passes, no warnings, the new suites included) and quickstart checks 3 and 4 by hand: `strings -a .build/release-check/Build/Products/Release/swiftSky.app/Contents/MacOS/swiftSky | grep -c 'debug-world-grid'` is `0`; the same on the instrumented macOS executable under `.build/instrumented/…` (after `./Scripts/build-instrumented.sh both`) is at least `1`. Record both in Results (SC-006, FR-013)
- [x] T034 [US4] Quickstart checks 6, 10, 11 and 17 on the iOS simulator (agent-doable): with `--debug-world-grid --no-debug-overlay`, ten flights in different directions, the ship stays at the centre without jitter and the grid scrolls against its motion at its speed, does not turn, +y up, 100 units = 100 pt (also after rotating the simulator); without the switch no grid; in one screenshot where a grid line crosses the path or the marker ring, read the pixels along the middle of the stroke at the crossing and away from it: the same within 1/255 per component (only the fringe may differ, research R8; use the PNG's pixel values, not by eye); plain Release iOS build launched with the switch shows no grid (check 17's `xcodebuild … -derivedDataPath .build/release-ios` command) (SC-006, US4). Record in Results

**Checkpoint**: tree green; the grid works on iOS in instrumented builds; `verify.sh` guards the switch's absence from Release.

## Phase 5: User Story 5 and polish — cost, documentation, final verification (Priority: P3)

**Goal**: prove zero allocations per frame and frame times within budget before and after (SC-007), make the
documentation and code comments stop calling the camera fixed (FR-017), and verify everything once more.

**Independent Test**: quickstart checks 18–21 on iOS; `./Scripts/verify.sh`; the stale-wording sweep finds nothing.

### Documentation (FR-017, research R13)

- [x] T035 [P] [US1] Add "Amended by SKY-42 (023): …" sentences (a short note naming what now holds, text left in place, as 001 does for SKY-13) to specs/005-game-space-camera/spec.md (a note under the title; the Overview's "View" bullet and "Camera: fixed" line; FR-003 and FR-004; the Assumptions "No live wiring yet" and "No world bounds"), specs/005-game-space-camera/contracts/camera.md (the initialiser's signature, C6–C8) and specs/005-game-space-camera/data-model.md (the fields)
- [x] T036 [P] [US2] The same kind of note in specs/008-tap-to-order-ios/spec.md (FR-006 and the "centre of the surface → world origin" scenario), specs/008-tap-to-order-ios/contracts/tap-to-order.md and specs/008-tap-to-order-ios/data-model.md (`apply(to:on:)`), and specs/009-click-to-order-macos/spec.md (the same scenario and the sentence that converts against the surface only)
- [x] T037 [P] [US1] The same kind of note in specs/007-ship-sprite-rendering/contracts/ship-sprite.md and specs/007-ship-sprite-rendering/data-model.md (the placement's initialiser), and specs/014-order-overlay/spec.md (the out-of-scope line "the camera following the ship": done by 023), specs/014-order-overlay/contracts/order-overlay.md (C2 and C3) and specs/014-order-overlay/data-model.md (the initialiser and `render`). Leave every earlier `plan.md`, `research.md` and `tasks.md`, and 001's and 013's `render` contracts alone (R13)
- [x] T038 [US1] Update CLAUDE.md (R13, FR-017): in the "Built so far" paragraph replace 005's "a fixed camera with the origin at the centre of the whole surface; nothing wired in yet" with a pointer to 023, and add a sentence for `specs/023-camera-follows-ship` (SKY-42); rewrite the `Camera.swift` / `GameSpace.swift` bullet (centre, `init?(surface:centre:)`, no default, one camera built per frame in `Renderer`), and the ship-placement, order-overlay and `MoveOrderRequest.swift` bullets; mention `lastDrawnCentre` in `FrameLoop`'s description and the `centre=` field in the order-log paragraph; add a bullet for `Debug/WorldGrid.swift` and `WorldGridPipeline.swift` (instrumented only, `max` blending, the compiled shader function stays in Release's library: R9); add `--debug-world-grid` to the debug launch arguments bullet; add it to the Release-strings sentence in the `verify.sh` description. Do not touch anything else in the file
- [x] T039 [US1] Sweep the code for stale wording (R13): `grep -rnE 'fixed|never moves|origin|camera' Sources/` and read each hit; fix comments the change made wrong in Sources/SwiftSkyRendering/Camera.swift, ShipSpritePlacement.swift, OrderOverlay.swift, Renderer.swift, Shaders.metal and Sources/SwiftSkyPlatform/MoveOrderRequest.swift, FrameLoop.swift (T004–T008, T015–T017, T027–T028 should already have done most). Comments only, no code change; leave the "What SKY-11 has left to do" sentence

### Cost: before and after (SC-007, FR-014, Principle III)

- [x] T040 [US5] Quickstart checks 18 and 19 on the iOS simulator (agent-doable), method of SKY-3 from specs/011-draw-allocation-counter/quickstart.md: for the baseline build (worktree, T003) and then the after build, first without the switch and then with `--debug-world-grid`, 60 s each with a tap every 5–8 s so the ship flies for most of it; record `allocation counter ready`, every summary's `allocs=` and `allocframes=` (0 in all but the first), `eventallocs=`, `mean=`, `worst=`, `budget=` and `gfxallocs ÷ frames` (lowest and highest), including each summary that covers an `order …` or `arrived …` line. If `allocs` is above 0, find it with lldb (`breakpoint set -n sky_alloc_app_allocation`), fix it, and repeat from the build. Record the figures in Results
- [x] T041 [US5] Quickstart check 21: write the comparison table for iOS into Results: baseline against after, with and without the grid; `worst` under `budget` in every run, `mean` reported against the baseline with any rise over 0.1 ms explained, `gfxallocs ÷ frames` unchanged without the grid. Leave the macOS rows `pending user`: T045 fills them (SC-007)

### Final verification

- [x] T042 Run `./Scripts/verify.sh` on the whole tree: every suite passes, both apps build, no `warning:` lines, both Release/instrumented string checks pass (quickstart check 1; SC-005, SC-006). Confirm `git diff` over existing tests shows only added arguments and added cases (SC-005), and `git status` shows no change under `.tickets/` from this feature. In Results, list every check with its date, build and outcome, with the Phase 6 checks as `pending user`. This machine has Xcode 27 only: that the macOS app still compiles with Xcode 26.5 is proven by the CodeQL jobs on the pull request (R12), so say it is not yet checked

## Phase 6: The user's checks on macOS [USER HAND]

**Not for `/speckit-implement-phased`**: run that for Phases 1–5 only. An agent cannot click, resize or
minimise the macOS window here (Accessibility is not granted). The parent session hands these to the user
and ticks them from the user's report. Until then SC-001, SC-002, SC-004, SC-006 and SC-007 are proven on
iOS only. The baseline worktree stays until T045 is done.

- [ ] T043 [US1] [USER HAND] Quickstart checks 12, 14 and 15 on macOS (open -n the instrumented after build; clicks by hand; first-frame screenshot against the baseline build; ten clicks while the ship is moving, each checked against its log line with half-extents 640 and 360 for the default 1280 × 720 pt window; Control-click gives no order; a first click on an inactive window only activates it) and the macOS parts of check 22 (minimise, restore and order at once: the order lands under the pointer). Check 13's live resize and full screen need the grid and are in T044. Leave unchecked until the user reports; record `pending user` in Results
- [ ] T044 [US4] [USER HAND] Quickstart checks 13, 16 and the macOS half of 17 (open -n the instrumented after build with `--args --debug-world-grid`; ten flights; live resize and full screen mid-flight: the ship stays centred without jitter, the grid covers the whole window including full screen, nothing scales; the overlay's colour over the grid as check 11; the plain Release macOS build from `.build/release-check` launched with the switch shows no grid). Leave unchecked until the user reports; record `pending user` in Results
- [x] T045 [US5] [USER HAND] Quickstart checks 18 and 20 on macOS: the baseline and after runs, without and with `--debug-world-grid`, 60 s each, an order clicked every 5–8 s (the frame summaries are read from `/usr/bin/log show` afterwards; the clicks need the user's hand). Leave unchecked until the user reports; then add the macOS rows to T041's comparison table (quickstart check 21, SC-007)
- [x] T046 Once T045's figures are recorded, remove the baseline worktree: `git worktree remove .claude/worktrees/sky-42-baseline`. Set nothing in `.tickets/`: the ticket status is the parent session's

## Dependencies & Execution Order

- **Phase 1** (T001–T003) has no code and runs before any code change.
- **Phase 2** (T004–T014): T004 first, then T005, T006 and T008, then T007 (needs T005 and T006), then
  T009; then T010–T013 in parallel; then T014.
- **Phase 3** (T015–T024) needs Phase 2. T015–T018 edit FrameLoop.swift in order; T019 needs T018;
  T020–T024 need T015–T019 and the baseline build from T003.
- **Phase 4** (T025–T034) needs Phase 3. T027 is independent; T026 needs T025's style; T028 needs
  T025–T027; T029 needs T028; T030 needs T025; T031 needs T029; T032 needs T029 (the instrumented check
  requires the switch); T033 needs all of them; T034 needs T033.
- **Phase 5** (T035–T042) needs Phase 4. T035–T038 are in different files; T039 after them; T040 needs the
  baseline worktree; T041 needs T040; T042 last.
- **Phase 6** (T043–T046) needs Phase 5 and the user. T046 last.

## Parallel Example

```text
Phase 2, after T009:  T010 (CameraTests) ∥ T011 (ShipSpritePlacementTests) ∥ T012 (OrderOverlayTests)
                      ∥ T013 (MoveOrderRequestTests, ClickPositionTests)
Phase 4, at the start: T025 (WorldGrid) ∥ T027 (Shaders.metal)
Phase 5:              T035 ∥ T036 ∥ T037 (earlier specs' notes) ∥ T038 (CLAUDE.md)
```

## Implementation Strategy

1. **MVP**: Phases 1–3. The view follows the ship and orders land under the finger: US1 and US2 together,
   the only safe unit.
2. Phase 2's tests pin the camera before anything depends on it (US3). Phase 4 adds the grid that makes the
   movement visible, and the Release guard. Phase 5 proves the cost and updates the documents.
3. One commit per phase for Phases 1–5. Phase 6 is the user's, on the instrumented build of the final tree.
