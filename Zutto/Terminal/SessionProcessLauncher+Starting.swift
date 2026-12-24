//
//  SessionProcessLauncher+Starting.swift
//  Zutto
//

import Darwin
import Foundation
import ZuttoRelay

// Starting a session and connecting to it: what a launch does after it returned, and
// what finding a session again does at once.

extension SessionProcessLauncher {
    /// What came of a session that was started.
    enum Started {
        /// The client has its connection, to the session of this process.
        case connected(pid_t)

        /// The tab closed while the session was being started: that session is
        /// ended, and nobody connects to it.
        case tabClosedMeanwhile

        /// The session listens and takes no connection.
        case doesNotAnswer
    }

    /// Has the session started, and connects the client to it.
    func start(_ id: SessionID, connecting client: SessionClient) async throws(SessionLaunchError) -> Started {
        let path = sockets.path(of: id)

        guard path.utf8.count <= SessionSocket.maxPathLength else {
            throw .pathTooLong(bytes: path.utf8.count, limit: SessionSocket.maxPathLength)
        }

        try await starter.start(socket: path)

        // The tab closed meanwhile, so its client takes no connection. The session
        // would wait for a window that never comes, half a minute long: it is told
        // to end now.
        guard !client.isClosed else {
            end(id)

            return .tabClosedMeanwhile
        }

        do throws(SessionSocketError) {
            return .connected(try connect(client, to: id))
        } catch .noAnswer {
            return .doesNotAnswer
        } catch {
            throw Self.launchError(for: error)
        }
    }

    /// Connects to a session's socket, hands the client the connection, and notes
    /// which process the session is.
    ///
    /// - Returns: The process id of the session at the other end, or zero when the
    ///   system does not say.
    func connect(_ client: SessionClient, to session: SessionID) throws(SessionSocketError) -> pid_t {
        let descriptor = try SessionSocket.connect(to: sockets.path(of: session))
        let mark = SessionSocket.mark(ofTheSessionOn: descriptor)
        let pid = mark?.pid ?? 0

        // The one way duplicating a descriptor fails here is that none is left.
        guard let transport = DescriptorTransport(socket: descriptor, log: .app(logger, process: pid)) else {
            throw .failed(call: "fcntl", errno: EMFILE)
        }

        connected[session] = Connected(mark: mark, client: client)

        client.connect(transport, helloTimeout: helloTimeout)

        return pid
    }

    /// A failure to connect, as the reason no session could be started or reached. A
    /// session that is there and takes no connection is no such failure: whoever
    /// connects takes it as a loss of its own (`SessionLoss.noAnswer`), which is
    /// never read as "the session is gone".
    static func launchError(for error: SessionSocketError) -> SessionLaunchError {
        switch error {
        case .pathTooLong(let bytes):
            .pathTooLong(bytes: bytes, limit: SessionSocket.maxPathLength)

        case .noSession(let code), .failed(_, let code):
            .unreachable(errno: code)

        case .noAnswer:
            .unreachable(errno: EAGAIN)

        case .inUse:
            .unreachable(errno: EADDRINUSE)

        case .folderNotOurs, .folderOpenToOthers, .notOurs:
            .unreachable(errno: EACCES)
        }
    }
}
