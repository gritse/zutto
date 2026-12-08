//
//  SessionDaemonConnection.swift
//  Hangar
//

import Darwin
import HangarRelay

/// Asks the daemon over its Unix socket: a connection for each question, one line
/// there and one back (`DaemonLine`).
///
/// ```
/// app ── connect ──► <temp>/hangar/daemon-<build> ── {"ask":"start","socket":…} ──► daemon
///     ◄──────────────────────────────────── {"status":0,"pid":4321} ───────
/// ```
///
/// The socket is connected to on the main actor, where the app starts the shells of
/// the tabs whose views run them, as a session's socket is (`SessionSocket.connect`).
/// Connecting never waits, and an answer is waited for no longer than its limit.
final class SessionDaemonConnection: SessionDaemonAsking {
    /// The daemon's socket, or `nil` when there is none to ask: the build of the
    /// agent in the app could not be read, which names it.
    let path: String?

    /// How long the daemon has to answer each question. A session takes about a
    /// tenth of a second to listen, and the daemon gives up on one after five.
    nonisolated struct Limits: Equatable, Sendable {
        var hello = Duration.seconds(2)
        var start = Duration.seconds(10)
        var sessions = Duration.seconds(2)
    }

    private let limits: Limits

    /// - Parameters:
    ///   - path: The absolute path of the daemon's socket, or `nil` when there is
    ///     none: every question is then not reached.
    ///   - limits: How long the daemon has to answer. A test shortens them.
    init(path: String?, limits: Limits = Limits()) {
        self.path = path
        self.limits = limits
    }

    func hello() async throws(DaemonAskError) -> DaemonHello {
        DaemonHello(try await ask(.hello, within: limits.hello))
    }

    func start(socket: String) async throws(DaemonAskError) -> pid_t {
        let reply = try await ask(.start(socket: socket), within: limits.start)

        guard reply.status == SessionExitStatus.done, let pid = reply.pid else {
            throw Self.failure(in: reply)
        }

        return pid
    }

    func sessions() async throws(DaemonAskError) -> Int {
        let reply = try await ask(.sessions, within: limits.sessions)

        guard reply.status == SessionExitStatus.done, let sessions = reply.sessions else {
            throw Self.failure(in: reply)
        }

        return sessions
    }

    /// What a reply that does not say "done" means.
    private static func failure(in reply: DaemonReply) -> DaemonAskError {
        guard let status = reply.status, status != SessionExitStatus.done else {
            return .unreadable
        }

        return .refused(status: status, message: reply.message ?? "")
    }

    func agentHello() async throws(DaemonAskError) -> DaemonHello {
        guard let path else {
            throw Self.noPath
        }

        let line = try await exchange(DaemonLine.encoded(CatalogRequest.hello()), on: AgentSocket.path(besideDaemon: path), within: limits.hello)

        guard let reply = DaemonLine.decoded(CatalogReply.self, from: line) else {
            throw .unreadable
        }

        if let status = reply.status, status != SessionExitStatus.done {
            throw .refused(status: status, message: reply.message ?? "")
        }

        return DaemonHello(build: reply.build, executable: reply.executable, pid: reply.pid, agent: reply.agent)
    }

    private static let noPath = DaemonAskError.notReached(reason: "the build of Hangar Agent in the app could not be read, so it has no daemon")

    /// Sends one request on a connection of its own, and reads the answer.
    private func ask(_ request: DaemonRequest, within limit: Duration) async throws(DaemonAskError) -> DaemonReply {
        guard let path else {
            throw Self.noPath
        }

        let line = try await exchange(DaemonLine.encoded(request), on: path, within: limit)

        guard let reply = DaemonLine.decoded(DaemonReply.self, from: line) else {
            throw .unreadable
        }

        return reply
    }

    /// Sends one line on a connection of its own, and reads the line that answers.
    private func exchange(_ request: [UInt8], on path: String, within limit: Duration) async throws(DaemonAskError) -> [UInt8] {
        let descriptor: Int32

        do throws(SessionSocketError) {
            descriptor = try SessionSocket.connect(to: path)
        } catch {
            throw .notReached(reason: error.message)
        }

        guard let transport = DescriptorTransport(socket: descriptor, log: .ofTheDaemon) else {
            throw .notReached(reason: "no descriptor is left for the connection")
        }

        defer {
            transport.close()
        }

        transport.send(request)

        switch await DaemonLine.read(from: transport.received, within: limit) {
        case .line(let line):
            return line

        case .tooLong:
            throw .unreadable

        case .ended, .nothingInTime:
            throw .noAnswer
        }
    }
}
