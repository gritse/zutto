//
//  SessionDaemonConnection.swift
//  Zutto
//

import Foundation

/// Asks the daemon over its Unix socket: a connection for each question, one line
/// there and one back (`DaemonLine`).
///
/// ```
/// app ── connect ──► <temp>/zutto/daemon-<build> ── {"ask":"sessions"} ──► daemon
///     ◄──────────────────────────── {"sessions":3,"status":0} ───────
/// ```
///
/// The socket is connected to on the caller's actor: the app asks on the main actor,
/// where it starts the shells of the tabs whose views run them, as a session's socket
/// is (`SessionSocket.connect`). Connecting never waits, and an answer is waited for
/// no longer than its limit.
///
/// The app asks through it (its protocol, `SessionDaemonAsking`, is the app's), and so
/// do Zutto Agent's tests.
public nonisolated final class SessionDaemonConnection: Sendable {
    /// The daemon's socket, or `nil` when there is none to ask: the build of the
    /// agent in the app could not be read, which names it.
    public let path: String?

    /// How long the daemon has to answer each question.
    public struct Limits: Equatable, Sendable {
        public var hello = Duration.seconds(2)
        public var sessions = Duration.seconds(2)

        public init() {}

        public init(hello: Duration, sessions: Duration) {
            self.hello = hello
            self.sessions = sessions
        }
    }

    private let limits: Limits

    /// - Parameters:
    ///   - path: The absolute path of the daemon's socket, or `nil` when there is
    ///     none: every question is then not reached.
    ///   - limits: How long the daemon has to answer. A test shortens them.
    public init(path: String?, limits: Limits = Limits()) {
        self.path = path
        self.limits = limits
    }

    public func hello() async throws(DaemonAskError) -> DaemonHello {
        DaemonHello(try await ask(.hello, within: limits.hello))
    }

    public func sessions() async throws(DaemonAskError) -> Int {
        let reply = try await ask(.sessions, within: limits.sessions)

        guard reply.status == SessionExitStatus.done, let sessions = reply.sessions else {
            throw Self.failure(in: reply)
        }

        return sessions
    }

    /// What a reply that does not say "done" means.
    public static func failure(in reply: DaemonReply) -> DaemonAskError {
        guard let status = reply.status, status != SessionExitStatus.done else {
            return .unreadable
        }

        return .refused(status: status, message: reply.message ?? "")
    }

    private static let noPath = DaemonAskError.notReached(reason: "the build of Zutto Agent in the app could not be read, so it has no daemon")

    /// Sends one request on a connection of its own, and reads the answer.
    public func ask(_ request: DaemonRequest, within limit: Duration) async throws(DaemonAskError) -> DaemonReply {
        guard let path else {
            throw Self.noPath
        }

        let line = try await Self.exchange(DaemonLine.encoded(request), on: path, within: limit)

        guard let reply = DaemonLine.decoded(DaemonReply.self, from: line) else {
            throw .unreadable
        }

        return reply
    }

    /// Sends one line on a connection of its own, and reads the line that answers.
    public static func exchange(_ request: [UInt8], on path: String, within limit: Duration) async throws(DaemonAskError) -> [UInt8] {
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
