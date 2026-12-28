//
//  SessionServer+Requests.swift
//  Zutto
//

// What a window sends, read and carried out: one frame at a time, in the order they
// came, so the session is called from one place.

extension SessionServer {
    /// What follows from one frame of a window.
    private enum Step {
        /// The connection goes on.
        case goOn

        /// The window let go: the connection ends, and nothing is said.
        case letGo

        /// The session ends the connection, and tells the window why.
        case refuse(WireClose)
    }

    /// Reads what the window of one connection sends until the window lets go, the
    /// transport ends, also in the middle of a frame, or something cannot be read.
    /// The log says which it was. It also returns when the connection is no longer
    /// the one that is served: another window replaced it, or it was ended from
    /// outside.
    ///
    /// - Parameter number: Which connection this is.
    /// - Returns: Why the session ends the connection, or `nil` when it does not:
    ///   the window ended it, or it is over already.
    func readRequests(of number: Int, from transport: any WireTransport) async -> WireClose? {
        var reader = WireFrameReader()

        for await chunk in transport.received {
            // What arrives for a connection that is over has nobody to carry it out.
            guard isServing(number) else {
                return nil
            }

            do throws(WireError) {
                for frame in try reader.read(chunk) {
                    switch try take(frame, of: number) {
                    case .goOn:
                        continue

                    case .letGo:
                        return nil

                    case .refuse(let close):
                        return close
                    }
                }
            } catch {
                log.error("The window sent what cannot be read: \(error.message)")

                return WireClose(error)
            }
        }

        // The session ended this connection itself, and has said so in the log.
        guard isServing(number) else {
            return nil
        }

        // The transport ended without a word from the window. Inside a frame, the
        // window went in the middle of writing, as an app that crashes does.
        guard reader.isBetweenFrames else {
            log.error("The connection to the window was cut in the middle of a frame")

            return nil
        }

        log.notice("The connection to the window ended")

        return nil
    }

    /// Whether a connection is still served: as the window, as a watcher, or as one
    /// that has not said `hello` yet.
    private func isServing(_ number: Int) -> Bool {
        connection?.number == number || watchers[number] != nil || unGreeted[number] != nil
    }

    /// Carries out what one frame asks for.
    private func take(_ frame: WireFrame, of number: Int) throws(WireError) -> Step {
        let request = try WindowRequest.decode(frame)

        // A watcher listens, and tells nothing but colors. A session before
        // watchers' colors ignored those too.
        if watchers[number] != nil {
            if case .restyle(let colors, _) = request {
                restyle(colors, fromWatcher: number)
            }

            return request == .close ? .letGo : .goOn
        }

        guard connection?.number == number else {
            guard case .hello(let window) = request else {
                throw .helloExpected
            }

            return greet(window, on: number)
        }

        switch request {
        case .hello:
            throw .helloRepeated

        case .start(let start):
            self.start(start)

        case .write(let bytes):
            session.write(bytes[...])

        case .resize(let size):
            session.resize(to: size)

        case .restyle(let colors, let ifChanged):
            session.restyle(colors, ifChanged: ifChanged)

        case .attach:
            session.attach()

        case .detach:
            session.detach()

        case .show(let bytes):
            session.show(bytes)

        case .clearProgramStatus:
            session.clearProgramStatus()

        case .giveBack(let bytes):
            giveBack(bytes)

        case .terminate:
            session.terminate()

        case .close:
            log.notice("The window let go of the session")

            return .letGo

        // A frame this build does not know: a newer window said something new.
        case nil:
            break
        }

        return .goOn
    }

    /// Takes the window's `hello`. With a version in common, the session has a
    /// window from here on, which is told what the shell is to the system. Without
    /// one, the window is told so, and nothing it asked for is carried out: the
    /// session stays as it is, for a window that speaks its version.
    /// Takes a connection's `hello`: it becomes a watcher, when it says it is one,
    /// or else the window, in the place of the one before, which is told so.
    private func greet(_ window: WireHello, on number: Int) -> Step {
        guard let agreement = hello.agreement(with: window) else {
            let close = WireClose.versionMismatch(session: hello, window: window)

            log.error("The window speaks another version of the protocol: \(close.message)")

            return .refuse(close)
        }

        let zutto = window.namedZutto ?? "window-\(number)"

        // A window that keeps others' takes the session only from its own Zutto's
        // window: decided here, at once, whatever it knew when it asked.
        if !agreement.watches, window.keepsOthers == true, let shown = connection, shown.zutto != zutto {
            log.notice("A window that keeps others' was refused: another Zutto's window shows the session")

            return .refuse(.shownByAnotherZutto)
        }

        guard let transport = unGreeted.removeValue(forKey: number) else {
            return .letGo
        }

        if agreement.watches {
            watch(on: transport, number: number)

            return .goOn
        }

        if connection != nil {
            log.notice("Another window connected: the one before is told so")
            endConnection(telling: .replacedByAnotherWindow, isReplaced: true)
        }

        connection = Connection(number: number, transport: transport, agreement: agreement)
        connection?.zutto = zutto
        tellWatchersOfTheWindow()

        log.notice(
            "The window speaks protocol \(window.minVersion) to \(window.version) with \(window.emulator), "
                + "and version \(agreement.version) is spoken"
        )

        // The session says where in its outputs it took this in. From there on
        // they are for this window.
        awaitedWindows += 1
        session.windowTakesPictures(window.takenPictureBytes, isSwiftTerm: window.readsWithSwiftTerm)
        session.windowConnected()
        onEvent(.windowConnected)

        return .goOn
    }

    /// Starts the shell the session was handed when it was started, before any
    /// window: a holder of the catalog's has a shell whether a window comes or not.
    /// Until a window's terminal attaches, which every window of a holder asks for to
    /// be painted, the headless terminal answers every question the shell's programs
    /// ask, as nobody else would.
    ///
    /// - Parameter input: A line the shell is typed once it shows its first prompt,
    ///   as the command that resumes a Claude Code session, or `nil`.
    func startShellOfItsOwn(_ shell: ShellStart, typing input: String? = nil) {
        log.notice("The shell is started by the session itself")
        session.detach()
        start(shell)

        if let input {
            type(input)
        }
    }

    /// Starts the shell, once: a session has one shell, and a second request, as a
    /// window that connected later might send, starts no second one beside it.
    ///
    /// What the window left out is chosen here, on the machine the session runs on
    /// (`HostShell`). The log says which shell that was, and nothing of its
    /// environment.
    private func start(_ start: ShellStart) {
        guard !hasStarted else {
            log.notice("A second start was ignored")

            return
        }

        hasStarted = true

        let shell = HostShell(start, on: host)

        if start.executable == nil {
            log.notice("The window named no shell: \(shell.executable) is started as \(shell.name), in \(shell.directory)")
        }

        session.start(
            executable: shell.executable,
            environment: shell.environment,
            name: shell.name,
            directory: shell.directory
        )

        onEvent(.shellStarted)
    }

    /// The window has shown this many bytes of what it was sent. One that says it
    /// has shown more has shown what it was sent.
    private func giveBack(_ bytes: Int) {
        guard let served = connection else {
            return
        }

        let shown = min(bytes, served.unshown)

        connection?.unshown -= shown
        session.giveBack(shown)
    }
}
