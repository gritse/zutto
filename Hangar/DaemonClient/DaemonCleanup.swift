//
//  DaemonCleanup.swift
//  Hangar
//

import os
import HangarRelay

/// Takes away the copies of Hangar Agent that are no longer of use, at every launch of
/// the app: every copy but the one of the agent in this app, whose daemon holds no
/// session, or that no daemon is there for.
///
/// ```
/// Agents/<old build>/ ── sessions? ──► some, or cannot say ──► kept
///                                 └──► none ──► bootout ──► nothing runs from it? ──► removed
/// ```
///
/// A copy is never removed while a process runs from it: Local Network lets a process
/// through only while its program is on disk where it started. One that is kept is
/// looked at again at the next launch.
final class DaemonCleanup {
    private let logger = Logger(subsystem: "com.secfolder.Hangar", category: "Daemon")

    private let jobs: any DaemonJobManaging

    /// The build of the agent in this app, whose copy stays.
    private let current: ProgramBuild?

    /// The daemon that listens on a socket, as it is asked.
    private let daemon: (String) -> any SessionDaemonAsking

    init(jobs: any DaemonJobManaging, current: ProgramBuild?, daemon: @escaping (String) -> any SessionDaemonAsking) {
        self.jobs = jobs
        self.current = current
        self.daemon = daemon
    }

    /// Looks at every old copy, and takes away what is no longer of use.
    func run() async {
        for place in jobs.copies() where place.agent != current {
            await clean(place)
        }
    }

    private func clean(_ place: DaemonPlace) async {
        let holding: Holding

        do throws(DaemonAskError) {
            holding = Self.holding(.success(try await daemon(place.socket).sessions()))
        } catch {
            holding = Self.holding(.failure(error))
        }

        let isLoaded = await jobs.isLoaded(place)

        switch Self.verdict(holding, isLoaded: isLoaded) {
        case .keep:
            logger.notice("An older Hangar Agent is kept: \(place.label, privacy: .public), \(String(describing: holding), privacy: .public)")

        case .bootOutAndRemove:
            if isLoaded {
                do throws(DaemonJobError) {
                    try await jobs.bootout(place)
                } catch {
                    logger.error("An older Hangar Agent could not be booted out: \(error.message, privacy: .public)")

                    return
                }
            }

            remove(place)

        case .remove:
            remove(place)
        }
    }

    /// Removes a copy, unless a process runs from it.
    private func remove(_ place: DaemonPlace) {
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
