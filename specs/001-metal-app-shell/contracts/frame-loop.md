# Contract: Frame Loop Lifecycle & Event Marshalling

**Feature**: `001-metal-app-shell` | **Date**: 2026-07-26

Governs FR-020, FR-021, FR-021a–c, FR-027a–c and FR-028–FR-033. This is where the feature's only real
concurrency lives, and where the complexity recorded in the plan's Complexity Tracking table is
confined.

---

## Isolation domains

| Domain | Owns | Must never |
|--------|------|-----------|
| **Main thread** | Window/scene lifecycle, the `CAMetalLayer`'s view, event origination, the FR-024 notice | Block waiting for a frame (FR-029); touch `SimulationState` or `TimeAccumulator` |
| **Loop domain** — one serial `DispatchQueue`, QoS `.userInteractive` (R4) | `SimulationState`, `TimeAccumulator`, the current `RenderSurface`, the last drawn frame's camera (`lastDrawnCamera`, 023), the `Renderer` | Call back synchronously into main-thread state; read the clock more than once per frame (FR-033) |

Because the queue is serial, the loop's state needs no lock — which is what lets the logic layer stay
free of concurrency constructs entirely (FR-012c).

---

## Per-frame sequence

Invoked by `CAMetalDisplayLink` on the loop's queue (R5). Ordering is normative.

1. **Apply pending events** — drain the event queue and adopt any new `RenderSurface`. This happens
   here and nowhere else, which is what makes FR-031's frame-boundary guarantee hold. A move order
   request converts through the **last drawn frame's camera** — `lastDrawnCamera`, the camera of the
   most recent *presented* frame, the world the player actually saw, never the surface as it stands
   after the drain (023): the order lands on the point that was under the finger on screen. `nil`
   until the first presented frame; a skipped frame does not update it.
2. **Bail if not renderable** — if the surface has zero width or height, return without drawing.
3. **Read the clock once** — exactly one timestamp per frame (FR-033). No other clock read may occur
   anywhere in the frame.
4. **Advance the simulation** — `ticks = accumulator.consume(elapsed:)`, then
   `state = Simulation.advance(state, ticks: ticks, previousPose:)`, which records the ship's pose
   immediately before the frame's last tick (013). `ticks` may be `0`; the frame still draws
   (FR-021 requires a frame per refresh regardless of change).
4b. **Blend the drawn pose** — `ShipPose.blended(from: previousPose, to: ShipPose(state.ship),
    fraction: accumulator.tickFraction)` (013): the pose the ship is drawn at, between the last two
    ticks by how far the next tick has progressed — up to one tick behind the simulation, never
    ahead of it. `--no-interpolation` (instrumented builds only) draws the tick pose instead.
4c. **Build the frame's camera** — `Camera(surface: surface, centre: shipPose.position)`, the
    blended position only (023): the centre is hard-locked to the ship — no dead zone, no smoothing,
    no lead — and the heading never rotates the view. The one camera build per frame, handed to
    everything drawn in step 5. `nil` only for a non-finite blended position, which a finite ship
    cannot produce.
4d. **Build the frame's bodies** — `launchSystem?.drawnBodies(atTick: state.tickCount) ?? .empty`
    (024): one `DrawnBodies` value per frame, built from the launch system — loaded once before the
    loop starts and immutable thereafter (024 FR-008) — at the frame's last completed tick, the tick
    the `--no-interpolation` ship pose uses, never interpolated. An absent system (the load-failed
    launch) is the empty value, which draws nothing. Fixed-capacity stack storage, so the step
    allocates nothing (FR-020).
5. **Draw** — `renderer.render(state:shipPose:poseTick:camera:bodies:surface:drawable:timestamp:)`,
   with the blended pose, the frame's camera from 4c and the frame's bodies from 4d. If it returns `false`, no drawable was available:
   count a **skipped frame** and return **without** consuming the accumulator further (FR-027a,
   FR-027b). On `true`, the frame's camera becomes `lastDrawnCamera` (step 1's input-conversion
   rule); a skipped frame leaves the previous frame's camera in place.
5a. **Publish the screen snapshot** (025) — once per frame, on every build, unconditional on the
    frame's outcome: after the counted stretch in instrumented builds (after the pending log
    lines) and after `drawFrame` in plain ones, before step 6. The check feeds the channel the
    frame's open state, the full candidate snapshot when a screen is open on either side, and the
    frame's step-3 timestamp (`nil` on a frame that never reached step 3, whose open-state change
    still publishes, prompt and clockless); on a publish, the snapshot hops to the main-thread
    screen model carrying the channel's sequence number, so two publishes close together cannot
    apply out of order. The check itself allocates nothing — one `Bool` compare while the screen is
    closed on both sides, a heap-free build-and-compare while it is open — and the hop, which may
    allocate once per publish (at most once a second, only on a change), sits after the counted
    stretch by construction so the allocation counter never sees it (025 FR-003–FR-006).
6. **Record instrumentation** — frame duration, draw-path allocation count, skipped-frame and
   dropped-frame counters, kept separate per FR-027c. Compiled only under
   `SWIFTSKY_INSTRUMENTATION` (FR-021e) and allocation-free itself (FR-021f).

**Allocation rule**: steps 1–6 must not allocate on the heap (FR-020, SC-004). The event queue must be
pre-sized or use a fixed-capacity structure; the instrumentation must accumulate into preallocated
counters. Step 5a's publish hop is the one stated exception: it may allocate once per publish and
runs after the counted stretch by construction (025 FR-006); the check itself allocates nothing.

---

## Skipped vs dropped frames (FR-027c)

These are distinct and must be counted separately:

| Term | Cause | Loop's response |
|------|-------|-----------------|
| **Skipped frame** | No drawable available — step 5 returned `false`. Common under rapid resize or memory pressure. | Skip silently, retain accumulated time, count it. Never fatal, never user-visible (FR-027a). |
| **Dropped frame** | Work overran the frame budget, so a display deadline was missed. | Nothing to do at runtime; it is a performance signal for SC-003. |

Conflating them would make SC-003 unmeasurable, since SC-003 forbids both during an idle session while
FR-027a mandates skipping under backpressure.

---

## Start / stop lifecycle

```text
                  ┌──────────┐
   create ───────▶│  Stopped │◀──── visibilityChanged(false) ─────┐
                  └────┬─────┘                                   │
                       │ visibilityChanged(true)                  │
                       ▼                                          │
                  ┌──────────┐                                    │
                  │ Running  │────────────────────────────────────┘
                  └────┬─────┘
                       │ willTerminate
                       ▼
                  ┌──────────┐
                  │ Drained  │  (terminal — no frame in flight)
                  └──────────┘
```

- **Stopped**: display link paused, no frames produced. Entered whenever content is not visible —
  backgrounded, minimised, occluded, or scene disconnected (FR-008).
- **Running**: display link active, per-frame sequence executing.
- **Drained**: terminal. Reached only via `stopAndDrain()`. On return, no frame is in flight, so
  graphics resources can be released safely (FR-032). Teardown ordering is explicit, never left to
  deallocation order.

**Accumulator on resume**: resuming from Stopped produces a large elapsed value on the first frame. The
FR-021b clamp handles it — 4 ticks, excess discarded — so no catch-up storm occurs (long-stall edge
case).

---

## Marshalling contract

- Main thread calls `post(_:)`; it enqueues and returns immediately (FR-029).
- The loop consumes events only at step 1 of a frame (FR-031).
- Events are applied in FIFO order.
- `willTerminate` is the sole synchronising case: the main thread calls `stopAndDrain()` and waits for
  the drain, not for a presented frame.
- Every payload is a value type, so transfer safety is structural rather than annotated (FR-030,
  FR-012d).

**Invariant to hold under sanitiser (SC-015, SC-016)**: no data race, and no main-thread stall longer
than one frame interval during ten seconds of continuous resizing. Since SC-016's amendment of
2026-11-29 (SKY-37), stretches during a live resize are AppKit's and are recorded, not bounded; the app's
own code must stay under 5% of the main thread's busy samples there.

---

## Failure handling at construction

Renderer initialisation happens **before** the loop starts, on the main thread:

1. Obtain the graphics device. On failure → `RendererError.noGraphicsDevice`.
2. Construct `Renderer` (compiles shaders, creates pipeline state and quad). Any failure throws a
   `RendererError`.
3. On any thrown error: present the FR-024 text-only notice with `UserFacingText.explanation(for:)`'s wording (SKY-15), emit the
   FR-026 diagnostic, trap in debug builds, and terminate on dismissal. **Never** start the loop, and
   never fall back to a non-pipeline black surface (FR-027).
4. On success: create the loop and post `visibilityChanged(true)`.

This ordering means a running loop always has a working renderer, so the per-frame path has no
initialisation failure modes to handle — only the transient drawable case (FR-027a).
