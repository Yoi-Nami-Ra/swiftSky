# Contract: The Star System Model and Its Data

**Feature**: `024-star-system-model` | **Module**: `SwiftSkySimulation`

The logic layer's public model, the bundled data file, its validation, and the derived positions —
for the frame loop, for 026's dock order (which extends it), and for 027/028 (which read its names
and ids). The rendering side — the frame hand-off, placement and drawing — is in
[body-drawing.md](./body-drawing.md); shapes in [data-model.md](../data-model.md), reasons in
[research.md](../research.md).

## The model

```swift
public enum BodyKind: Sendable, Equatable { case star, planet, station }

public enum BodyPlacement: Sendable, Equatable {
    case fixed(Vector2)
    case orbit(Orbit)
}

public struct Orbit: Sendable, Equatable {
    public let centre: Vector2     // a fixed world point, finite
    public let radius: Double      // world units, finite, > 0
    public let phase: Double       // radians, in [0, 2π)
    public let period: UInt64      // ticks per revolution, > 0
}

public struct StarSystemBody: Sendable, Equatable {
    public let id: String          // non-empty, unique across the file
    public let name: String        // non-empty
    public let kind: BodyKind
    public let size: Double        // world units, finite, > 0
    public let placement: BodyPlacement

    /// The body's world position at tick t — pure, allocation-free, deterministic.
    public func position(atTick t: UInt64) -> Vector2
}

public struct StarSystem: Sendable, Equatable {
    public let id: String          // non-empty, unique across the file
    public let name: String        // non-empty
    public let bodies: [StarSystemBody]   // data order; 1…16, exactly one star

    /// The per-frame hand-off value: kind, size and position per body, in data order.
    public func drawnBodies(atTick t: UInt64) -> DrawnBodies
}
```

## Position guarantees

| # | Given | Then |
|---|-------|------|
| C1 | a body with a `.fixed` placement | `position(atTick:)` returns the stored position, bit-identical at every tick, including 0, 1 and 10⁹ (FR-004) |
| C2 | a body with an `.orbit` placement, any tick t | `position(atTick: t)` equals `centre + radius · (cos(θ₀ + 2π·(t mod T)/T), sin(θ₀ + 2π·(t mod T)/T))`, evaluated with the tick reduced modulo the period first — an exact integer step — so the angle stays within `[θ₀, θ₀ + 2π)` and loses no argument precision at any tick (FR-003) |
| C3 | the same body, the same tick, ten separate runs | bit-identical positions every run (FR-003, SC-003; `StateBits` comparison) |
| C4 | an orbiting body, `position(atTick: t)` vs `position(atTick: t mod T)` | bit-identical, for any t including 10⁹ (FR-003's reduction, exact test) |
| C5 | an orbiting body whose position is within 10⁶ world units of the origin | the position is within 1e-9 world units of the exact real-number closed form (FR-003; the shipped demo's positions, ≤ 4,950 units, sit entirely in this regime) |
| C6 | an orbiting body with coordinates up to 10⁹ units and ticks up to 10⁹ | the position is finite and bit-identical to the closed form evaluated in double precision with the same reduction — the documented limits; beyond 10⁶ units from the origin the double result's own rounding, not the formula, bounds agreement (FR-003) |
| C7 | an orbit with period 1 | legal; the position is well defined at every tick (a full turn per tick), no error |
| C8 | computing positions and building `drawnBodies` | never allocates; no state is stored per tick — the position is a pure function of the tick count (FR-001, FR-017) |

## `drawnBodies(atTick:)`

| # | Given | Then |
|---|-------|------|
| C9 | any system | a `DrawnBodies` value (body-drawing.md C17–C19): one `DrawnBody` per body — kind, size, position at the tick — in data order, count = the system's body count |
| C10 | the position a `DrawnBody` carries | `position(atTick:)`'s value for that tick, unchanged — the hand-off adds no interpretation (FR-009) |

## The data file and its validation

```swift
public struct StarSystemList: Sendable, Equatable {
    public let systems: [StarSystem]        // 1…8, file order
    public init(decoding data: Data) throws(StarSystemListError)
    public static func load() throws(StarSystemListError)          // Resources/star-systems.json
    static func load(from bundle: Bundle) throws(StarSystemListError)   // testable fileMissing path
}
```

The file is `Sources/SwiftSkySimulation/Resources/star-systems.json`, shape and launch content in
[data-model.md](../data-model.md); adding a system, a body or a value needs no code (FR-006).

| # | A file that… | Loads as |
|---|--------------|----------|
| C11 | is missing, or not well-formed JSON, or a body carries both or neither of `fixed` / `orbit` | `StarSystemListError.fileMissing` / `.malformed(reason:)` — never a partial list (FR-007) |
| C12 | is empty, holds 9 systems, or a system with 17 bodies | `.empty` / `.tooManySystems(max: 8)` / `.tooManyBodies(id: max: 16)` (FR-005, FR-007) |
| C13 | names a duplicate id, an empty id, an empty name, or a system with 0 or 2 stars | `.duplicateID(id)` / `.emptyID` / `.emptyName(id:)` / `.wrongStarCount(id: count:)` (FR-002, FR-007) |
| C14 | has a non-positive size, radius or period, or a phase outside [0, 2π) | `.nonPositiveSize(id:)` / `.nonPositiveRadius(id:)` / `.nonPositivePeriod(id:)` / `.phaseOutsideOneTurn(id:)` (FR-007) |
| C15 | passes every rule | the validated list, immutable thereafter; loaded **once** at launch (FR-008) |

**Amendment to C14 (decided by the user, 2026-12-14)**: the original C14 also promised that "a JSON
`1e999` decodes to infinity" and mapped it to `.nonFiniteNumber(id:)`. That premise is false on this
platform (Xcode 27 / macOS 26 Foundation): `JSONDecoder` and `JSONSerialization` both reject a number
they cannot represent as a parse error ("Number 1e999 is not representable in Swift"), so a JSON
`1e999` fails the **whole file** as `.malformed(reason:)` before validation runs — never a partial
list. The validator's finite re-checks (`nonFiniteNumber(id:)`) stay as defense in depth: unreachable
from JSON input on this platform, they guard programmatic construction of the list.

**The launch system** is `systems.first` — the only one the game draws until jumping exists
(FR-009). **The loader is the extension point 026 builds on**: its docking-radius rule joins this
validator, and its failure surface is FR-008's, not a new one (`specs/026-dock-order/spec.md:134`).

## Launch failure

| # | Given | Then |
|---|-------|------|
| C16 | a launch whose system file fails to load | one log line (`star system unavailable: <error>`, subsystem `com.swiftsky.app`, category `frame` — the commodity precedent), then the game runs with no bodies drawn: the empty `DrawnBodies`, nothing on screen, no crash, no partial draw (FR-008) |

## Callers after this feature

- `FrameLoop` (platform): loads once via `Setup.launchSystem`, computes `drawnBodies(atTick:)`
  once per frame (body-drawing.md C20–C21).
- 026 (dock order, extends this model): a body's data gains a `dockingRadius`; the validator gains
  its rule; the hit-test calls `position(atTick:)` at order time. Orbiting bodies carry no docking
  radius for now (user decision 2026-12-14).
- 027 (docked screen, reads): the docked body's `name`. 028 (market, reads): the station's `id`.
- The renderer never calls anything here but reads the `DrawnBodies` value it is handed (FR-009).
