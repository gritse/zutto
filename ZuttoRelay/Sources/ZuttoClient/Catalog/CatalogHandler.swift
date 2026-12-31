//
//  CatalogHandler.swift
//  Zutto
//

import Foundation
import os
import ZuttoProtocol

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
/// nothing by itself. After this Mac slept, a handler whose times say so looks at once
/// whether the connection is still there (`CatalogHandler+Waking`).
public final class CatalogHandler {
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

    /// When each request on its way that is waited for (`CatalogRequest.isWaitedFor`) was
    /// sent, by its id: what tells a connection that answers nothing any more.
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
    /// up from 1, so that its reply is told apart (`CatalogOwnID` has all that are taken).
    static let pingID = CatalogOwnID.ping

    /// Whether a connection is followed now, and since when one is being made, if one is.
    var isFollowing = false
    var tryingSince: ContinuousClock.Instant?

    /// The look at the connection after this Mac slept, while one is under way.
    var check: Check?

    /// Whether the connection to the machine was given up for its silence, with its tabs
    /// waiting, and was not seen to be there since: it is being proven or made anew.
    var isInDoubt = false

    /// When the last look began, and how many there were: each has a `ping` of its own.
    var checkedAt: ContinuousClock.Instant?
    var checks = 0

    /// The wait for the agent to answer over a connection to its machine that was made
    /// anew (`WakeCheck.agentAnswer`).
    var awaitingAgent: Task<Void, Never>?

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
        timing: any RetryTiming,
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

            keep()

        case .send(_, let request):
            if let id = request.id, request.isWaitedFor {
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

    private func keep() {
        connection += 1

        let mine = connection

        keeping = Task {
            await keepConnected()

            // One stopped meanwhile leaves a later one alone.
            if connection == mine {
                keeping = nil
            }
        }
    }

    /// Ends the connection and tries no more, until the window asks again. One that may be
    /// dead, as it is being looked at after a sleep, proven or made anew, is replaced:
    /// nobody is left to find it out, and the person's Reconnect asks for a connection
    /// that works, now.
    func stop() {
        let mayBeDead = check != nil || isInDoubt

        connection += 1
        keeping?.cancel()
        keeping = nil
        letGo()

        if mayBeDead {
            agent.giveUpAsDead()
        } else {
            agent.disconnect()
        }
    }

    /// Cuts the try under way short, whose connection to the machine is dead, and makes
    /// another at once.
    func tryAnew() {
        keeping?.cancel()
        letGo()
        agent.giveUpAsDead()
        keep()
    }

    private func letGo() {
        isFollowing = false
        tryingSince = nil
        awaitingAgent?.cancel()
        endWatching()
    }

    func endWatching() {
        watching.forEach { $0.cancel() }
        watching = []
        endCheck()
    }
}

nonisolated extension CatalogRequest {
    /// Whether an answer to it is waited for. While one is, no heartbeat goes out behind
    /// it, a missing answer gives the connection up only after `Times.answer`, and an
    /// agent that says nothing after a sleep may be busy with it.
    ///
    /// Not so for a word that is only told, which has all of this:
    ///
    /// - No answer to it, whether done, refused or none, changes anything for anybody.
    /// - It is said again by itself, so one that is lost costs nothing.
    /// - The agent answers it at once, so a `ping` behind it is not kept waiting.
    ///
    /// Then the connection is watched as if it had not been sent: a network that goes is
    /// noticed as soon. Who is at the Mac is such a word, and what an app says of itself. What a phone asks of its
    /// messages (`push_subscribe`, `push_unsubscribe`, `push_test`) is none: it goes by the
    /// answers. Nor are a window's settings, which are said once.
    var isWaitedFor: Bool {
        ask != Self.presenceWord && ask != Self.clientWord
    }
}
