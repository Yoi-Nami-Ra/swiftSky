// GalaxyMap.swift — the star systems' map positions, the jump lanes between them and route
// finding (SKY-54). No Foundation: decoding lives in `StarSystemList.swift`, beside the list it
// is read with, from the same bundled `star-systems.json`.

/// One star system on the galaxy map.
public struct GalaxySystem: Sendable, Equatable {
    public let system: StarSystem
    /// Where the system sits on the map, in map units (finite; unrelated to world units).
    public let mapPosition: Vector2
}

/// The galaxy: its systems in file order, joined by two-way jump lanes. A system is named by its
/// index into `systems`.
public struct GalaxyMap: Sendable, Equatable {
    /// The home system, Haven: the first in the file, where a new game starts and an emergency jump
    /// leads (SKY-116).
    public static let homeIndex = 0

    public let systems: [GalaxySystem]

    /// Per system, the indices one lane away, ascending. Symmetric by construction.
    private let lanes: [[Int]]

    /// `lanes` are index pairs, already validated by the loader.
    init(systems: [GalaxySystem], lanes pairs: [(Int, Int)]) {
        var lanes = Array(repeating: [Int](), count: systems.count)
        for (a, b) in pairs {
            lanes[a].append(b)
            lanes[b].append(a)
        }
        self.systems = systems
        self.lanes = lanes.map { $0.sorted() }
    }

    /// The index of the system with this id, or `nil`.
    public func index(ofSystemID id: String) -> Int? {
        systems.firstIndex { $0.system.id == id }
    }

    /// The systems one jump from `index`, ascending; empty for an index outside the map.
    public func neighbours(of index: Int) -> [Int] {
        systems.indices.contains(index) ? lanes[index] : []
    }

    /// A route with the fewest jumps, both ends included (`[start]` when they are the same), or
    /// `nil` when no lanes connect them or an index is outside the map. Equally short routes are
    /// settled by the lower system index, so the answer never varies.
    public func route(from start: Int, to destination: Int) -> [Int]? {
        guard systems.indices.contains(start), systems.indices.contains(destination) else { return nil }
        // Breadth-first: the first time a system is reached is by a shortest route.
        var previous: [Int: Int] = [start: start]
        var queue = [start]
        var head = 0
        while head < queue.count {
            let current = queue[head]
            head += 1
            if current == destination {
                var route = [destination]
                while let last = route.last, last != start, let step = previous[last] {
                    route.append(step)
                }
                return route.reversed()
            }
            for next in lanes[current] where previous[next] == nil {
                previous[next] = current
                queue.append(next)
            }
        }
        return nil
    }
}
