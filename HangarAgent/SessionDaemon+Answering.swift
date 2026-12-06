//
//  SessionDaemon+Answering.swift
//  Hangar Agent
//

import Darwin
import HangarRelay

// Answering one connection to the daemon: a line is read, what it asks is done, and a
// line is written back (`DaemonRequest`, `DaemonReply`, `DaemonLine`).

extension SessionDaemon {
    /// Answers one connection: reads its line, does what it asks, and writes a line
    /// back. A connection that sends no line in time, or goes, gets none.
    ///
    /// - Returns: Whether it asked the daemon to start again, and was told that it
    ///   will.
    static func answer(
        _ descriptor: Int32,
        hello: DaemonReply,
        requestTime: Duration,
        log: SessionLog,
        start: (String) async -> SessionStarter.Outcome
    ) async -> Bool {
        guard let transport = DescriptorTransport(socket: descriptor, log: log) else {
            return false
        }

        // What was sent is still written before the descriptor is closed.
        defer {
            transport.close()
        }

        let reply: DaemonReply
        var asksRestart = false

        switch await DaemonLine.read(from: transport.received, within: requestTime) {
        case .line(let line):
            guard let request = DaemonLine.decoded(DaemonRequest.self, from: line) else {
                reply = .refused()

                break
            }

            (reply, asksRestart) = await self.reply(to: request, hello: hello, log: log, start: start)

        case .tooLong:
            reply = .refused("a request has at most \(DaemonLine.maxLength) bytes")

        case .ended, .nothingInTime:
            return false
        }

        transport.send(DaemonLine.encoded(reply))
        await transport.drained()

        return asksRestart
    }

    /// Does what a request asks.
    ///
    /// - Returns: The answer, and whether the daemon starts again once it is sent.
    private static func reply(
        to request: DaemonRequest,
        hello: DaemonReply,
        log: SessionLog,
        start: (String) async -> SessionStarter.Outcome
    ) async -> (reply: DaemonReply, asksRestart: Bool) {
        switch request.ask {
        case DaemonRequest.helloWord:
            return (hello, false)

        case DaemonRequest.startWord:
            guard let socket = request.socket, socket.hasPrefix("/") else {
                return (.refused("start needs the absolute path of a socket"), false)
            }

            guard socket.utf8.count <= SessionSocket.maxPathLength else {
                return (.refused("the socket's path is longer than \(SessionSocket.maxPathLength) bytes"), false)
            }

            let outcome = await start(socket)

            if let pid = outcome.pid {
                log.notice("A session was started on \(socket), process \(pid)")

                if !outcome.answersForItself {
                    log.error("The session on \(socket) could not be started to answer for itself: it keeps Hangar's permissions only while the daemon runs")
                }
            } else {
                log.error("No session could be started on \(socket): status \(outcome.status), \(outcome.message)")
            }

            return (.started(outcome), false)

        case DaemonRequest.restartWord:
            return (.done, true)

        default:
            return (.refused(), false)
        }
    }
}
