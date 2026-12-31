import Foundation
import Testing

@testable import SwiftSkyPlatform
import SwiftSkySimulation

/// The slots on disk and the writer (032 FR-009, FR-014 to FR-016).
@Suite("Save store")
final class SaveStoreTests {
    private let galaxy: GalaxyMap
    private let commodities: CommodityList
    private let directory: URL
    private let store: SaveStore

    private let corrupt = Data("{ not a save".utf8)
    private let unknownID = Data(#"{"version":1,"system":"nowhere","ship":{"position":{"x":0,"y":0}}}"#.utf8)
    private let newer = Data(#"{"version":2}"#.utf8)

    init() throws {
        galaxy = try GalaxyMap.load()
        commodities = try CommodityList.load()
        // Not created here: the first write creates it.
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("swiftsky-save-\(UUID().uuidString)")
        store = SaveStore(directory: directory)
    }

    deinit {
        try? setPermissions(0o700, of: directory)
        try? FileManager.default.removeItem(at: directory)
    }

    private func state(credits: Int) throws -> SimulationState {
        let json = #"{"version":1,"system":"haven","randomSeed":9,"credits":\#(credits),"ship":{"position":{"x":1,"y":2}}}"#
        return try SavedGame.decode(Data(json.utf8)).state(galaxy: galaxy, commodities: commodities)
    }

    private func encoded(credits: Int) throws -> Data {
        try SavedGame(state(credits: credits), galaxy: galaxy, commodities: commodities).encoded()
    }

    private func load() -> SaveStore.Outcome {
        store.load(galaxy: galaxy, commodities: commodities)
    }

    private func checkpoint() -> SimulationState? {
        store.readCheckpoint(galaxy: galaxy, commodities: commodities)
    }

    private func files() throws -> Set<String> {
        Set(try FileManager.default.contentsOfDirectory(atPath: directory.path))
    }

    private func contents(_ name: String) throws -> Data {
        try Data(contentsOf: directory.appendingPathComponent(name))
    }

    private func setPermissions(_ mode: Int, of url: URL) throws {
        try FileManager.default.setAttributes([.posixPermissions: mode], ofItemAtPath: url.path)
    }

    @Test func emptyStoreIsANewGame() {
        #expect(load() == .newGame(savingEnabled: true))
        #expect(checkpoint() == nil)
    }

    @Test func bothSlotsReadBack() throws {
        try store.write(encoded(credits: 5), to: .resume)
        try store.write(encoded(credits: 7), to: .checkpoint)
        #expect(try load() == .loaded(state(credits: 5)))
        #expect(try checkpoint() == state(credits: 7))
        #expect(try files() == ["resume.json", "checkpoint.json"])
    }

    @Test(arguments: [0, 1, 2])
    func rejectedResumeSetsBothAside(kind: Int) throws {
        let bad = [corrupt, unknownID, newer][kind]
        try store.write(bad, to: .resume)
        try store.write(encoded(credits: 7), to: .checkpoint)
        #expect(load() == .newGame(savingEnabled: true))
        #expect(try files() == ["resume-rejected-1.json", "checkpoint-rejected-1.json"])
        #expect(try contents("resume-rejected-1.json") == bad)
        #expect(try contents("checkpoint-rejected-1.json") == encoded(credits: 7))
    }

    @Test func nothingSetAsideIsOverwritten() throws {
        try store.write(corrupt, to: .resume)
        _ = load()
        try store.write(newer, to: .resume)
        _ = load()
        #expect(try contents("resume-rejected-1.json") == corrupt)
        #expect(try contents("resume-rejected-2.json") == newer)
    }

    @Test func orphanCheckpointIsSetAside() throws {
        try store.write(encoded(credits: 7), to: .checkpoint)
        #expect(load() == .newGame(savingEnabled: true))
        #expect(try files() == ["checkpoint-rejected-1.json"])
    }

    @Test func unreadableResumeIsRejected() throws {
        try store.write(encoded(credits: 5), to: .resume)
        try setPermissions(0o000, of: directory.appendingPathComponent("resume.json"))
        defer { try? setPermissions(0o600, of: directory.appendingPathComponent("resume-rejected-1.json")) }
        #expect(load() == .newGame(savingEnabled: true))
        #expect(try files() == ["resume-rejected-1.json"])
    }

    @Test(arguments: [SaveStore.Slot.resume, .checkpoint])
    func renameFailureTurnsSavingOff(slot: SaveStore.Slot) throws {
        try store.write(corrupt, to: slot)
        try setPermissions(0o500, of: directory)
        defer { try? setPermissions(0o700, of: directory) }
        #expect(load() == .newGame(savingEnabled: false))
        #expect(try contents(slot.fileName) == corrupt)
    }

    @Test func badCheckpointIsSetAsideOnRead() throws {
        try store.write(encoded(credits: 5), to: .resume)
        try store.write(corrupt, to: .checkpoint)
        #expect(checkpoint() == nil)
        #expect(try files() == ["resume.json", "checkpoint-rejected-1.json"])
    }

    @Test func failedWriteKeepsTheOldFile() throws {
        try store.write(encoded(credits: 5), to: .resume)
        try setPermissions(0o500, of: directory)
        defer { try? setPermissions(0o700, of: directory) }
        #expect(throws: (any Error).self) { try store.write(encoded(credits: 6), to: .resume) }
        #expect(try contents("resume.json") == encoded(credits: 5))
    }

    @Test func resetRemovesBothSlotsOnly() throws {
        try store.write(corrupt, to: .resume)
        _ = load()
        try store.write(encoded(credits: 5), to: .resume)
        try store.write(encoded(credits: 7), to: .checkpoint)
        try store.reset()
        #expect(try files() == ["resume-rejected-1.json"])
        try store.reset()
    }

    @Test func writerKeepsTheLastState() throws {
        let writer = SaveWriter(store: store, galaxy: galaxy, commodities: commodities)
        for credits in 1...20 {
            try writer.write(state(credits: credits), to: .resume)
        }
        #expect(writer.waitUntilDone(by: .now() + 10))
        #expect(try load() == .loaded(state(credits: 20)))
    }

    @Test func writerWaitIsBounded() throws {
        let queue = DispatchQueue(label: "held")
        let writer = SaveWriter(store: store, galaxy: galaxy, commodities: commodities, queue: queue)
        queue.suspend()
        try writer.write(state(credits: 5), to: .resume)
        #expect(!writer.waitUntilDone(by: .now() + 0.05))
        queue.resume()
        #expect(writer.waitUntilDone(by: .now() + 10))
    }

    @Test("A destroyed ship is never saved over the checkpoint or the resume save")
    func writerRefusesDestroyedShip() throws {
        let writer = SaveWriter(store: store, galaxy: galaxy, commodities: commodities)
        writer.write(try state(credits: 777), to: .checkpoint)
        writer.write(try state(credits: 777), to: .resume)
        #expect(writer.waitUntilDone(by: .now() + 10))

        var destroyed = try state(credits: 5)
        destroyed.damage(10_000)
        #expect(destroyed.playerShip.health.isDestroyed)
        writer.write(destroyed, to: .checkpoint)
        writer.write(destroyed, to: .resume)
        #expect(writer.waitUntilDone(by: .now() + 10))

        #expect(checkpoint()?.credits == 777)
        #expect(try load() == .loaded(state(credits: 777)))
    }

    @Test("Reading the checkpoint waits for a queued checkpoint write")
    func readCheckpointDrainsTheQueue() throws {
        let queue = DispatchQueue(label: "held")
        let writer = SaveWriter(store: store, galaxy: galaxy, commodities: commodities, queue: queue)
        queue.suspend()
        writer.write(try state(credits: 777), to: .checkpoint)
        // The read cannot pass the queued write: while the queue is held it
        // does not return at all, let alone with an older checkpoint.
        nonisolated(unsafe) var readCheckpoint: SimulationState?
        let read = DispatchSemaphore(value: 0)
        DispatchQueue.global().async {
            readCheckpoint = writer.readCheckpoint()
            read.signal()
        }
        #expect(read.wait(timeout: .now() + 0.1) == .timedOut)
        queue.resume()
        #expect(read.wait(timeout: .now() + 10) == .success)
        #expect(readCheckpoint?.credits == 777)
    }

    @Test("Destruction restores the checkpoint whole and writes it to resume")
    func restoreAfterDestruction() throws {
        let writer = SaveWriter(store: store, galaxy: galaxy, commodities: commodities)
        writer.write(try state(credits: 777), to: .checkpoint)
        writer.write(try state(credits: 777), to: .resume)
        #expect(writer.waitUntilDone(by: .now() + 10))

        // A living player restores nothing.
        #expect(try writer.restoreAfterDestruction(state(credits: 5)) == nil)

        var destroyed = try state(credits: 5)
        destroyed.damage(10_000)
        destroyed = Simulation.advance(destroyed, ticks: 1)
        #expect(destroyed.playerDestroyed)
        let restored = try #require(writer.restoreAfterDestruction(destroyed))
        #expect(try restored == state(credits: 777))
        #expect(!restored.playerDestroyed)
        #expect(writer.waitUntilDone(by: .now() + 10))
        // A relaunch loads the restored state, and the checkpoint is intact.
        #expect(try load() == .loaded(state(credits: 777)))
        #expect(checkpoint()?.credits == 777)
    }

    @Test("Destruction with no checkpoint starts a new game")
    func restoreWithoutCheckpoint() throws {
        let writer = SaveWriter(store: store, galaxy: galaxy, commodities: commodities)
        var destroyed = try state(credits: 5)
        destroyed.damage(10_000)
        destroyed = Simulation.advance(destroyed, ticks: 1)
        let restored = try #require(writer.restoreAfterDestruction(destroyed))
        #expect(!restored.playerDestroyed)
        #expect(!restored.playerShip.health.isDestroyed)
        #expect(restored.credits == 1_000)
        #expect(writer.waitUntilDone(by: .now() + 10))
        guard case .loaded(let relaunched) = load() else {
            Issue.record("the new game was not written to the resume slot")
            return
        }
        #expect(relaunched.credits == 1_000)
        #expect(!relaunched.playerDestroyed)
    }

    @Test func writerGoesOnAfterAFailedWrite() throws {
        try store.write(encoded(credits: 5), to: .resume)
        let writer = SaveWriter(store: store, galaxy: galaxy, commodities: commodities)
        try setPermissions(0o500, of: directory)
        try writer.write(state(credits: 6), to: .resume)
        #expect(writer.waitUntilDone(by: .now() + 10))
        try setPermissions(0o700, of: directory)
        try writer.write(state(credits: 7), to: .resume)
        #expect(writer.waitUntilDone(by: .now() + 10))
        #expect(try load() == .loaded(state(credits: 7)))
    }
}
