import Foundation
import Synchronization
import Testing

@testable import SwiftSkyPlatform
@testable import SwiftSkySimulation

#if SWIFTSKY_INSTRUMENTATION
import SwiftSkyAllocationCounter

/// Holds a value across a thread hand-off. The semaphore in `onDedicatedThread` orders the write before
/// the read, which is what makes the unchecked conformance sound.
private final class Handoff<Value>: @unchecked Sendable {
    var value: Value?
}

/// Runs `body` on a fresh thread and waits for it, so a counted stretch has a thread of its own: Swift
/// Testing runs other suites concurrently on its own threads, and those must not be counted (FR-002).
private func onDedicatedThread<Value: Sendable>(_ body: @escaping @Sendable () -> Value) -> Value {
    let handoff = Handoff<Value>()
    let done = DispatchSemaphore(value: 0)
    let thread = Thread {
        handoff.value = body()
        done.signal()
    }
    thread.start()
    done.wait()
    return handoff.value!
}

/// The flags the other-thread test shares between its threads. `Atomic` is non-copyable, so it cannot be
/// captured by an escaping closure directly.
private final class OtherThreadFlags: Sendable {
    let started = Atomic<Bool>(false)
    let stop = Atomic<Bool>(false)
    let allocations = Atomic<Int>(0)
}

/// Calls `body` `count` times without allocating. A `for _ in 0..<count` loop cannot be used inside a
/// counted stretch: in an unoptimised build its iterator is the standard library's unspecialised
/// `IndexingIterator.next`, which heap-allocates 40 bytes per step (found by this very counter).
private func repeatWithoutAllocating(_ count: Int, _ body: () -> Void) {
    var done = 0
    while done < count {
        body()
        done += 1
    }
}

/// A heap object of the app's own, for the Swift allocation test.
private final class Cell {
    var value = 0
}

/// libmalloc's `malloc_logger`, read through `dlsym` (contract C4): the address of whichever hook is
/// installed, or `nil`.
private func currentMallocLogger() -> UnsafeRawPointer? {
    let defaultHandle = UnsafeMutableRawPointer(bitPattern: -2)  // RTLD_DEFAULT
    guard let variable = dlsym(defaultHandle, "malloc_logger") else { return nil }
    return variable.load(as: UnsafeRawPointer?.self)
}

/// A C library function that allocates from inside its own image, standing in for Metal in the
/// attribution tests: `strdup` lives in libsystem_c, which no other allocation here passes through.
private let standInGraphicsImage = "/libsystem_c.dylib"

/// Installs the counter for `body` (the built-in graphics list unless `graphicsImage` is given), then
/// removes it.
private func withCounter<Result>(graphicsImage: String? = nil, _ body: () throws -> Result) rethrows -> Result {
    let installed: Bool
    if let graphicsImage {
        installed = graphicsImage.withCString { name in
            var names: [UnsafePointer<CChar>?] = [name]
            return names.withUnsafeMutableBufferPointer { sky_alloc_counter_install($0.baseAddress, 1) }
        }
    } else {
        installed = sky_alloc_counter_install(nil, 0)
    }
    precondition(installed, "the allocation counter was already installed")
    defer { sky_alloc_counter_uninstall() }
    return try body()
}

/// The hook is process-wide, so these tests run one at a time.
@Suite("Allocation counter", .serialized)
struct AllocationCounterTests {
    // MARK: - Counting (SC-001, contract C1)

    @Test("A stretch of N allocations reports exactly N, all the app's", arguments: [0, 1, 10, 1_000])
    func countsExactly(n: Int) {
        let counts = withCounter {
            onDedicatedThread {
                sky_alloc_frame_begin()
                repeatWithoutAllocating(n) { sky_alloc_probe() }
                return sky_alloc_frame_end()
            }
        }
        #expect(counts.app == UInt64(n))
        #expect(counts.graphics == 0)
    }

    @Test("Swift objects count one allocation each")
    func countsSwiftObjects() {
        let n = 100
        let counts = withCounter {
            onDedicatedThread {
                var kept = ContiguousArray<Cell>()
                kept.reserveCapacity(n)
                kept.append(Cell())  // warm-up: the type's metadata is set up outside the stretch
                kept.removeAll(keepingCapacity: true)
                sky_alloc_frame_begin()
                repeatWithoutAllocating(n) { kept.append(Cell()) }
                let counts = sky_alloc_frame_end()
                withExtendedLifetime(kept) {}
                return counts
            }
        }
        #expect(counts.app == UInt64(n))
        #expect(counts.graphics == 0)
    }

    @Test("Another thread's allocations during the stretch are not counted (FR-002)")
    func ignoresOtherThreads() {
        let flags = OtherThreadFlags()
        let counts = withCounter {
            let other = Thread {
                flags.started.store(true, ordering: .releasing)
                var made = 0
                while !flags.stop.load(ordering: .acquiring) || made < 100_000 {
                    sky_alloc_probe()
                    made += 1
                }
                flags.allocations.store(made, ordering: .releasing)
            }
            other.start()
            while !flags.started.load(ordering: .acquiring) {}
            let counts = onDedicatedThread {
                sky_alloc_frame_begin()
                repeatWithoutAllocating(10) { sky_alloc_probe() }
                return sky_alloc_frame_end()
            }
            flags.stop.store(true, ordering: .releasing)
            while flags.allocations.load(ordering: .acquiring) == 0 {}
            return counts
        }
        #expect(flags.allocations.load(ordering: .acquiring) >= 100_000)
        #expect(counts.app == 10)
        #expect(counts.graphics == 0)
    }

    @Test("Nothing is counted outside a stretch")
    func ignoresOutsideStretch() {
        let counts = withCounter {
            onDedicatedThread {
                repeatWithoutAllocating(10) { sky_alloc_probe() }
                sky_alloc_frame_begin()
                let counts = sky_alloc_frame_end()
                repeatWithoutAllocating(10) { sky_alloc_probe() }
                return counts
            }
        }
        #expect(counts.app == 0)
        #expect(counts.graphics == 0)
    }

    // MARK: - Attribution (contract C2)

    @Test("Allocations made inside a graphics image count as the framework's only")
    func attributesGraphicsImages() {
        let counts = withCounter(graphicsImage: standInGraphicsImage) {
            onDedicatedThread {
                let source = strdup("x")!  // outside the stretch
                sky_alloc_frame_begin()
                repeatWithoutAllocating(5) { free(strdup(source)) }
                repeatWithoutAllocating(10) { sky_alloc_probe() }
                let counts = sky_alloc_frame_end()
                free(source)
                return counts
            }
        }
        #expect(counts.graphics == 5)
        #expect(counts.app == 10)
    }

    // MARK: - Install and remove (contract C4)

    @Test("Install chains and uninstall restores the previous logger")
    func installAndUninstall() {
        let before = currentMallocLogger()
        #expect(sky_alloc_counter_install(nil, 0))
        let during = currentMallocLogger()
        #expect(during != nil)
        #expect(during != before)
        #expect(!sky_alloc_counter_install(nil, 0))  // a second install is refused, not stacked
        sky_alloc_counter_uninstall()
        #expect(currentMallocLogger() == before)
        #expect(sky_alloc_counter_install(nil, 0))  // and can be installed again
        sky_alloc_counter_uninstall()
        #expect(currentMallocLogger() == before)
    }

    // MARK: - Projectiles (SKY-60)

    /// The allocations of 120 one-tick advances, the hits in them and the fewest shots in flight.
    private func countAdvancing(
        _ prepare: @escaping @Sendable (inout SimulationState) -> Void
    ) -> (allocations: UInt64, hits: UInt64, fewest: Int) {
        withCounter {
            onDedicatedThread {
                var state = SimulationState()
                prepare(&state)
                var pose = ShipPose(state.playerShip)
                Simulation.advance(&state, ticks: 1, previousPose: &pose)
                var fewest = state.projectiles.count
                sky_alloc_frame_begin()
                repeatWithoutAllocating(120) {
                    Simulation.advance(&state, ticks: 1, previousPose: &pose)
                    fewest = min(fewest, state.projectiles.count)
                }
                return (sky_alloc_frame_end().app, state.projectiles.hitCount, fewest)
            }
        }
    }

    // An unoptimised build allocates a few times on every tick, shots or not, so the idle game is the
    // measure: a single allocation per tick for all the shots together would fail this. The instrumented
    // Release build shows the plain zero.
    @Test("Firing, flying, hitting and expiring with 200 shots in flight adds no allocation per tick")
    func projectilesAllocateNothing() {
        // The same resting ship in both games (SKY-63 steps it in both), so the
        // comparison measures the shots only.
        let idle = countAdvancing { state in
            state.insertShip(Ship(
                position: Vector2(x: 300, y: 0), velocity: .zero, heading: 0, angularVelocity: 0
            ))
        }
        let fight = countAdvancing { state in
            state.insertShip(Ship(
                position: Vector2(x: 300, y: 0), velocity: .zero, heading: 0, angularVelocity: 0
            ))
            state.setFiring(true)
            for index in 0..<210 {
                state.projectiles.add(Projectile(
                    shooter: state.playerShipID, position: Vector2(x: 0, y: 1_000 + Double(index)),
                    velocity: Vector2(x: 600, y: 0), damage: 10, damageType: .kinetic,
                    ticksRemaining: index < 5 ? 50 : 1_000
                ))
            }
        }
        #expect(fight.allocations < idle.allocations + 120)
        #expect(fight.hits > 0 && fight.fewest >= 200)
    }

    // MARK: - Flying a route and the map's snapshot (SKY-56 SC-005)

    /// The allocations of 3,000 one-tick advances of a ship just inside the jump radius, and the system it
    /// ends in.
    private func countFlying(to destination: Int?) -> (allocations: UInt64, system: Int) {
        let galaxy = try! GalaxyMap.load()
        return withCounter {
            onDedicatedThread {
                var state = SimulationState()
                state.playerShip.position = Vector2(x: Jump.jumpRadius - 1, y: 0)
                if let destination {
                    state.openMap(galaxy: galaxy)
                    state.plotRoute(to: destination, galaxy: galaxy)
                    state.flyRoute(reduceMotion: false)
                } else {
                    state.setOrder(to: Vector2(x: 0, y: 0))
                }
                var pose = ShipPose(state.playerShip)
                Simulation.advance(&state, ticks: 1, previousPose: &pose)
                sky_alloc_frame_begin()
                repeatWithoutAllocating(3_000) { Simulation.advance(&state, ticks: 1, previousPose: &pose) }
                return (sky_alloc_frame_end().app, state.currentSystemIndex)
            }
        }
    }

    // Against the idle game, as for the projectiles below: two jumps flown add no allocation per tick.
    @Test("Flying a two-jump route adds no allocation per tick")
    func routeAllocatesNothing() {
        let idle = countFlying(to: nil)
        let route = countFlying(to: 3)
        #expect(route.system != 0)
        #expect(route.allocations < idle.allocations + 300)
    }

    @Test("Building and comparing a snapshot with the map open allocates nothing")
    func mapSnapshotBuildAndCompareAllocateNothing() {
        let galaxy = try! GalaxyMap.load()
        let counts = withCounter {
            onDedicatedThread {
                var state = SimulationState()
                state.chart.setState(.knownUnlicensed, ofSystem: "quill")
                state.openMap(galaxy: galaxy)
                state.plotRoute(to: 3, galaxy: galaxy)
                var last = ScreenSnapshot(state: state, system: nil)
                last = ScreenSnapshot(state: state, system: nil)
                sky_alloc_frame_begin()
                repeatWithoutAllocating(1_000) {
                    let candidate = ScreenSnapshot(state: state, system: nil)
                    if candidate == last { last = candidate }
                }
                return sky_alloc_frame_end()
            }
        }
        #expect(counts.app == 0)
    }

    // MARK: - The snapshot's market fields (028 market-screen.md C4, 025 FR-002)

    @Test("Building and comparing a market snapshot allocates nothing")
    func marketSnapshotBuildAndCompareAllocateNothing() {
        // 028 contracts/market-screen.md C4 / 025 FR-002: the per-frame change check builds a
        // candidate and compares it against the last published value on every open frame — the
        // market's fields (wallet, receipt, 16 price rows, hold facts) must not turn that into an
        // allocation. Measured here because only this serialized suite may install the
        // process-wide hook; the field-by-field shape is pinned in ScreenSnapshotMarketTests.
        let counts = withCounter {
            onDedicatedThread {
                // The state, system and market are built outside the stretch: only the snapshot
                // build and the compare are counted, the frame loop's own per-frame work.
                var state = SimulationState(tickCount: 3, ship: Ship(), screenOpen: false)
                state.docked = DockTarget(bodyIndex: 0, centre: Vector2(x: 0, y: 0), dockingRadius: 10)
                state.marketOpen = true
                let station = StarSystemBody(
                    id: "port",
                    name: "Port",
                    kind: .station,
                    size: 6,
                    placement: .fixed(Vector2(x: 0, y: 0)),
                    dockingRadius: 10
                )
                let system = StarSystem(id: "sys", name: "S", bodies: [station])
                let list = try! CommodityList(decoding: Data("""
                { "commodities": [ { "id": "water", "name": "Water", "basePrice": 10 } ] }
                """.utf8))
                let market = try! StationMarketData(
                    decoding: Data("""
                    { "stations": [ { "id": "port", "prices": [
                        { "commodity": "water", "buy": 12, "sell": 7 } ] } ] }
                    """.utf8),
                    stationIDs: ["port"],
                    list: list
                )
                var last = ScreenSnapshot(state: state, system: system, market: market)
                // Warm-up: the first build's generic witness setup and the inline-array metadata
                // belong outside the stretch (the `Cell` warm-up's own precedent).
                last = ScreenSnapshot(state: state, system: system, market: market)
                sky_alloc_frame_begin()
                repeatWithoutAllocating(1_000) {
                    let candidate = ScreenSnapshot(state: state, system: system, market: market)
                    if candidate == last { last = candidate }
                }
                return sky_alloc_frame_end()
            }
        }
        #expect(counts.app == 0)
        #expect(counts.graphics == 0)
    }
}
#endif

// MARK: - Buckets (research R9)

@Suite("Frame allocation counts")
struct FrameAllocationCountsTests {
    @Test("Frames with and without an event go to their own fields")
    func separatesEventFrames() {
        var counts = FrameAllocationCounts()
        counts.record(app: 2, graphics: 5, appliedEvent: false)
        counts.record(app: 3, graphics: 5, appliedEvent: true)
        counts.record(app: 0, graphics: 5, appliedEvent: false)
        #expect(counts.appAllocations == 2)
        #expect(counts.eventAppAllocations == 3)
        #expect(counts.graphicsAllocations == 15)
    }

    @Test("Only frames without an event that allocated count as allocating frames")
    func countsAllocatingFrames() {
        var counts = FrameAllocationCounts()
        counts.record(app: 1, graphics: 0, appliedEvent: false)
        counts.record(app: 4, graphics: 0, appliedEvent: false)
        counts.record(app: 7, graphics: 0, appliedEvent: true)
        counts.record(app: 0, graphics: 9, appliedEvent: false)
        #expect(counts.allocatingFrames == 2)
    }

    @Test("Reset zeroes every field")
    func resets() {
        var counts = FrameAllocationCounts()
        counts.record(app: 1, graphics: 2, appliedEvent: false)
        counts.record(app: 3, graphics: 4, appliedEvent: true)
        counts.reset()
        #expect(counts == FrameAllocationCounts())
    }
}
