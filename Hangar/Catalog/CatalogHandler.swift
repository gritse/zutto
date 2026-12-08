//
//  CatalogHandler.swift
//  Hangar
//

import Foundation
import HangarRelay

/// Carries out the side effects of mirroring this Mac's catalog: it keeps one
/// connection to the agent (`AgentConnecting`), sends what the window asks, and
/// reports what the agent tells and answers as actions, through one closure.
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
    }

    var onAction: (CatalogAction) -> Void = { _ in }

    let agent: any AgentConnecting
    let times: Times
    private let build: SessionBuild

    /// What the ids the window makes start from, the same for every connection.
    private let seed = UUID()

    /// When each request on its way was sent, by its id: what tells a connection that
    /// answers nothing any more.
    var sentAt: [Int: ContinuousClock.Instant] = [:]

    /// The task that keeps the connection, while there is one.
    private var keeping: Task<Void, Never>?

    /// How many times the window asked to connect: which task keeps the connection.
    private var connection = 0

    init(agent: any AgentConnecting, build: SessionBuild, times: Times = Times()) {
        self.agent = agent
        self.build = build
        self.times = times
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
    /// agent is reached for `times.tries` tries in a row, or the handler is stopped.
    private func keepConnected() async {
        var failed = 0
        var trouble = CatalogTrouble.connectionEnded

        while failed < times.tries {
            if failed > 0 {
                try? await Task.sleep(for: times.pause)
            }

            guard !Task.isCancelled else {
                return
            }

            do throws(DaemonAskError) {
                let lines = try await agent.connect()

                sentAt = [:]
                onAction(.connected(.thisMac, seed: seed, build: build))

                let delivered = await follow(lines)

                failed = delivered ? 1 : failed + 1
                trouble = sentAt.isEmpty ? .connectionEnded : .noReply
            } catch {
                failed += 1
                trouble = CatalogTrouble(error)
            }
        }

        guard !Task.isCancelled else {
            return
        }

        onAction(.unreachable(.thisMac, trouble))
    }
}
