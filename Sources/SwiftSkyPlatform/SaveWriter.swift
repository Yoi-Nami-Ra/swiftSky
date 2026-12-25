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

    func write(_ state: SimulationState, to slot: SaveStore.Slot) {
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

    /// Whether every write so far finished within `seconds`.
    func waitUntilDone(seconds: Double) -> Bool {
        group.wait(timeout: .now() + seconds) == .success
    }
}
