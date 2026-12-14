# Data Model: A Star System with Planets and Stations

**Feature**: `024-star-system-model` | **Date**: 2026-12-14 | **Spec**: [spec.md](./spec.md)

All values are `Sendable` structs or enums with `let` storage; nothing mutates after load except
nothing at all — the model is immutable, and the only per-frame work is the derived `DrawnBodies`
value, computed from the tick count and thrown away. Shapes and guarantees are in
[contracts/star-system.md](./contracts/star-system.md) and
[contracts/body-drawing.md](./contracts/body-drawing.md); reasons in [research.md](./research.md).
The simulation state is untouched (022's list precedent: loaded immutable data is not per-tick
state).

## Spaces

Unchanged from 004/005: world units, +x right, +y up, one unit = one point on screen (005 FR-001),
heading zero along +x, counter-clockwise positive (004 FR-004). Orbit angles are radians,
counter-clockwise; body sizes and orbit radii are world units; periods are whole simulation ticks
(60 per second, 001 FR-021a).

## StarSystemBody (new, logic layer)

One body of a system (spec FR-001, FR-002).

| Field | Type | Meaning | Invariant |
|-------|------|---------|-----------|
| `id` | `String` (let) | stable identity | non-empty, unique across the file (028 keys markets by it) |
| `name` | `String` (let) | display name | non-empty (027 shows it; nothing shows it here) |
| `kind` | `BodyKind` (let) | star, planet or station | — |
| `size` | `Double` (let) | the edge of its drawn square, world units | finite, > 0 |
| `placement` | `BodyPlacement` (let) | fixed or orbiting | validated at load |

```swift
public enum BodyKind: Sendable, Equatable { case star, planet, station }
public enum BodyPlacement: Sendable, Equatable {
    case fixed(Vector2)
    case orbit(Orbit)
}
```

## Orbit (new, logic layer)

A simple circular orbit around a fixed world point (spec FR-003).

| Field | Type | Meaning | Invariant |
|-------|------|---------|-----------|
| `centre` | `Vector2` (let) | the fixed world point orbited | finite (any finite point — the world is unbounded) |
| `radius` | `Double` (let) | orbit radius, world units | finite, > 0 |
| `phase` | `Double` (let) | the angle at tick 0, radians | finite, in [0, 2π) — one turn |
| `period` | `UInt64` (let) | ticks per revolution | > 0 (1 is legal: a full turn per tick) |

**Position at tick t** (derived, pure, allocation-free):

```text
steps = t mod period                     // exact, UInt64 mod UInt64 — the argument never grows
angle = phase + 2π · steps / period       // within [phase, phase + 2π)
position(atTick: t) = centre + radius · (cos(angle), sin(angle))     // counter-clockwise
```

Guarantees (FR-003, contracts/star-system.md C1–C8): fixed placements return the stored position
bit-identically at every tick; the same tick always yields the same bits; `position(atTick: t)` is
bit-identical to `position(atTick: t mod period)`; within 10⁶ world units of the origin the
position is within 1e-9 of the exact real-number closed form; out to the documented limits
(10⁹ ticks, 10⁹-unit coordinates) it is bit-identical to the closed form evaluated in double
precision with the same reduction. No state is accumulated — nothing is stored per tick.

## StarSystem (new, logic layer)

| Field | Type | Meaning | Invariant |
|-------|------|---------|-----------|
| `id` | `String` (let) | stable identity | non-empty, unique across the file |
| `name` | `String` (let) | display name | non-empty |
| `bodies` | `[StarSystemBody]` (let) | the bodies, in data order | 1…16, exactly one of kind star |

Data order is the draw order (FR-010): a body later in the array draws over an earlier one.
`drawnBodies(atTick:)` returns the per-frame hand-off value below, in that order.

## DrawnBody / DrawnBodies (new, logic layer — the frame hand-off)

What the renderer receives per frame (FR-009): kind, size and world position at the frame's last
completed tick. The renderer never sees orbits, ids or names.

| Field | Type | Meaning | Invariant |
|-------|------|---------|-----------|
| `DrawnBody.kind` | `BodyKind` | which texture to draw | — |
| `DrawnBody.size` | `Double` | the square's edge, world units | finite, > 0 |
| `DrawnBody.position` | `Vector2` | world position at the frame's tick | finite |
| `DrawnBodies.count` | `Int` | how many slots are live | 0…16 |
| `DrawnBodies.storage` | `InlineArray<16, DrawnBody>` | fixed-capacity, no heap | — |

`InlineArray` is the standard library's fixed-capacity array — already the storage of
`CargoHold`'s amounts (`CargoHold.swift:36`), `PlannedPath`'s points (`PlannedPath.swift:23`) and
the order overlay's line points (`OrderOverlay.swift:43`). `Equatable` is hand-written slot by
slot, `CargoHold`'s precedent (`CargoHold.swift:84`). A ~600-byte stack value, built once per
frame and copied into `render` — the order overlay's shape (014 FR-013). An absent system is the
empty value: `count = 0`, nothing drawn.

## StarSystemList (new, logic layer)

The validated list loaded once at launch from `Resources/star-systems.json` (022's
`CommodityList` pattern, `Commodity.swift:30-97`).

| Member | Shape | Meaning |
|--------|-------|---------|
| `systems` | `[StarSystem]`, 1…8 | in file order; the **launch system** is the first — the only one the game draws until jumping exists |
| `init(decoding:)` | `throws(StarSystemListError)` | decode + validate whole; **no partial list is ever returned** |
| `load()` / `load(from:)` | `throws(StarSystemListError)` | the bundled file; `load(from:)` is the testable `fileMissing` path |

**Validation rules** (FR-006, FR-007), each one its own error in `StarSystemListError`
(`malformed(reason:)`, `empty`, `tooManySystems(max:)`, `tooManyBodies(id:max:)`,
`duplicateID`, `emptyID`, `emptyName(id:)`, `wrongStarCount(id:count:)`, `nonPositiveSize(id:)`,
`nonPositiveRadius(id:)`, `nonPositivePeriod(id:)`, `phaseOutsideOneTurn(id:)`,
`nonFiniteNumber(id:)`): the file present and well formed; at least one system; per system 1…16
bodies with exactly one star; ids unique and non-empty across the file; names non-empty; sizes,
radii and periods positive and finite; phases in [0, 2π); centres finite; at most 8 systems.
This validator is the place 026 adds its docking-radius rule (`specs/026-dock-order/spec.md:134`:
the loader and its failure mode are this feature's contract).

## The launch system (the shipped data)

The bundled file's content — data, retunable without code (spec Assumptions):

| Body | id | kind | size | placement |
|------|----|------|------|-----------|
| Ember | `star` | star | 600 | fixed (0, 0) — the superseded SKY-40 landmark |
| Thistle | `planet-a` | planet | 200 | orbit (0, 0), radius 1,800, phase 3π/2, period 21,600 ticks (6 min/rev) |
| Marrow | `planet-b` | planet | 150 | orbit (0, 0), radius 4,800, phase π/2, period 216,000 ticks (1 h/rev) |
| Cradle | `station` | station | 60 | fixed (400, 0) — the user-decided fixed dockable body, 70 units clear of the star's edge |

System: id `haven`, name `Haven`. The ship spawns at the world origin (004), on the star; the
station sits 400 units to the right.

## Per-frame state transitions (platform layer)

`FrameLoop` only; the logic layer has no transitions at all. Inside the counted frame
(`FrameLoop.drawFrame`, `FrameLoop.swift:400-500`), after 023's step 4c:

```text
step 4d  bodies = launchSystem?.drawnBodies(atTick: state.tickCount) ?? .empty   (NEW)
             — the frame's last completed tick, FR-009; ≤ 16 slots, six cos/sin calls, no heap
step 5   renderer.render(…, camera: camera, bodies: bodies, …)                    (CHANGED)
             — encodeBodies between the grid and the order overlay: background → grid →
               bodies → order overlay → ship → text (FR-010)
```

`launchSystem` is stored once from `Setup.launchSystem` (loaded once in
`GameSurfaceView.buildSetup()`, logged once on failure, `GameSurfaceView.swift:172-181`'s
commodity pattern) and is never mutated. 001's `contracts/frame-loop.md` gains step 4d (023's
plan set the precedent of amending that contract).

## BodySpritePlacement (new, rendering layer)

The pure placement for one body on one surface (FR-010), mirroring `ShipSpritePlacement`
(`ShipSpritePlacement.swift:56-80`) without the heading and with the size as a parameter: camera →
view position, snap the centre to a whole surface pixel, corners = centre ± half-size on both axes
(axis-aligned always), the same clip conversion. `init?(position:size:camera:surface:)`; `nil`
when the camera is `nil` (023 contract C15). Built per body per frame; allocates nothing
(FR-017). Tested headlessly like `ShipSpritePlacementTests`.

## BodySprites (new, rendering layer)

| Member | Value / shape | Meaning |
|--------|---------------|---------|
| textures | star, planet, station: `rgba8Unorm_srgb`, 1,024 × 1,024, full mip chain | SKY-87's art, decoded once through `ShipImageBitmap(contentsOf:expectedSize:)` |
| pipeline | **the ship's** `pipelineState` — `swiftsky_sprite_vertex` / `swiftsky_sprite_fragment` | no new pipeline, no new shader (`Shaders.metal:156-161`'s trilinear sampler is FR-011's smooth sampling) |
| built | once, in `Renderer.init`, through the texture-creation helper shared with the ship | a creation failure is `RendererError.bodyImageUnavailable(reason:)` → `body_image_unavailable` |
| per body per frame | placement → 32-byte `setVertexBytes` → `setFragmentTexture(kind)` → 4-vertex draw | the `encodeShip` shape (`Renderer.swift:258-283`); ≤ 16 per frame |

`Renderer.drawsBodies` (`Bool`, default `true`) exists only under `SWIFTSKY_INSTRUMENTATION`,
beside `drawsShip` and `drawsWorldGrid` (`Renderer.swift:77-86`); plain Release has neither the
flag nor `--no-bodies` and always draws bodies.

## Unchanged

- `Vector2`, `Ship`, `ShipPose`, `Simulation`, `SimulationState`, `TimeAccumulator`,
  `PlannedPath`, `CargoHold`, `CommodityList` (logic): untouched — the feature adds no
  simulation-state field or file to the per-tick path; `SimulationState` does not hold the system.
- `Camera`, `RenderSurface`, `ShipSprite`, `ShipSpritePlacement`, `OrderOverlay`, the debug grid
  (rendering): read, not changed (the ship's texture creation is extracted into a shared helper,
  its behaviour identical).
- `MoveOrderRequest`, `SurfaceEvent`, the tap/click paths, `DebugShipOptions` (platform):
  unchanged; input never sees bodies (FR-014).
- `Scripts/build-instrumented.sh`: unchanged. `Package.swift` gains the resource declarations;
  `Scripts/verify.sh` gains the three art-identity stages (research R2, R9).
