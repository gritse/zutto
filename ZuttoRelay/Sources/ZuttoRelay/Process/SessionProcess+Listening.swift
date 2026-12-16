//
//  SessionProcess+Listening.swift
//  Zutto
//

import Foundation

// `zutto-session serve`: becoming a session. The process is made its own, its socket
// is bound, whoever started it is told that it listens, and then it serves
// (`SessionProcess+Serving.swift`).

extension SessionProcess {
    /// Becomes a session: listens on the socket and serves until the session is done.
    ///
    /// It changes the whole process it is called in: the folder it is in, and what
    /// signals do. So it is for `zutto-session` alone.
    ///
    /// - Parameters:
    ///   - path: The socket's absolute path.
    ///   - readyDescriptor: Where the session says that it listens, or why it cannot,
    ///     to whoever started it. Without one it says so in its log alone.
    ///   - shell: The shell a holder of the catalog's starts by itself before it says
    ///     that it listens (`HolderShell`), or `nil` for one a window starts.
    /// - Returns: The status to exit with.
    static func serve(socket path: String, readyDescriptor: Int32?, shell: HolderShell? = nil, log: SessionLog) async -> Int32 {
        // Whoever started it handed down that descriptor alone: anything else that
        // came with it is closed. The descriptor was handed down for the one line,
        // and is not the shell's.
        if let readyDescriptor {
            Platform.closeInherited(keeping: readyDescriptor)
            DescriptorFlags.setCloseOnExec(readyDescriptor)
        }

        // A session holds no folder: the one it was started in can be removed, or
        // be on a volume that goes away.
        chdir("/")

        // Writing to a window that is gone, or to a shell that is, must not end the
        // session. This covers SwiftTerm's writes to the pty too.
        signal(SIGPIPE, SIG_IGN)

        // A hangup ends nothing, for good. SIGTERM and SIGUSR1 are ignored and
        // watched: what they do is decided below. The shell inherits none of it:
        // SwiftTerm resets every signal in the forked child before it starts the
        // shell (`Pty.swift` 113–131 at `6d86d9f`).
        signal(SIGHUP, SIG_IGN)
        signal(SIGTERM, SIG_IGN)
        signal(SIGUSR1, SIG_IGN)

        // Watched from before the session says that it listens: whoever started it
        // may tell it to end the moment it has, and a signal that arrives while
        // nobody watches is one that was ignored.
        let signals = await SignalStream.of([SIGTERM, SIGUSR1])

        let listener: SessionListener

        do throws(SessionSocketError) {
            listener = try SessionListener(path: path, log: log)
        } catch .inUse {
            // Said apart from every other reason: whoever asked for a session that
            // is there already has one, and can connect to it.
            log.notice("A session listens on \(path) already, and is left as it is")
            say(.listensAlready, on: readyDescriptor)

            return SessionExitStatus.listensAlready
        } catch {
            log.error("The session cannot listen on \(path): \(error.message)")
            say(.failed(error.message), on: readyDescriptor)

            return SessionExitStatus.noSession
        }

        // Chosen before anything is said: the directory is looked for a moment at most.
        let start = await shell?.start(on: .thisOne, version: Self.version)

        return await serve(listener: listener, session: RelaySession(), signals: signals, log: log, shell: start, typing: shell?.input) {
            say(.ready, on: readyDescriptor)
            log.notice("The session listens on \(path)")
        }
    }

    /// The version of the program a session is, for the terminal's variables of the
    /// shell it starts by itself: the agent's bundle's on a Mac, the one compiled into
    /// `zutto-session` on Linux, and none where there is neither.
    private static var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? CompiledNumber.version ?? ""
    }

    /// Says to whoever started the session that it listens, or why it cannot, and
    /// lets go of the descriptor it says so on.
    private static func say(_ readiness: SessionReadiness, on descriptor: Int32?) {
        guard let descriptor else {
            return
        }

        let line = Array(readiness.line.utf8)

        // One short line into an empty pipe: it is written whole, or not at all
        // when whoever started the session is gone, which ends nothing here.
        _ = line.withUnsafeBytes { buffer in
            write(descriptor, buffer.baseAddress, buffer.count)
        }

        close(descriptor)
    }
}
