//
//  DaemonCleanup+Removing.swift
//  Hangar
//

import os
import HangarRelay

// What the clean-up asks of a copy's daemon, and how it boots a copy out and removes
// it: never while a process runs from it.

extension DaemonCleanup {
    /// What a copy's daemon says it holds.
    func holding(of place: DaemonPlace) async -> Holding {
        do throws(DaemonAskError) {
            return Self.holding(.success(try await daemon(place.socket).sessions()))
        } catch {
            return Self.holding(.failure(error))
        }
    }

    /// Whether nothing runs from a copy whose launch agent has no daemon, and no
    /// daemon answers, now and after the grace.
    func staysIdle(_ place: DaemonPlace) async -> Bool {
        guard !jobs.isRunning(from: place) else {
            return false
        }

        try? await Task.sleep(for: grace)

        return await holding(of: place) == .noDaemon && !jobs.isRunning(from: place)
    }

    /// Boots a copy's launch agent out, if the system has it, and removes the copy
    /// unless a process runs from it. One that could not be booted out is kept.
    func bootOutAndRemove(_ place: DaemonPlace, isLoaded: Bool) async {
        if isLoaded {
            do throws(DaemonJobError) {
                try await jobs.bootout(place)
            } catch {
                logger.error("An older Hangar Agent could not be booted out, and is kept: \(error.message, privacy: .public)")

                return
            }
        }

        remove(place)
    }

    /// Removes a copy, unless a process runs from it.
    func remove(_ place: DaemonPlace) {
        guard !jobs.isRunning(from: place) else {
            logger.notice("An older Hangar Agent is kept while a process runs from it: \(place.folder, privacy: .public)")

            return
        }

        do throws(DaemonJobError) {
            try jobs.remove(place)

            logger.notice("An older Hangar Agent was removed: \(place.label, privacy: .public)")
        } catch {
            logger.error("An older Hangar Agent: \(error.message, privacy: .public)")
        }
    }
}
