// StarSystemList.swift — the validated star system list loaded from the bundled data file (024, SKY-49).
//
// This is the logic layer's second Foundation file (after `Commodity.swift`), for `Bundle.module`
// and `JSONDecoder`. Nothing here runs per frame: the list is loaded once at launch and never
// touched on the frame path (024 research R1, FR-008). The model it builds lives in
// `StarSystem.swift`, which imports no Foundation at all.

import Foundation

/// Why a star system list could not be built. No partial list is ever returned (024 FR-007,
/// contracts/star-system.md C11–C14). Mirrors `CommodityListError` (`Commodity.swift:18-28`).
public enum StarSystemListError: Error, Equatable, Sendable {
    case fileMissing
    case malformed(reason: String)
    case empty
    case tooManySystems(max: Int)
    case tooManyBodies(id: String, max: Int)
    case duplicateID(String)
    case emptyID
    case emptyName(id: String)
    case wrongStarCount(id: String, count: Int)
    case nonPositiveSize(id: String)
    case nonPositiveRadius(id: String)
    case nonPositivePeriod(id: String)
    case phaseOutsideOneTurn(id: String)
    case nonFiniteNumber(id: String)
    /// A docking radius on a star — the star is never dockable (026 FR-002, contracts/docking.md
    /// C11).
    case dockingRadiusOnStar(id: String)
    /// A docking radius on an orbiting body — a dockable body stays fixed, so its position
    /// snapshot can never go stale (user decision 2026-12-14; 026 FR-008, C11).
    case dockingRadiusOnOrbitingBody(id: String)
    /// A non-finite docking radius (026 FR-008, C11).
    case dockingRadiusNotFinite(id: String)
    /// A docking radius below the floor `max(minimumRadius, size·√2/2)` — the circumscribed
    /// radius of the body's drawn square, so the zone covers the body's art (026 FR-008, C11).
    case dockingRadiusBelowFloor(id: String)
    /// A jump lane naming a system the file does not have (SKY-54).
    case unknownLaneSystem(String)
    /// A jump lane from a system to itself.
    case laneToItself(String)
    /// Two lanes joining the same pair of systems, in either order.
    case duplicateLane(String, String)
}

/// The ordered, validated star system list (1...8 systems, each 1...16 bodies with exactly one
/// star, unique non-empty ids and non-empty names, positive finite sizes, radii and periods,
/// phases in `[0, 2π)`, finite centres — 024 FR-005, FR-007). Since 026 the same validation covers
/// each body's optional `dockingRadius`: finite, at least `max(2, size·√2/2)`, and carried only by
/// a fixed planet or station — never a star, never an orbiting body (026 FR-008,
/// contracts/docking.md C11) — with the same fail-the-whole-load surface.
///
/// The launch system is `systems.first` — the only one the game draws until jumping exists
/// (FR-009).
public struct StarSystemList: Sendable, Equatable {
    /// The most systems a file may hold (FR-005).
    public static let maxSystems = 8

    /// The most bodies one system may hold (FR-005).
    public static let maxBodies = 16

    /// The systems, in file order (1…8).
    public let systems: [StarSystem]

    /// How many systems the list holds.
    public var count: Int { systems.count }

    private struct FileShape: Decodable {
        struct FixedPlacement: Decodable {
            let position: [Double]
        }
        struct OrbitPlacement: Decodable {
            let centre: [Double]
            let radius: Double
            let phase: Double
            let period: UInt64
        }
        struct Body: Decodable {
            enum Kind: String, Decodable {
                case star, planet, station
            }
            let id: String
            let name: String
            let kind: Kind
            let size: Double
            let fixed: FixedPlacement?
            let orbit: OrbitPlacement?
            let dockingRadius: Double?
        }
        struct System: Decodable {
            let id: String
            let name: String
            let bodies: [Body]
        }
        let systems: [System]
    }

    /// Decodes and validates the whole file — one system id namespace and one body id namespace,
    /// each unique and non-empty across the file — and never returns a partial list (FR-007).
    public init(decoding data: Data) throws(StarSystemListError) {
        let file: FileShape
        do {
            file = try JSONDecoder().decode(FileShape.self, from: data)
        } catch {
            throw .malformed(reason: String(describing: error))
        }
        if file.systems.isEmpty { throw .empty }
        if file.systems.count > Self.maxSystems { throw .tooManySystems(max: Self.maxSystems) }

        // One turn, the phase's exclusive upper bound (FR-007, C14).
        let oneTurn = 2 * Double.pi

        var list: [StarSystem] = []
        list.reserveCapacity(file.systems.count)
        var seenSystemIDs = Set<String>()
        var seenBodyIDs = Set<String>()

        for system in file.systems {
            if system.id.isEmpty { throw .emptyID }
            if !seenSystemIDs.insert(system.id).inserted { throw .duplicateID(system.id) }
            if system.name.isEmpty { throw .emptyName(id: system.id) }
            if system.bodies.count > Self.maxBodies {
                throw .tooManyBodies(id: system.id, max: Self.maxBodies)
            }
            let starCount = system.bodies.count { $0.kind == .star }
            if starCount != 1 { throw .wrongStarCount(id: system.id, count: starCount) }

            var bodies: [StarSystemBody] = []
            bodies.reserveCapacity(system.bodies.count)

            for body in system.bodies {
                if body.id.isEmpty { throw .emptyID }
                if !seenBodyIDs.insert(body.id).inserted { throw .duplicateID(body.id) }
                if body.name.isEmpty { throw .emptyName(id: body.id) }

                // Every number is re-checked finite after decode — defense in depth for
                // programmatic construction: on this platform a JSON `1e999` is rejected at
                // parse as `.malformed`, never a value (FR-007, C14's amendment).
                if !body.size.isFinite { throw .nonFiniteNumber(id: body.id) }
                if body.size <= 0 { throw .nonPositiveSize(id: body.id) }

                // Exactly one of `fixed` / `orbit` — both or neither is `malformed` (C11).
                if (body.fixed == nil) == (body.orbit == nil) {
                    throw .malformed(reason: body.fixed != nil
                        ? "body \(body.id) carries both fixed and orbit"
                        : "body \(body.id) carries neither fixed nor orbit")
                }
                let placement: BodyPlacement
                if let fixed = body.fixed {
                    guard fixed.position.count == 2 else {
                        throw .malformed(reason: "body \(body.id) fixed position is not [x, y]")
                    }
                    let x = fixed.position[0], y = fixed.position[1]
                    if !x.isFinite || !y.isFinite { throw .nonFiniteNumber(id: body.id) }
                    placement = .fixed(Vector2(x: x, y: y))
                } else if let orbit = body.orbit {
                    guard orbit.centre.count == 2 else {
                        throw .malformed(reason: "body \(body.id) orbit centre is not [x, y]")
                    }
                    let cx = orbit.centre[0], cy = orbit.centre[1]
                    if !cx.isFinite || !cy.isFinite { throw .nonFiniteNumber(id: body.id) }
                    if !orbit.radius.isFinite { throw .nonFiniteNumber(id: body.id) }
                    if orbit.radius <= 0 { throw .nonPositiveRadius(id: body.id) }
                    if !orbit.phase.isFinite { throw .nonFiniteNumber(id: body.id) }
                    if orbit.phase < 0 || orbit.phase >= oneTurn { throw .phaseOutsideOneTurn(id: body.id) }
                    if orbit.period == 0 { throw .nonPositivePeriod(id: body.id) }
                    placement = .orbit(Orbit(
                        centre: Vector2(x: cx, y: cy),
                        radius: orbit.radius,
                        phase: orbit.phase,
                        period: orbit.period
                    ))
                } else {
                    throw .malformed(reason: "body \(body.id) carries neither fixed nor orbit")
                }

                let kind: BodyKind
                switch body.kind {
                case .star: kind = .star
                case .planet: kind = .planet
                case .station: kind = .station
                }

                // The docking radius, present only on a fixed planet or station, never adjusted
                // silently (026 FR-002, FR-008, contracts/docking.md C11): kind and placement
                // first, then the value's own rules. The floor is the larger of the constant
                // minimum and the circumscribed radius of the drawn square (`size·√2/2`, half its
                // diagonal — 024 FR-010 draws squares of `size`), so the zone covers the body's
                // art and a station-keeping ship is always inside it.
                if let dockingRadius = body.dockingRadius {
                    if body.kind == .star { throw .dockingRadiusOnStar(id: body.id) }
                    if case .orbit = placement { throw .dockingRadiusOnOrbitingBody(id: body.id) }
                    if !dockingRadius.isFinite { throw .dockingRadiusNotFinite(id: body.id) }
                    let floor = max(Docking.minimumRadius, body.size * 2.0.squareRoot() / 2.0)
                    if dockingRadius < floor { throw .dockingRadiusBelowFloor(id: body.id) }
                }

                bodies.append(StarSystemBody(
                    id: body.id,
                    name: body.name,
                    kind: kind,
                    size: body.size,
                    placement: placement,
                    dockingRadius: body.dockingRadius
                ))
            }
            list.append(StarSystem(id: system.id, name: system.name, bodies: bodies))
        }
        systems = list
    }

    /// Loads the list from the bundled `star-systems.json`.
    ///
    /// A missing `star-systems.json` inside the resource bundle throws `.fileMissing`. A missing
    /// resource bundle does not throw: SwiftPM's generated `Bundle.module` stops the process with
    /// `fatalError` before this code runs, as it does for `commodities.json` (`Commodity.swift:86-91`).
    public static func load() throws(StarSystemListError) -> StarSystemList {
        try load(from: .module)
    }

    /// Loads `star-systems.json` from `bundle`. The testable path for `.fileMissing`.
    static func load(from bundle: Bundle) throws(StarSystemListError) -> StarSystemList {
        guard let url = bundle.url(forResource: "star-systems", withExtension: "json"),
              let data = try? Data(contentsOf: url)
        else { throw .fileMissing }
        return try StarSystemList(decoding: data)
    }
}

extension GalaxyMap {
    /// The galaxy's own keys in `star-systems.json`; `StarSystemList` reads the rest.
    private struct FileShape: Decodable {
        struct System: Decodable {
            let mapPosition: [Double]
        }
        let systems: [System]
        let lanes: [[String]]
    }

    /// Decodes and validates the whole file: the systems by `StarSystemList`'s rules, then a
    /// finite map position for each, and lanes that join two different known systems once. Never
    /// returns a partial map.
    public init(decoding data: Data) throws(StarSystemListError) {
        let list = try StarSystemList(decoding: data)
        let file: FileShape
        do {
            file = try JSONDecoder().decode(FileShape.self, from: data)
        } catch {
            throw .malformed(reason: String(describing: error))
        }

        var systems: [GalaxySystem] = []
        for (system, entry) in zip(list.systems, file.systems) {
            guard entry.mapPosition.count == 2 else {
                throw .malformed(reason: "system \(system.id) map position is not [x, y]")
            }
            let x = entry.mapPosition[0], y = entry.mapPosition[1]
            if !x.isFinite || !y.isFinite { throw .nonFiniteNumber(id: system.id) }
            systems.append(GalaxySystem(system: system, mapPosition: Vector2(x: x, y: y)))
        }

        var pairs: [(Int, Int)] = []
        var seen = Set<[Int]>()
        for lane in file.lanes {
            guard lane.count == 2 else {
                throw .malformed(reason: "lane \(lane) is not [system, system]")
            }
            let ends = try lane.map { id throws(StarSystemListError) in
                guard let index = list.systems.firstIndex(where: { $0.id == id }) else {
                    throw .unknownLaneSystem(id)
                }
                return index
            }
            if ends[0] == ends[1] { throw .laneToItself(lane[0]) }
            if !seen.insert(ends.sorted()).inserted { throw .duplicateLane(lane[0], lane[1]) }
            pairs.append((ends[0], ends[1]))
        }
        self.init(systems: systems, lanes: pairs)
    }

    /// Loads the galaxy from the bundled `star-systems.json`.
    public static func load() throws(StarSystemListError) -> GalaxyMap {
        guard let url = Bundle.module.url(forResource: "star-systems", withExtension: "json"),
              let data = try? Data(contentsOf: url)
        else { throw .fileMissing }
        return try GalaxyMap(decoding: data)
    }
}
