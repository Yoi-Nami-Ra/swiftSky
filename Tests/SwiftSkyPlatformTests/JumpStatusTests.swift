import CoreGraphics
import SwiftSkyRendering
import Testing

@testable import SwiftSkyPlatform
@testable import SwiftSkySimulation

/// What the player reads about jump fuel, and when it is published (SKY-116).
@Suite("Jump status")
struct JumpStatusTests {
    private let galaxy: GalaxyMap

    init() throws {
        galaxy = try GalaxyMap.load()
    }

    private func lines(_ status: JumpStatus, keys: Bool = true) -> [String] {
        status.lines(jumpKey: keys ? "J" : nil, emergencyKey: keys ? "E" : nil, mapKey: keys ? "M" : nil) {
            galaxy.systems[$0].system.name
        }
    }

    /// A state with a route plotted to `destination` and the map closed again.
    private func plotted(to destination: Int) -> SimulationState {
        var state = SimulationState()
        state.openMap(galaxy: galaxy)
        state.plotRoute(to: destination, galaxy: galaxy)
        state.closeMap()
        return state
    }

    @Test func publishesTheFirstStatusAndEveryChange() throws {
        var publisher = JumpStatusPublisher()
        var state = SimulationState()
        let firstPublished = publisher.next(state: state, galaxy: galaxy, timestamp: 0)
        let first = try #require(firstPublished)
        #expect(lines(first) == ["Jump fuel: 120 / 120", "Galaxy map (press M)"])
        #expect(lines(first, keys: false) == ["Jump fuel: 120 / 120"])
        let repeated1 = publisher.next(state: state, galaxy: galaxy, timestamp: 1)
        #expect(repeated1 == nil)

        state = plotted(to: 1)
        let vesper = galaxy.systems[1].system.name
        let routePublished = publisher.next(state: state, galaxy: galaxy, timestamp: 2)
        let route = try #require(routePublished)
        #expect(lines(route) == ["Jump fuel: 120 / 120", "Next jump: \(vesper), 26 fuel (press J)"])
        #expect(lines(route, keys: false).last == "Next jump: \(vesper), 26 fuel")

        state.playerShip.fuel.amount = 20
        let lowPublished = publisher.next(state: state, galaxy: galaxy, timestamp: 3)
        let low = try #require(lowPublished)
        #expect(lines(low) == [
            "Jump fuel: 20 / 120", "Next jump: \(vesper), 26 fuel, not enough in the tank",
        ])

        state.route = nil
        state.currentSystemIndex = 1
        let awayPublished = publisher.next(state: state, galaxy: galaxy, timestamp: 4)
        let away = try #require(awayPublished)
        let haven = galaxy.systems[0].system.name
        #expect(lines(away).last == "Emergency jump to \(haven): 250 credits (press E)")
        let repeated2 = publisher.next(state: state, galaxy: nil, timestamp: 5)
        #expect(repeated2 == nil)
    }

    @Test func aRouteBeingFlownNamesNoKeyAndItsStopIsARefusal() throws {
        var publisher = JumpStatusPublisher()
        var state = plotted(to: 3)
        let flown = state.flyRoute(reduceMotion: false)
        #expect(flown == nil)
        let underwayPublished = publisher.next(state: state, galaxy: galaxy, timestamp: 0)
        let underway = try #require(underwayPublished)
        #expect(underway.isUnderway)
        #expect(lines(underway).last == "Next jump: \(galaxy.systems[1].system.name), 26 fuel")

        state.playerShip.fuel.amount = 10
        state.continueRoute()
        let stoppedPublished = publisher.next(state: state, galaxy: galaxy, timestamp: 1)
        let stopped = try #require(stoppedPublished)
        #expect(!stopped.isUnderway)
        #expect(stopped.rejection == .insufficientFuel)
        #expect(stopped.rejectionCount == underway.rejectionCount + 1)
        // Noted once: the reason stays on the route, the refusal expires.
        let expiredPublished = publisher.next(state: state, galaxy: galaxy, timestamp: 6)
        let expired = try #require(expiredPublished)
        #expect(expired.rejection == nil && expired.rejectionCount == stopped.rejectionCount)
    }

    @Test func onlyARefusalIsPublishedDuringATransition() {
        var publisher = JumpStatusPublisher()
        var state = plotted(to: 1)
        state.playerShip.position = Vector2(x: Jump.jumpRadius + 100, y: 0)
        let flown = state.flyRoute(reduceMotion: false)
        #expect(flown == nil)
        _ = publisher.next(state: state, galaxy: galaxy, timestamp: 0)
        var ticks = 0
        while !state.isJumpTransitioning, ticks < 10_000 {
            state = Simulation.advance(state, ticks: 1)
            ticks += 1
        }
        #expect(state.isJumpTransitioning)
        let during = publisher.next(state: state, galaxy: galaxy, timestamp: 1)
        #expect(during == nil)
        publisher.noteOrder(.alreadyJumping)
        let refused = publisher.next(state: state, galaxy: galaxy, timestamp: 1.5)
        #expect(refused?.rejection == .alreadyJumping && refused?.destinationIndex == 1)
        let again = publisher.next(state: state, galaxy: galaxy, timestamp: 1.6)
        #expect(again == nil)
        state = Simulation.advance(state, ticks: Jump.transitionTicks)
        let arrived = publisher.next(state: state, galaxy: galaxy, timestamp: 2)
        #expect(arrived != nil && arrived?.destinationIndex == nil)
    }

    @Test func aRefusalIsShownForAWhileAndCountedEveryTime() throws {
        var publisher = JumpStatusPublisher()
        let state = SimulationState()
        publisher.noteOrder(.insideJumpRadius)
        let firstPublished = publisher.next(state: state, galaxy: galaxy, timestamp: 10)
        let first = try #require(firstPublished)
        #expect(lines(first).last == "Too close to the star to jump. Fly farther out.")
        publisher.noteOrder(.insideJumpRadius)
        let secondPublished = publisher.next(state: state, galaxy: galaxy, timestamp: 12)
        let second = try #require(secondPublished)
        #expect(second.rejectionCount == first.rejectionCount + 1)
        let repeated3 = publisher.next(state: state, galaxy: galaxy, timestamp: 16.9)
        #expect(repeated3 == nil)
        let clearedPublished = publisher.next(state: state, galaxy: galaxy, timestamp: 17)
        let cleared = try #require(clearedPublished)
        #expect(cleared.rejection == nil)

        publisher.noteOrder(.docked)
        _ = publisher.next(state: state, galaxy: galaxy, timestamp: 18)
        publisher.noteOrder(nil)
        let accepted = publisher.next(state: state, galaxy: galaxy, timestamp: 18.1)
        #expect(accepted != nil && accepted?.rejection == nil)
    }

    @Test(arguments: [
        JumpRejection.notNeighbour, .docked, .insideJumpRadius, .alreadyJumping, .laneUnknown, .laneStoryHidden,
        .destinationUnknown, .destinationStoryHidden, .insufficientFuel, .alreadyHome, .enoughFuelToReachHome,
        .noRoutePlotted,
    ])
    func everyRefusalHasWording(rejection: JumpRejection) {
        #expect(!UserFacingText.jumpRejection(rejection).hasPrefix("jump."))
    }

    @Test func dockedWording() {
        #expect(UserFacingText.dockedRefuel == "Refuel")
        #expect(UserFacingText.dockedRefuelAccessibilityLabel == "Refuel, fill the jump fuel tank")
    }

    @Test @MainActor func theModelKeepsTheNewestStatus() {
        let model = ScreenModel()
        let new = JumpStatus(fuel: 1, capacity: 2), old = JumpStatus(fuel: 2, capacity: 2)
        model.apply(jumpStatus: new, sequence: 2)
        model.apply(jumpStatus: old, sequence: 1)
        #expect(model.jumpStatus == new)
    }

    @Test func debugArgument() {
        #expect(DebugJumpFuelOption(arguments: ["--debug-jump-fuel=30"]).amount == 30)
        #expect(DebugJumpFuelOption(arguments: ["--debug-jump-fuel=-1"]).amount == nil)
        #expect(DebugJumpFuelOption(arguments: ["--debug-jump-fuel=x"]).amount == nil)
    }
}
