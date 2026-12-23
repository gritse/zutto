//
//  CatalogHandler.swift
//  Zutto
//

import Foundation
import os
import ZuttoRelay

/// Carries out the side effects of mirroring one machine's catalog: it keeps one
/// connection to the agent (`AgentConnecting`), sends what the window asks, and
/// reports what the agent tells and answers as actions, through one closure. Each
/// machine has one: this Mac's, and one for each Mac in the list.
///
/// This Mac's connection outlives one agent. When it ends, because the agent hands the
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
/// Another Mac's agent, reached through `ssh`, is connected to once: the end of the
/// connection, or why none was made, is said at once (`unreachable`), and the window
/// decides whether and when to try again (`CatalogRetry`, `CatalogRetrying`). While it
/// is connected, a `ping` goes out when it was quiet for a while, and a `ping` left
/// unanswered gives the connection up (`Times.heartbeat`): a network that went says
/// nothing by itself.
final class CatalogHandler {
    var onAction: (CatalogAction) -> Void = { _ in }

    let logger = Logger(subsystem: "com.secfolder.Zutto", category: "Catalog")

    let agent: any AgentConnecting
    let times: Times

    /// What the handler's waits and its sense of time go by.
    let timing: any RetryTiming
    let machine: CatalogMachine
    let build: SessionBuild

    /// What the ids the window makes start from, the same for every connection.
    let seed = UUID()

    /// When each request on its way was sent, by its id: what tells a connection that
    /// answers nothing any more.
    var sentAt: [Int: ContinuousClock.Instant] = [:]

    /// When the agent last sent a line on the connection: a `ping` goes out once it
    /// is quiet for `Times.heartbeat`.
    var heard: ContinuousClock.Instant

    /// When the `ping` on its way was sent, if one is.
    var pingSentAt: ContinuousClock.Instant?

    /// Whether the handler gave the connection up for a request or a `ping` left
    /// unanswered.
    var gaveUp = false

    /// The id of the heartbeat's `ping`: below every id the window makes, which count
    /// up from 1, so that its reply is told apart (a client's own asks take ids below 1).
    static let pingID = -1

    /// What watches the connection that is followed: the heartbeat and the answers,
    /// and the wait for it to count as a good one. Ended with it, and by `stop`.
    var watching: [Task<Void, Never>] = []

    /// The task that keeps the connection, while there is one.
    private var keeping: Task<Void, Never>?

    /// How many times the window asked to connect: which task keeps the connection.
    private var connection = 0

    init(
        agent: any AgentConnecting,
        build: SessionBuild,
        times: Times = Times(),
        timing: any RetryTiming = SystemRetryTiming(),
        machine: CatalogMachine = .thisMac
    ) {
        self.agent = agent
        self.build = build
        self.times = times
        self.timing = timing
        self.machine = machine
        heard = timing.now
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
                sentAt[id] = timing.now
            }

            agent.send(request)

        case .disconnect:
            stop()

        // The window's to wait for (`CatalogRetrying`).
        case .retryLater:
            return
        }
    }

    /// Ends the connection and tries no more, until the window asks again.
    func stop() {
        connection += 1
        keeping?.cancel()
        keeping = nil
        endWatching()
        agent.disconnect()
    }

    /// This Mac woke from sleep: a connection that looks open is asked at once
    /// whether it still is, with the next `ping`.
    func wake() {
        heard = timing.now - (times.heartbeat ?? .zero)
    }

    func endWatching() {
        watching.forEach { $0.cancel() }
        watching = []
    }
}
