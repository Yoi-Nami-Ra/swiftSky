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
        status.lines(jumpKey: keys ? "J" : nil, emergencyKey: keys ? "E" : nil) {
            galaxy.systems[$0].system.name
        }
    }

    @Test func publishesTheFirstStatusAndEveryChange() throws {
        var publisher = JumpStatusPublisher()
        var state = SimulationState()
        let firstPublished = publisher.next(state: state, galaxy: galaxy, timestamp: 0)
        let first = try #require(firstPublished)
        let vesper = galaxy.systems[1].system.name
        #expect(lines(first) == ["Jump fuel: 120 / 120", "Next jump: \(vesper), 26 fuel (press J)"])
        #expect(lines(first, keys: false).last == "Next jump: \(vesper), 26 fuel")
        let repeated1 = publisher.next(state: state, galaxy: galaxy, timestamp: 1)
        #expect(repeated1 == nil)

        state.playerShip.fuel.amount = 20
        let lowPublished = publisher.next(state: state, galaxy: galaxy, timestamp: 2)
        let low = try #require(lowPublished)
        #expect(lines(low) == [
            "Jump fuel: 20 / 120", "Next jump: \(vesper), 26 fuel, not enough in the tank",
        ])

        state.currentSystemIndex = 1
        let awayPublished = publisher.next(state: state, galaxy: galaxy, timestamp: 3)
        let away = try #require(awayPublished)
        let haven = galaxy.systems[0].system.name
        #expect(lines(away).last == "Emergency jump to \(haven): 250 credits (press E)")
        let repeated2 = publisher.next(state: state, galaxy: nil, timestamp: 4)
        #expect(repeated2 == nil)
    }

    /// Haven's lanes lead to Vesper and Quill, in that order.
    @Test(arguments: [ChartState.unknown, .storyHidden, .knownUnlicensed, .licensed])
    func theDestinationIsTheFirstChartedNeighbour(chartState: ChartState) {
        let haven = galaxy.systems[0].system.id
        let vesper = galaxy.systems[1].system.id
        let quill = galaxy.systems[2].system.id
        let expected = chartState.isKnown ? 1 : 2

        var hiddenLane = SimulationState()
        hiddenLane.chart.setState(chartState, ofLaneBetween: haven, and: vesper)
        #expect(JumpStatus.destination(for: hiddenLane, galaxy: galaxy) == expected)

        var hiddenSystem = SimulationState()
        hiddenSystem.chart.setState(chartState, ofSystem: vesper)
        #expect(JumpStatus.destination(for: hiddenSystem, galaxy: galaxy) == expected)

        hiddenSystem.chart.setState(.unknown, ofSystem: quill)
        #expect(JumpStatus.destination(for: hiddenSystem, galaxy: galaxy) == (chartState.isKnown ? 1 : nil))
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
