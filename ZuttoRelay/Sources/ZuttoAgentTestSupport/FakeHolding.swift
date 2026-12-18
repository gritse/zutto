//
//  FakeHolding.swift
//  ZuttoTests
//

import Foundation
@testable import ZuttoAgent
@testable import ZuttoRelay

/// Holders for a keeper in the test's own process that start nothing: each start
/// says what `outcome` says, and what was asked is recorded. A start that fails asks
/// for a look, as the agent's holders do. Starts can be held until a test lets them
/// go, so that a test sees what happens meanwhile.
@MainActor
final class FakeHolding: SessionHolding {
    /// What a start comes to.
    var outcome = SessionStarter.Outcome.started(4321, disclaimed: true)

    /// Whether a start waits until `releaseStarts`.
    var holdsStarts = false

    var whenChanged: (@MainActor () -> Void)?

    var whenHeard: (@MainActor (String, HolderStatusWatch.Heard) -> Void)?

    /// The holders that run, by socket.
    var running: [String: HolderProcess] = [:]

    /// The sockets whose shell ended by itself.
    var endedByThemselves: Set<String> = []

    /// The sockets whose holder runs another copy's program: one ended, or started
    /// by the keeper, is not any more.
    var outdated: Set<String> = []

    /// The shells the starts were handed, in order.
    private(set) var shells: [HolderShell] = []

    /// The sockets a holder was asked for, and the ones whose holder was ended, in
    /// order.
    private(set) var started: [String] = []
    private(set) var ended: [String] = []

    private var waiting: [CheckedContinuation<Void, Never>] = []

    /// How many starts wait.
    var startsWaiting: Int {
        waiting.count
    }

    func start(socket: String, shell: HolderShell) async -> SessionStarter.Outcome {
        started.append(socket)
        shells.append(shell)

        if holdsStarts {
            await withCheckedContinuation { waiting.append($0) }
        }

        if outcome.pid == nil {
            whenChanged?()
        } else {
            outdated.remove(socket)
        }

        return outcome
    }

    func end(socket: String) {
        ended.append(socket)
    }

    /// The limits `endAll` was given, one for each.
    private(set) var endAllLimits: [Duration] = []

    /// Whether `endAll` says what runs could not be told.
    var cannotTellWhatRuns = false

    /// What happens while `endAll` ends the holders, before it returns.
    var whileEndingAll: (@MainActor () async -> Void)?

    func endAll(_ sockets: [String], within limit: Duration) async -> Bool {
        endAllLimits.append(limit)

        for socket in sockets {
            end(socket: socket)
            running[socket] = nil
            outdated.remove(socket)
        }

        await whileEndingAll?()

        return !cannotTellWhatRuns
    }

    /// Lets every start that waits go on, and holds none from here on.
    func releaseStarts() {
        holdsStarts = false

        for start in waiting {
            start.resume()
        }

        waiting = []
    }

    func holder(at socket: String) -> HolderProcess? {
        running[socket]
    }

    func isOutdated(at socket: String) -> Bool {
        outdated.contains(socket)
    }

    func shellEndedByItself(at socket: String) -> Bool {
        endedByThemselves.contains(socket)
    }

    /// The colors the holders were told, in order.
    private(set) var restyles: [WindowColors] = []

    func restyle(with colors: WindowColors) {
        restyles.append(colors)
    }

    /// What happens while a subscriber's answer waits for the first reports.
    var whileFirstReportsAwaited: (@MainActor () -> Void)?

    func firstReports(within limit: Duration) async {
        whileFirstReportsAwaited?()
    }
}
