//
//  SessionDaemon+Serving.swift
//  Hangar
//

import Darwin
import HangarRelay

// Being the daemon: answering whoever connects to its socket, one line each way, for
// as long as it is not told to end or to start again.
//
// Everything that happens to it arrives in one stream and is taken one at a time: a
// connection waits, a signal arrives, a connection asked for a restart. Each
// connection is answered in a task of its own, so that a session that is slow to
// listen holds up nobody else's.
//
// A test calls `serve` in its own process, with a listener in a folder of its own,
// signals it feeds, and a `start` that starts nothing.

extension SessionDaemon {
    /// What happens to the daemon.
    private enum Happening: Sendable {
        case connectionWaits
        case signalled(Int32)
        case restartAsked
    }

    /// How long whoever connected has to send its line.
    nonisolated static let usualRequestTime = Duration.seconds(5)

    /// Serves whoever connects to a listener until the daemon is told to end or to
    /// start again, and then stops listening.
    ///
    /// - Parameters:
    ///   - signals: SIGTERM, which ends the daemon, and SIGUSR1, at which it looks
    ///     whether its socket's file is still there, as they arrive.
    ///   - hello: What it answers to `hello`.
    ///   - requestTime: How long whoever connected has to send its line.
    ///   - start: Starts a session that listens on a socket, and says how it went.
    /// - Returns: The status to exit with.
    static func serve(
        listener: SessionListener,
        signals: AsyncStream<Int32>,
        hello: DaemonReply,
        requestTime: Duration = usualRequestTime,
        log: SessionLog,
        start: @escaping (String) async -> SessionStarter.Outcome
    ) async -> Int32 {
        let (happenings, happened) = AsyncStream.makeStream(of: Happening.self)

        let watching = [
            Task {
                for await _ in listener.readable {
                    happened.yield(.connectionWaits)
                }
            },
            Task {
                for await number in signals {
                    happened.yield(.signalled(number))
                }
            },
        ]

        defer {
            for task in watching {
                task.cancel()
            }
        }

        for await happening in happenings {
            switch happening {
            case .connectionWaits:
                for descriptor in listener.acceptWaiting() {
                    Task {
                        let asksRestart = await answer(descriptor, hello: hello, requestTime: requestTime, log: log, start: start)

                        if asksRestart {
                            happened.yield(.restartAsked)
                        }
                    }
                }

            case .signalled(SIGUSR1):
                listener.restoreIfLost()

            case .signalled(let number):
                log.notice("The daemon was told to end, by signal \(number). Its sessions run on")
                listener.close()

                return Status.terminated

            case .restartAsked:
                log.notice("The daemon was asked to start again, and exits. Its sessions run on")
                listener.close()

                return Status.restartAsked
            }
        }

        return Status.terminated
    }

    /// Answers one connection: reads its line, does what it asks, and writes a line
    /// back. A connection that sends no line in time, or goes, gets none.
    ///
    /// - Returns: Whether it asked the daemon to start again, and was told that it
    ///   will.
    private static func answer(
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
