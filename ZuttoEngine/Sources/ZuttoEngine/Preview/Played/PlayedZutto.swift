//
//  PlayedZutto.swift
//  ZuttoEngine
//

internal import Foundation
internal import ZuttoClient
internal import ZuttoProtocol
internal import ZuttoSSH

/// Zutto on a played machine: its agent, with the catalog it keeps and what it tells
/// beside it, and the program that reaches it, as the engine runs it on a played
/// link. A change is applied as an agent applies it (`Catalog.apply`), told to
/// everyone who subscribed, and answered; so what a made-up store shows of a change
/// is what the real one shows of a real machine's.
///
/// Like the machine's logins, an agent that fails answers so only as often as
/// somebody asks for it (`answers`): the tries the engine makes again by itself
/// wait at `hello`, until a person tries (`wake`).
final class PlayedZutto {
    /// What the program that reaches the agent does once it runs.
    enum Answer {
        /// The agent answers `hello`, and everything after it.
        case answers

        /// The program runs and says nothing, as while its agent is being started.
        case holds

        /// The program ends, with a status and what it wrote to its standard error:
        /// one that is not found, an agent that does not run, a link that failed.
        case ends(status: Int32, said: String)

        /// The agent answers `hello` with this: a refusal, or versions this app
        /// does not speak.
        case greets(CatalogReply)

        /// The agent hands the catalog over to a newer one: the program ends as one
        /// whose agent is retiring.
        case handsOver
    }

    var answer = Answer.answers

    /// How many more answers that are no connection are given before the rest wait.
    var answers = 1

    /// What the agent says of itself in its answer to `hello`.
    var version: String? = "0.1.9"
    var number: Int? = 13
    var endsAtLogout = false

    /// The agent's catalog, and what it tells beside it, by session.
    var catalog: Catalog
    var statuses: [String: [CatalogProgramStatus]] = [:]
    var titles: [String: String] = [:]
    var facts: [String: CatalogFacts] = [:]

    /// Which Zutto's window shows a session, of those another one shows.
    var windows: [String: String] = [:]

    /// Asked before each change: what it is refused with, or `nil` for one that is
    /// applied.
    var takeRefusal: () -> String? = { nil }

    /// What it answers when it is to tell a phone what happens here, and called once it sent
    /// a message that was asked for, which arrives a moment later.
    var telling = PreviewTelling.tells
    var onTest: () -> Void = {}

    /// Whether a session that is made here says it is a shell at its prompt, as one with a real shell in it does.
    var hasShells = false

    /// Called whenever the agent's program said or heard something: what a store
    /// that waits to be settled looks at.
    var onActivity: () -> Void = {}

    /// The programs that reach the agent now, in the order they were run.
    private var programs: [Connection] = []

    init(catalog: Catalog) {
        self.catalog = catalog
    }

    /// What the agent answers `hello` with when it takes the connection.
    var hello: CatalogReply {
        var reply = CatalogReply.hello(
            build: nil,
            pid: 1,
            executable: "",
            order: number.map { AgentOrder(number: $0, installed: 0) },
            catalog: catalog.id,
            version: version
        )

        reply.endsAtLogout = endsAtLogout ? true : nil

        return reply
    }

    /// What the agent says of itself, as whoever follows it keeps it.
    var greeting: AgentGreeting {
        AgentGreeting(agent: number, version: version, endsAtLogout: endsAtLogout)
    }

    /// The whole catalog with what the agent tells beside it, as a subscriber is
    /// told first.
    var snapshot: CatalogEvent {
        let sessions = Set(catalog.sessions.map(\.id))

        return .snapshot(
            catalog,
            statuses: statuses.filter { sessions.contains($0.key) },
            titles: titles.filter { sessions.contains($0.key) },
            windows: windows.filter { sessions.contains($0.key) }
        )
    }

    /// What runs in the sessions, as a subscriber is told right after the snapshot;
    /// `nil` when nothing is known of any.
    var factsEvent: CatalogEvent? {
        let sessions = Set(catalog.sessions.map(\.id))
        let known = facts.filter { sessions.contains($0.key) }

        return known.isEmpty ? nil : .facts(known)
    }

    /// Whether a program carries a connection that subscribed.
    var isFollowed: Bool {
        programs.contains(where: \.isSubscribed)
    }

    /// Whether a program waits at `hello` for somebody to ask.
    var isWaiting: Bool {
        programs.contains { !$0.isGreeted }
    }

    // MARK: What happens there

    /// Another Zutto asks the agent for a change, or the agent makes one itself: it
    /// is applied, and everyone who subscribed is told.
    ///
    /// - Returns: Whether the agent applied it.
    @discardableResult
    func change(_ request: CatalogRequest) -> Bool {
        let applied = catalog.apply(request, socketFolder: Self.socketFolder)

        tell(applied.events)

        return applied.reply.status == SessionExitStatus.done
    }

    /// Something happens on the machine that its catalog does not keep: a program
    /// reports, a title changes, a window comes or goes (`status`), or what runs in a
    /// session does (`facts`). The agent keeps it for its next snapshot and tells
    /// everyone who subscribed.
    func happen(_ event: CatalogEvent) {
        for (session, records) in event.statuses ?? [:] {
            statuses[session] = records.isEmpty ? nil : records
        }

        for (session, title) in event.titles ?? [:] {
            titles[session] = title.isEmpty ? nil : title
        }

        for (session, window) in event.windows ?? [:] {
            windows[session] = window.isEmpty ? nil : window
        }

        for (session, told) in event.facts ?? [:] {
            facts[session] = told == CatalogFacts() ? nil : told
        }

        tell([event])
    }

    /// A session's holder ended: the agent ends the session, and tells it.
    func end(session: String, because reason: CatalogEndReason) {
        if let event = catalog.end(session: session, because: reason) {
            statuses[session] = nil
            tell([event])
        }
    }

    /// The agent ends every connection it took, as one that hands the catalog
    /// over: each program ends as its agent retires. A program that still waits at
    /// `hello` waits on, for whoever answers next.
    func retire() {
        for connection in programs where connection.isGreeted {
            connection.program.end(.exited(CatalogReply.handingOverStatus))
        }

        programs.removeAll(where: \.isGreeted)
        onActivity()
    }

    /// Somebody asks for the machine themselves: a program that waits at `hello` is
    /// answered as the agent answers now, and the next answer that is no connection
    /// is given too.
    func wake() {
        answers = max(answers, 1)

        for connection in programs where !connection.isGreeted {
            greet(connection)
        }
    }

    // MARK: The program

    /// Plays one run of the agent's program, from its start.
    ///
    /// - Parameter heard: What the program is sent, from its start.
    func serve(_ program: FakeSSHProgram, hearing heard: AsyncStream<[UInt8]>) {
        let connection = Connection(program)

        // As over a network, the program says how it ended a moment after this side
        // closed it: whoever asks then waits for that word.
        program.holdItsEnd()
        programs.append(connection)

        Task {
            var reader = DaemonLineReader(heard, maxLength: DaemonLineReader.longLength)

            while case .line(let bytes) = await reader.next() {
                self.took(bytes, on: connection)
            }

            self.inputEnded(of: connection)
        }
    }

    private func took(_ line: [UInt8], on connection: Connection) {
        onActivity()

        // The first line is `hello`.
        guard connection.hasHeardHello else {
            connection.hasHeardHello = true
            greet(connection)

            return
        }

        guard connection.isGreeted, let request = DaemonLine.decoded(CatalogRequest.self, from: line) else {
            return
        }

        answer(request, on: connection)
    }

    /// The program's input ended: this side closed it, or its link went.
    private func inputEnded(of connection: Connection) {
        guard programs.contains(where: { $0 === connection }) else {
            return
        }

        programs.removeAll { $0 === connection }
        connection.program.end(.exited(SessionExitStatus.done))
        onActivity()
    }

    /// Answers `hello` as the agent answers now, or leaves the program waiting.
    private func greet(_ connection: Connection) {
        guard connection.hasHeardHello, !connection.isGreeted else {
            return
        }

        switch answer {
        case .answers:
            connection.isGreeted = true
            connection.say(hello)

        case .holds:
            break

        case .ends(let status, let said):
            guard takeAnAnswer() else {
                return
            }

            programs.removeAll { $0 === connection }
            connection.program.complain(said)
            connection.program.end(.exited(status))

        case .greets(let reply):
            guard takeAnAnswer() else {
                return
            }

            // Whoever reads it gives the connection up, and the program ends with
            // its input.
            connection.say(reply)

        case .handsOver:
            guard takeAnAnswer() else {
                return
            }

            programs.removeAll { $0 === connection }
            connection.program.end(.exited(CatalogReply.handingOverStatus))
        }

        onActivity()
    }

    private func takeAnAnswer() -> Bool {
        guard answers > 0 else {
            return false
        }

        answers -= 1

        return true
    }

    private func answer(_ request: CatalogRequest, on connection: Connection) {
        defer {
            onActivity()
        }

        if request.ask == CatalogRequest.pingWord {
            connection.say(CatalogReply.done(id: request.id, revision: catalog.revision))

            return
        }

        if request.ask == CatalogRequest.subscribeWord {
            connection.isSubscribed = true
            connection.say(snapshot)

            if let factsEvent {
                connection.say(factsEvent)
            }

            connection.say(CatalogReply.done(id: request.id, revision: catalog.revision))

            return
        }

        if [CatalogRequest.pushSubscribeWord, CatalogRequest.pushUnsubscribeWord, CatalogRequest.pushTestWord, CatalogRequest.pushLogWord].contains(request.ask) {
            connection.say(told(request))

            return
        }

        if let refusal = takeRefusal() {
            connection.say(CatalogReply.refused(id: request.id, refusal))

            return
        }

        let before = Set(catalog.sessions.map(\.id))
        let applied = catalog.apply(request, socketFolder: Self.socketFolder)

        tell(applied.events)

        if hasShells {
            catalog.sessions.filter { !before.contains($0.id) }.forEach(beginShell)
        }

        connection.say(applied.reply)
    }

    /// The answer to what a phone asks about its messages.
    private func told(_ request: CatalogRequest) -> CatalogReply {
        let at = 1_798_070_400_000

        switch telling {
        case .isTooOld:
            return .refused(id: request.id, "unknown request")

        case _ where request.ask == CatalogRequest.pushLogWord:
            return .push(id: request.id, CatalogPushReport(log: writtenDown), revision: catalog.revision)

        case .fails(let result):
            return .push(id: request.id, CatalogPushReport(last: CatalogPushReport.Last(at: at, result: result)), revision: catalog.revision)

        case .tells:
            guard request.ask == CatalogRequest.pushTestWord else {
                return .push(id: request.id, CatalogPushReport(), revision: catalog.revision)
            }

            Task { [onTest] in
                onTest()
            }

            return .push(id: request.id, CatalogPushReport(last: CatalogPushReport.Last(at: at, result: MobileState.sent)), revision: catalog.revision)
        }
    }

    /// What an agent writes down of a week and a morning, of the first of its tabs: more than a
    /// screen has room for.
    private var writtenDown: [String] {
        let tab = "tab \(catalog.sessions.first?.id.prefix(8) ?? "8F3A0C52")"

        let week = (24 ... 29).flatMap { day in
            [
                "2026-12-\(day) 09:12:40.310 +0100  the Mac 9A0E1234 is in use, last input 0 s ago",
                "2026-12-\(day) 18:04:02.918 +0100  the Mac 9A0E1234 is not in use any more: no input for 120 s",
            ]
        }

        return week + [
            "2026-12-30 23:58:12.004 +0100  Zutto's agent started: no phone is told anything for half a minute, until it knows who is there",
            "2026-12-31 08:31:04.120 +0100  the Mac 9A0E1234 is in use, last input 1 s ago",
            "2026-12-31 08:31:16.480 +0100  \(tab) finished, and phone 5C0D1E2F is not told for now: the Mac 9A0E1234 is in use, last input 12 s ago",
            "2026-12-31 08:31:19.002 +0100  \(tab) finished, and phone 5C0D1E2F is not told: somebody used the Mac 9A0E1234 after it heard of it",
            "2026-12-31 08:42:45.010 +0100  \(tab) needs you: phone 5C0D1E2F is told now, 10 s after it began",
            "2026-12-31 08:42:45.731 +0100  \(tab) needs you: the message to phone 5C0D1E2F is with the push server, which hands it to the phone",
        ]
    }

    private func beginShell(in session: CatalogSession) {
        happen(.status([:], titles: [session.id: "zsh"]))
        happen(.facts([session.id: CatalogFacts(directory: session.directory, executable: "/bin/zsh", pid: 1, atPrompt: true)]))
    }

    private func tell(_ events: [CatalogEvent]) {
        for connection in programs where connection.isSubscribed {
            events.forEach(connection.say)
        }

        onActivity()
    }

    /// Where a played machine's sessions have their sockets.
    nonisolated static let socketFolder = "/tmp/zutto"

    /// One run of the program, and how far its connection got.
    private final class Connection {
        let program: FakeSSHProgram
        var hasHeardHello = false
        var isGreeted = false
        var isSubscribed = false

        init(_ program: FakeSSHProgram) {
            self.program = program
        }

        func say(_ message: some Encodable) {
            program.output(DaemonLine.encoded(message))
        }
    }
}
