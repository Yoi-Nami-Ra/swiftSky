// StarSystem.swift — the star system model and the per-frame hand-off value (024, SKY-49).
//
// The whole per-frame side of the feature: the body types, the orbit position law and the
// DrawnBodies value the renderer receives. This file imports no Foundation at all — only the C
// library, for `cos`/`sin` (024 research R1, `ShipMotion.swift`'s precedent) — so nothing here can
// grow a launch-time dependency into the frame path. The launch-time side (decoding the bundled
// data file) lives in `StarSystemList.swift`, this layer's second Foundation file.

#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

/// Which sprite a body draws with (024 FR-001, contracts/star-system.md).
public enum BodyKind: Sendable, Equatable {
    case star
    case planet
    case station
}

/// A simple circular orbit around a fixed world point (024 FR-003).
///
/// Angles are radians, counter-clockwise; the radius is world units; the period is whole
/// simulation ticks (60 per second, 001 FR-021a). The phase is the angle at tick 0, in `[0, 2π)`.
public struct Orbit: Sendable, Equatable {
    /// The fixed world point orbited (any finite point — the world is unbounded).
    public let centre: Vector2
    /// The orbit radius, world units (finite, > 0).
    public let radius: Double
    /// The angle at tick 0, radians (finite, in `[0, 2π)` — one turn).
    public let phase: Double
    /// Ticks per revolution (> 0; 1 is legal: a full turn per tick).
    public let period: UInt64
}

/// Where a body sits: a fixed world point, or an `Orbit` (024 FR-001, FR-003).
public enum BodyPlacement: Sendable, Equatable {
    case fixed(Vector2)
    case orbit(Orbit)
}

/// One body of a system (024 FR-001, FR-002).
public struct StarSystemBody: Sendable, Equatable {
    /// Stable identity: non-empty, unique across the file (028 keys market prices by it).
    public let id: String
    /// Display name: non-empty (027's docked screen shows it; nothing shows it here).
    public let name: String
    /// Which sprite the body draws with.
    public let kind: BodyKind
    /// The edge of its drawn square, world units (finite, > 0).
    public let size: Double
    /// Fixed or orbiting; validated at load (contracts/star-system.md C11–C14).
    public let placement: BodyPlacement
    /// The body's docking zone radius, world units, or `nil` when the body is not dockable
    /// (026 FR-002): a body is dockable iff it carries one. The loader's rule (026 FR-008,
    /// contracts/docking.md C11) — a radius must be finite, at least
    /// `max(Docking.minimumRadius, size·√2/2)` (the circumscribed radius of the drawn square), and
    /// carried only by a fixed planet or station; a star or an orbiting body carrying one fails the
    /// whole load. Nothing here re-checks: the value arrives validated or absent, and the hit-test
    /// (`Docking.dockTarget(under:in:)`) reads it as the dockability flag.
    public let dockingRadius: Double?

    /// Creates a body. `dockingRadius` defaults to `nil` — not dockable, exactly as before 026.
    public init(
        id: String,
        name: String,
        kind: BodyKind,
        size: Double,
        placement: BodyPlacement,
        dockingRadius: Double? = nil
    ) {
        self.id = id
        self.name = name
        self.kind = kind
        self.size = size
        self.placement = placement
        self.dockingRadius = dockingRadius
    }

    /// The body's world position at tick `t` — pure, allocation-free, deterministic
    /// (024 FR-003, FR-004, contracts/star-system.md C1–C8).
    ///
    /// A fixed placement returns the stored position, bit-identical at every tick. An orbit reduces
    /// the tick modulo the period first — an exact `UInt64` remainder, so the angle stays within
    /// `[phase, phase + 2π)` and the trigonometry loses no argument precision at any tick, which
    /// makes `position(atTick: t)` bit-identical to `position(atTick: t % period)` for any `t`.
    public func position(atTick t: UInt64) -> Vector2 {
        switch placement {
        case .fixed(let position):
            return position
        case .orbit(let orbit):
            let steps = t % orbit.period
            let angle = orbit.phase + 2 * Double.pi * Double(steps) / Double(orbit.period)
            return orbit.centre + Vector2(x: cos(angle), y: sin(angle)) * orbit.radius
        }
    }
}

/// One star system: its bodies in data order, which is the draw order — a body later in the array
/// draws over an earlier one (024 FR-002, FR-010).
public struct StarSystem: Sendable, Equatable {
    /// Stable identity: non-empty, unique across the file.
    public let id: String
    /// Display name: non-empty.
    public let name: String
    /// The bodies, in data order (1…16, exactly one star — the loader's rules).
    public let bodies: [StarSystemBody]

    /// The per-frame hand-off value: kind, size and position per body, in data order
    /// (024 FR-009, contracts/star-system.md C9–C10, body-drawing.md C17–C19).
    ///
    /// Pure and allocation-free: fixed-capacity storage filled on the stack, at most one
    /// `DrawnBody` per body, thrown away with the frame.
    public func drawnBodies(atTick t: UInt64) -> DrawnBodies {
        var drawn = DrawnBodies.empty
        for body in bodies {
            drawn.append(DrawnBody(kind: body.kind, size: body.size, position: body.position(atTick: t)))
        }
        return drawn
    }
}

/// One body as the renderer sees it: which texture, how big, and where (024 FR-009).
///
/// The renderer never sees orbits, ids or names — the hand-off adds no interpretation beyond
/// `position(atTick:)`'s value for the frame's tick (contracts/star-system.md C10).
public struct DrawnBody: Sendable, Equatable {
    /// Which texture to draw.
    public let kind: BodyKind
    /// The square's edge, world units.
    public let size: Double
    /// World position at the frame's tick.
    public let position: Vector2
}

/// The per-frame hand-off value the renderer receives (024 FR-009, body-drawing.md C17–C19).
///
/// Fixed-capacity inline storage — ~600 bytes of stack, never allocating (024 FR-017, research
/// R5, the `CargoHold`/`PlannedPath` storage precedent). An absent or failed-to-load system is
/// the `empty` value: nothing drawn. `Equatable` is written by hand, slot by slot, because
/// `InlineArray` is not `Equatable` (`CargoHold.swift:84`'s precedent).
public struct DrawnBodies: Sendable, Equatable {
    /// The most bodies a drawn system can carry (FR-005's per-system bound).
    public static let maxBodies = 16

    /// The empty value: `count` 0, nothing drawn (024 FR-008, body-drawing.md C19).
    public static let empty = DrawnBodies()

    /// How many slots are live, 0…`maxBodies`. Slots `count…` hold an unspecified filler.
    public private(set) var count: Int

    /// The fixed-capacity storage. Slots `0..<count` are the drawn bodies, in data order.
    public private(set) var storage: InlineArray<16, DrawnBody>

    /// Creates the empty value (the only public way in — the renderer is handed values, never
    /// builds them).
    public init() {
        self.count = 0
        self.storage = InlineArray(repeating: DrawnBody(kind: .star, size: 0, position: .zero))
    }

    /// Appends one drawn body, allocation-free. A body past the 16-slot bound is not stored —
    /// the loader's rule means no valid system ever reaches it.
    mutating func append(_ body: DrawnBody) {
        guard count < Self.maxBodies else { return }
        storage[count] = body
        count += 1
    }

    /// Equal when the count and every slot are (`InlineArray` is not `Equatable`).
    public static func == (lhs: DrawnBodies, rhs: DrawnBodies) -> Bool {
        guard lhs.count == rhs.count else { return false }
        var i = 0
        while i < maxBodies {
            if lhs.storage[i] != rhs.storage[i] { return false }
            i += 1
        }
        return true
    }
}
