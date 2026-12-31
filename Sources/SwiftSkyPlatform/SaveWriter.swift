// SaveWriter.swift — encodes and writes saves off the caller's thread, in order (032 FR-012,
// FR-013).

import Foundation
import SwiftSkySimulation

final class SaveWriter: Sendable {
    private let store: SaveStore
    private let galaxy: GalaxyMap
    private let commodities: CommodityList
    private let queue: DispatchQueue
    private let group = DispatchGroup()

    /// `queue` must be serial; tests pass their own to hold it.
    init(
        store: SaveStore,
        galaxy: GalaxyMap,
        commodities: CommodityList,
        queue: DispatchQueue = DispatchQueue(label: "com.swiftsky.app.save", qos: .userInitiated)
    ) {
        self.store = store
        self.galaxy = galaxy
        self.commodities = commodities
        self.queue = queue
    }

    /// The last docked checkpoint, read synchronously: the player's
    /// destruction restores it (SKY-64), which happens once, on the loop
    /// thread, outside the counted stretch. The writer queue is drained
    /// first, so a checkpoint write queued just before the destruction —
    /// docking notes one the same frame the ship dies — is on disk before
    /// the read, and the restore cannot return to the previous checkpoint
    /// and overwrite the resume slot with it. Never call this on the writer
    /// queue itself.
    func readCheckpoint() -> SimulationState? {
        queue.sync {}
        return store.readCheckpoint(galaxy: galaxy, commodities: commodities)
    }

    /// The state the game continues with after the player's destruction
    /// (SKY-64): the whole docked checkpoint, written to the resume slot so a
    /// relaunch loads it too, or a new game when there is no checkpoint to
    /// return to. `nil` while the player lives, changing nothing.
    func restoreAfterDestruction(_ state: SimulationState) -> SimulationState? {
        guard state.playerDestroyed else { return nil }
        var restored = state
        if let checkpoint = readCheckpoint() {
            restored.restoreCheckpoint(checkpoint)
        } else {
            restored = SimulationState(seed: .random(in: .min ... .max))
        }
        write(restored, to: .resume)
        return restored
    }

    func write(_ state: SimulationState, to slot: SaveStore.Slot) {
        // A destroyed ship is never saved over either slot (SKY-64): the
        // checkpoint it returns to, and the resume save a relaunch would
        // load, both keep the last living state.
        guard !state.playerShip.health.isDestroyed else { return }
        queue.async(group: group) { [store, galaxy, commodities] in
            do {
                let saved = try SavedGame(state, galaxy: galaxy, commodities: commodities)
                try store.write(saved.encoded(), to: slot)
            } catch {
                SaveStore.log.error(
                    "write of \(slot.fileName, privacy: .public) failed: \(SaveStore.code(of: error), privacy: .public)"
                )
            }
        }
    }

    /// Whether every write so far finished by `deadline`.
    func waitUntilDone(by deadline: DispatchTime) -> Bool {
        group.wait(timeout: deadline) == .success
    }
}
