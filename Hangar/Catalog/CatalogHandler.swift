//
//  CatalogHandler.swift
//  Hangar
//

import Foundation
import HangarRelay

/// Carries out the side effects of mirroring one machine's catalog: it keeps one
/// connection to the agent (`AgentConnecting`), sends what the window asks, and
/// reports what the agent tells and answers as actions, through one closure. Each
/// machine has one: this Mac's, and one for each Mac in the list.
///
/// The connection outlives one agent. When it ends, because the agent hands the
/// catalog over to a newer one (`retiring`, or the end of the connection without it,
/// which is taken the same way) or for any other reason, the handler connects again,
/// a limited number of times with a pause between them, and says `connected`: the
/// window then subscribes again from the revision it has and asks again what was not
/// answered, with the same ids, as the list of what is on its way is the window's. A
/// change the agent refuses as handing over (76) is not reported, so that it stays on
/// that list. A request that goes unanswered for too long ends the connection, which
/// is then made again. When no agent is reached, the handler says so once
/// (`unreachable`), and waits for the window to ask again.
///
/// Another Mac's agent, reached through `ssh`, is tried once, and connected to again
/// by itself only after it handed over (`retiring`, or its link's 76), once in a row:
/// any other end of the connection is said at once, with why, and the person asks
/// for the next try (`Times.reconnects`).
final class CatalogHandler {
    /// How long and how often the handler tries.
    nonisolated struct Times: Equatable, Sendable {
        /// The pause between two tries to connect.
        var pause = Duration.milliseconds(500)

        /// How many tries in a row may fail before the agent counts as not reached:
        /// enough to ride out a hand-over, which takes the socket away for a while.
        var tries = 30

        /// How long a tab waits before it attaches again to a holder that did not
        /// listen yet.
        var reattach = Duration.milliseconds(250)

        /// How long a request may go unanswered before the connection is given up:
        /// longer than a holder takes to start, which a `create` waits for.
        var answer = Duration.seconds(30)

        /// When a connection that ended is made again by itself.
        var reconnects = Reconnecting.always

        /// What another Mac's agent is tried with: once, and again by itself only
        /// after a hand-over.
        static let remoteMac = Times(tries: 1, reconnects: .afterHandOver)
    }

    /// When a connection that ended is made again by itself.
    nonisolated enum Reconnecting: Equatable, Sendable {
        /// Whatever ended it, a limited number of tries in a row: this Mac's agent,
        /// on its socket, which a hand-over takes away for a while.
        case always

        /// Only when the agent ended it as handing over, once in a row: another
        /// Mac's, whose connection lasts as long as `ssh`'s.
        case afterHandOver
    }

    var onAction: (CatalogAction) -> Void = { _ in }

    let agent: any AgentConnecting
    let times: Times
    let machine: CatalogMachine
    private let build: SessionBuild

    /// Why the connection that is followed ended, as its channel said it, or `nil`
    /// while that is not known: what is told when it is not made again.
    var ending: CatalogTrouble?

    /// Whether the agent said it hands the catalog over (`retiring`) on the
    /// connection that is followed.
    var isHandingOver = false

    /// What the ids the window makes start from, the same for every connection.
    private let seed = UUID()

    /// When each request on its way was sent, by its id: what tells a connection that
    /// answers nothing any more.
    var sentAt: [Int: ContinuousClock.Instant] = [:]

    /// The task that keeps the connection, while there is one.
    private var keeping: Task<Void, Never>?

    /// How many times the window asked to connect: which task keeps the connection.
    private var connection = 0

    init(agent: any AgentConnecting, build: SessionBuild, times: Times = Times(), machine: CatalogMachine = .thisMac) {
        self.agent = agent
        self.build = build
        self.times = times
        self.machine = machine
    }

    /// Whether the handler is trying to reach the agent or is connected to it.
    var isConnecting: Bool {
        keeping != nil
    }

    func execute(_ effect: CatalogEffect) {
        switch effect {
        case .connect:
            guard keeping == nil else {
                return
            }

            connection += 1

            let mine = connection

            keeping = Task {
                await keepConnected()

                // One stopped meanwhile leaves a later one alone.
                if connection == mine {
                    keeping = nil
                }
            }

        case .send(_, let request):
            if let id = request.id {
                sentAt[id] = .now
            }

            agent.send(request)

        case .disconnect:
            stop()
        }
    }

    /// Ends the connection and tries no more, until the window asks again.
    func stop() {
        connection += 1
        keeping?.cancel()
        keeping = nil
        agent.disconnect()
    }

    /// Attaches a tab again a moment from now.
    func reattachLater(_ tab: WorkspaceTab.ID) {
        Task { [times] in
            try? await Task.sleep(for: times.reattach)

            onAction(.reattachDue(tab))
        }
    }

    /// Connects, follows the connection to its end, and connects again, until no
    /// agent is reached for `times.tries` tries in a row, the connection ended in a
    /// way that is not tried again by itself, or the handler is stopped.
    private func keepConnected() async {
        var failed = 0
        var trouble = CatalogTrouble.connectionEnded
        var handedOver = false

        while failed < times.tries {
            if failed > 0 {
                try? await Task.sleep(for: times.pause)
            }

            guard !Task.isCancelled else {
                return
            }

            do throws(CatalogTrouble) {
                let lines = try await agent.connect()

                sentAt = [:]
                ending = nil
                isHandingOver = false
                onAction(.connected(machine, seed: seed, build: build))

                let delivered = await follow(lines)

                failed = delivered ? 1 : failed + 1
                trouble = sentAt.isEmpty ? .connectionEnded : .noReply

                guard times.reconnects == .afterHandOver else {
                    continue
                }

                // Once in a row: the connection after it got lines, or this is the
                // second hand-over in a row, which is said.
                let isHandOver = isHandingOver || ending == .handingOver

                guard isHandOver, !handedOver || delivered else {
                    trouble = isHandOver ? .handingOver : ending ?? trouble

                    break
                }

                handedOver = true
                failed = 0
            } catch {
                failed += 1
                trouble = error
            }
        }

        guard !Task.isCancelled else {
            return
        }

        onAction(.unreachable(machine, trouble))
    }
}