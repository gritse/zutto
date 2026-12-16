//
//  SessionDaemon+Answering.swift
//  Zutto Agent
//

import Foundation
import ZuttoRelay

// Answering one connection to the daemon: a line is read, what it asks is done, and a
// line is written back (`DaemonRequest`, `DaemonReply`, `DaemonLine`).

extension SessionDaemon {
    /// Answers one connection: reads its line, does what it asks, and writes a line
    /// back. A connection that sends no line in time, or goes, gets none.
    static func answer(_ descriptor: Int32, hello: DaemonReply, requestTime: Duration, log: SessionLog, work: DaemonWork) async {
        guard let transport = DescriptorTransport(socket: descriptor, log: log) else {
            return
        }

        // What was sent is still written before the descriptor is closed.
        defer {
            transport.close()
        }

        let reply: DaemonReply

        switch await DaemonLine.read(from: transport.received, within: requestTime) {
        case .line(let line):
            guard let request = DaemonLine.decoded(DaemonRequest.self, from: line) else {
                reply = .refused()

                break
            }

            reply = await self.reply(to: request, hello: hello, log: log, work: work)

        case .tooLong:
            reply = .refused("a request has at most \(DaemonLine.maxLength) bytes")

        case .ended, .nothingInTime:
            return
        }

        transport.send(DaemonLine.encoded(reply))
        await transport.drained()
    }

    /// Does what a request asks, and says what to answer.
    private static func reply(to request: DaemonRequest, hello: DaemonReply, log: SessionLog, work: DaemonWork) async -> DaemonReply {
        switch request.ask {
        case DaemonRequest.helloWord:
            return hello

        case DaemonRequest.startWord:
            guard let socket = request.socket, socket.hasPrefix("/") else {
                return .refused("start needs the absolute path of a socket")
            }

            guard socket.utf8.count <= SessionSocket.maxPathLength else {
                return .refused("the socket's path is longer than \(SessionSocket.maxPathLength) bytes")
            }

            let outcome = await work.start(socket)

            if let pid = outcome.pid {
                log.notice("A session was started on \(socket), process \(pid)")
            } else {
                log.error("No session could be started on \(socket): status \(outcome.status), \(outcome.message)")
            }

            return .started(outcome)

        case DaemonRequest.sessionsWord:
            return .holding(await work.sessions())

        default:
            return .refused()
        }
    }
}
