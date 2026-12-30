// SaveStore.swift — the two save slots on disk (032, SKY-57): atomic writes, and a rejected file
// renamed aside so it is never lost.

import Foundation
import os
import SwiftSkySimulation

struct SaveStore: Sendable {
    enum Slot: String, CaseIterable, Sendable {
        case resume, checkpoint

        var fileName: String { "\(rawValue).json" }
    }

    enum Outcome: Equatable {
        case loaded(SimulationState)
        /// `savingEnabled` is false when a file could not be renamed aside (032 FR-015).
        case newGame(savingEnabled: Bool)
    }

    /// Every build logs save failures. Reasons only, never file contents.
    static let log = Logger(subsystem: "com.swiftsky.app", category: "save")

    let directory: URL

    init(directory: URL) {
        self.directory = directory
    }

    /// The launch read (032 FR-014, FR-015).
    func load(galaxy: GalaxyMap, commodities: CommodityList) -> Outcome {
        switch read(.resume, galaxy: galaxy, commodities: commodities) {
        case .good(let state):
            return .loaded(state)
        case .rejected(let reason):
            logRejection(of: .resume, reason: reason)
            // Both, even when the first fails.
            let resumeMoved = moveAside(.resume)
            let checkpointMoved = moveAside(.checkpoint) != .failed
            return .newGame(savingEnabled: resumeMoved != .failed && checkpointMoved)
        case .absent:
            // A checkpoint without a resume save belongs to an earlier game.
            let checkpoint = moveAside(.checkpoint)
            if checkpoint == .moved {
                logRejection(of: .checkpoint, reason: "no resume save")
            }
            return .newGame(savingEnabled: checkpoint != .failed)
        }
    }

    /// The last docked state, or `nil` when there is none; a rejected file is renamed aside.
    func readCheckpoint(galaxy: GalaxyMap, commodities: CommodityList) -> SimulationState? {
        switch read(.checkpoint, galaxy: galaxy, commodities: commodities) {
        case .good(let state):
            return state
        case .rejected(let reason):
            logRejection(of: .checkpoint, reason: reason)
            _ = moveAside(.checkpoint)
            return nil
        case .absent:
            return nil
        }
    }

    /// Replaces the slot atomically, so a failure leaves the previous file whole (032 FR-016).
    func write(_ data: Data, to slot: Slot) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try data.write(to: url(of: slot), options: .atomic)
    }

    /// Removes both slots; files set aside stay.
    func reset() throws {
        for slot in Slot.allCases {
            do {
                try FileManager.default.removeItem(at: url(of: slot))
            } catch CocoaError.fileNoSuchFile {
                continue
            } catch {
                Self.log.error(
                    "reset of \(slot.fileName, privacy: .public) failed: \(Self.code(of: error), privacy: .public)"
                )
                throw error
            }
        }
    }

    /// An error's domain and code: nothing from the file or its path.
    static func code(of error: any Error) -> String {
        let error = error as NSError
        return "\(error.domain) \(error.code)"
    }

    private enum Reading {
        case absent
        case good(SimulationState)
        case rejected(reason: String)
    }

    private enum Move {
        case moved, nothingThere, failed
    }

    private func url(of slot: Slot) -> URL {
        directory.appendingPathComponent(slot.fileName)
    }

    private func read(_ slot: Slot, galaxy: GalaxyMap, commodities: CommodityList) -> Reading {
        let data: Data
        do {
            data = try Data(contentsOf: url(of: slot))
        } catch CocoaError.fileReadNoSuchFile {
            return .absent
        } catch {
            return .rejected(reason: "unreadable, \(Self.code(of: error))")
        }
        do {
            return .good(try SavedGame.decode(data).state(galaxy: galaxy, commodities: commodities))
        } catch {
            // The decoder's text and an unknown id come from the file, so neither is logged.
            switch error {
            case .malformed: return .rejected(reason: "malformed")
            case .newerVersion(let version): return .rejected(reason: "newer version \(version)")
            case .unknownID: return .rejected(reason: "unknown id")
            case .invalidValue(let key): return .rejected(reason: "invalid value of \(key)")
            }
        }
    }

    /// Renames a slot to `<slot>-rejected-N.json`, the first free N. A move never overwrites.
    private func moveAside(_ slot: Slot) -> Move {
        var number = 1
        while true {
            let aside = directory.appendingPathComponent("\(slot.rawValue)-rejected-\(number).json")
            do {
                try FileManager.default.moveItem(at: url(of: slot), to: aside)
                return .moved
            } catch CocoaError.fileWriteFileExists {
                number += 1
            } catch CocoaError.fileNoSuchFile {
                return .nothingThere
            } catch {
                Self.log.error(
                    "cannot set aside \(slot.fileName, privacy: .public): \(Self.code(of: error), privacy: .public)"
                )
                return .failed
            }
        }
    }

    private func logRejection(of slot: Slot, reason: String) {
        Self.log.error("rejected \(slot.fileName, privacy: .public): \(reason, privacy: .public)")
    }
}
