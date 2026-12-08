//
//  DaemonCleanup.swift
//  Hangar
//

import os
import HangarRelay

/// Takes away the copies of Hangar Agent that are no longer of use, once at every
/// launch of the app, in the background: every copy but the one of the agent in this
/// app, whose daemon holds no session, or that no daemon is there for.
///
/// ```
/// Agents/<old build>/ ── changed in the last minute? ──► kept: another app may be installing it
///                     ── sessions? ──► some, or cannot say ──► kept
///                                 └──► none ──► bootout ──► nothing runs from it? ──► removed
///                                 └──► no daemon, loaded ──► nothing runs from it, after a while? ──► bootout, removed
///                                 └──► no daemon, a newer copy keeps the catalog ──► bootout ──► nothing runs from it? ──► removed
///             ── keeps the catalog, or the link leads to it? ──► kept, whatever it holds
/// ```
///
/// Before that, the stable link (`StableLink`) is pointed at the copy that keeps the
/// catalog, as the agent's socket says, and when none says, at this app's copy if the
/// link leads nowhere.
///
/// A copy is never removed while a process runs from it: Local Network lets a process
/// through only while its program is on disk where it started. One that is kept is
/// looked at again at the next launch. Before the copies, the launch agent of the
/// daemon Hangar had before Hangar Agent is booted out, and the folders of copies that
/// were cut short are removed.
final class DaemonCleanup: DaemonCleaning {
    let logger = Logger(subsystem: "com.secfolder.Hangar", category: "Daemon")

    let jobs: any DaemonJobManaging

    /// The agent that keeps the catalog, whose copy is never cleaned.
    private let agent: any AgentAsking

    /// The build of the agent in this app, whose copy stays.
    let current: ProgramBuild?

    /// The daemon that listens on a socket, as it is asked.
    private let daemon: (String) -> any SessionDaemonAsking

    /// How long a copy whose launch agent is loaded, with no daemon and nothing
    /// running from it, is given before it is taken away: longer than the system
    /// holds back a daemon it starts again.
    private let grace: Duration

    /// - Parameter grace: How long a launch agent with no daemon is given. A test
    ///   gives it none.
    init(jobs: any DaemonJobManaging, agent: any AgentAsking, current: ProgramBuild?, grace: Duration = .seconds(15), daemon: @escaping (String) -> any SessionDaemonAsking) {
        self.jobs = jobs
        self.agent = agent
        self.current = current
        self.grace = grace
        self.daemon = daemon
    }

    func start() {
        Task {
            await run()
        }
    }

    /// Looks at every old copy, and takes away what is no longer of use.
    func run() async {
        await jobs.bootOutRetiredDaemon()
        jobs.removeUnfinishedCopies()

        let keeper = try? await agent.hello()

        keepLink(keeper: keeper)

        let linked = jobs.linkedCopy()

        for place in jobs.copies() where place.agent != current {
            guard place.agent != linked else {
                logger.notice("An older Hangar Agent is kept while the link leads to it: \(place.label, privacy: .public)")

                continue
            }

            guard !jobs.isFresh(place) else {
                logger.notice("An older Hangar Agent changed a moment ago, and is kept: \(place.label, privacy: .public)")

                continue
            }

            await clean(place, standing: standing(of: place, keeper: keeper))
        }
    }

    /// Where a copy stands against the copy that keeps the catalog, as the agent's
    /// socket says.
    private func standing(of place: DaemonPlace, keeper: DaemonHello?) -> Standing {
        guard let keeper, let build = keeper.build else {
            return .other
        }

        guard build != place.agent.text else {
            return .keeper
        }

        guard let theirs = keeper.order, let own = jobs.order(of: place), theirs > own else {
            return .other
        }

        return .retired
    }

    private func clean(_ place: DaemonPlace, standing: Standing) async {
        let holding = await holding(of: place)
        let isLoaded = await jobs.isLoaded(place)

        switch Self.verdict(holding, isLoaded: isLoaded, standing: standing) {
        case .keep:
            logger.notice("An older Hangar Agent is kept: \(place.label, privacy: .public), \(String(describing: holding), privacy: .public), \(String(describing: standing), privacy: .public)")

        case .bootOutAndRemove:
            await bootOutAndRemove(place, isLoaded: isLoaded)

        case .bootOutAndRemoveUnlessItRuns:
            guard await staysIdle(place) else {
                logger.notice("An older Hangar Agent with no daemon is kept while something runs from it: \(place.label, privacy: .public)")

                return
            }

            await bootOutAndRemove(place, isLoaded: true)

        case .remove:
            remove(place)
        }
    }

    /// What a copy's daemon says it holds.
    private func holding(of place: DaemonPlace) async -> Holding {
        do throws(DaemonAskError) {
            return Self.holding(.success(try await daemon(place.socket).sessions()))
        } catch {
            return Self.holding(.failure(error))
        }
    }

    /// Whether nothing runs from a copy whose launch agent has no daemon, and no
    /// daemon answers, now and after the grace.
    private func staysIdle(_ place: DaemonPlace) async -> Bool {
        guard !jobs.isRunning(from: place) else {
            return false
        }

        try? await Task.sleep(for: grace)

        return await holding(of: place) == .noDaemon && !jobs.isRunning(from: place)
    }

    /// Boots a copy's launch agent out, if the system has it, and removes the copy
    /// unless a process runs from it. One that could not be booted out is kept.
    private func bootOutAndRemove(_ place: DaemonPlace, isLoaded: Bool) async {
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
