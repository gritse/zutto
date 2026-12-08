//
//  CatalogHandler.swift
//  Hangar
//

import Foundation
import HangarRelay

/// Carries out the side effects of mirroring this Mac's catalog: it keeps one
/// connection to the agent (`AgentConnecting`), sends what the window asks, and
/// reports what the agent tells and answers as actions.
///
/// The connection outlives one agent. When it ends, because the agent hands the
/// catalog over to a newer one (`retiring`, or the end of the connection without it,
/// which is taken the same way) or for any other reason, the handler connects again,
/// a limited number of times with a pause between them, says `connected` (the window
/// subscribes again from the revision it has, which after a hand-over brings a
/// snapshot), and sends again every change that was not answered, with the same id:
/// a change made again is done with no event. A change the agent refuses as handing
/// over (76) is not reported: it is asked again of the next agent the same way. When
/// no agent is reached, the handler says so once (`unreachable`), gives up what was
/// not answered and waits for the window to ask again.
///
/// A tab whose holder does not listen yet is attached again a moment later
/// (`reattachLater`): the agent tells a session before its holder listens.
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
    }

    var onAction: (CatalogAction) -> Void = { _ in }

    /// Takes a tab that is to be attached again now.
    var onReattach: (WorkspaceTab.ID) -> Void = { _ in }

    private let agent: any AgentConnecting
    private let build: SessionBuild
    private let times: Times

    /// What the ids the window makes start from, the same for every connection.
    private let seed = UUID()

    /// The changes sent and not answered yet, by their id.
    private var inFlight: [Int: CatalogRequest] = [:]

    /// The task that keeps the connection, while there is one.
    private var keeping: Task<Void, Never>?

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

            keeping = Task {
                await keepConnected()

                keeping = nil
            }

        case .send(_, let request):
            if request.ask != CatalogRequest.subscribeWord, let id = request.id {
                inFlight[id] = request
            }

            agent.send(request)
        }
    }

    /// Attaches a tab again a moment from now.
    func reattachLater(_ tab: WorkspaceTab.ID) {
        Task { [times] in
            try? await Task.sleep(for: times.reattach)

            onReattach(tab)
        }
    }

    /// Connects, follows the connection to its end, and connects again, until no
    /// agent is reached for `times.tries` tries in a row.
    private func keepConnected() async {
        var failed = 0
        var problem = "nobody listens on its socket"

        while failed < times.tries {
            if failed > 0 {
                try? await Task.sleep(for: times.pause)
            }

            let lines: AsyncStream<AgentLine>

            do throws(DaemonAskError) {
                lines = try await agent.connect()
            } catch {
                failed += 1
                problem = Self.problem(error)

                continue
            }

            let unanswered = inFlight.keys.sorted().compactMap { inFlight[$0] }

            onAction(.connected(.thisMac, seed: seed, build: build))
            unanswered.forEach(agent.send)

            for await line in lines {
                failed = 0
                take(line)
            }

            failed += 1
            problem = "it ended the connection"
        }

        inFlight = [:]
        onAction(.unreachable(.thisMac, message: problem))
    }

    /// Why the agent was not reached, in words for the window's note.
    private static func problem(_ error: DaemonAskError) -> String {
        switch error {
        case .notReached(let reason):
            "nobody listens on its socket (\(reason))"

        case .noAnswer:
            "it did not answer"

        case .unreadable:
            "what it answered cannot be read"

        case .refused(let status, let message):
            "it refused the connection with status \(status): \(message)"
        }
    }

    private func take(_ line: AgentLine) {
        switch line {
        case .event(let event):
            // The connection ends after it: the next agent is asked then.
            guard event.event != CatalogEvent.retiringWord else {
                return
            }

            onAction(.told(.thisMac, event))

        case .reply(let reply):
            guard reply.status != CatalogReply.handingOverStatus else {
                return
            }

            if let id = reply.id {
                inFlight[id] = nil
            }

            onAction(.replied(.thisMac, reply))
        }
    }
}
