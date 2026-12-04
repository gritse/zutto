//
//  SessionServer+Requests.swift
//  Hangar
//

// What a window sends, read and carried out: one frame at a time, in the order they
// came, so the session is called from one place.

extension SessionServer {
    /// Reads until the window lets go, the transport ends, also in the middle of a
    /// frame, or something cannot be read. The window is told the last, and why.
    /// The log says which it was.
    func readRequests() async {
        for await chunk in transport.received {
            do throws(WireError) {
                for frame in try connection.reader.read(chunk) {
                    guard try take(frame) else {
                        return
                    }
                }
            } catch {
                log.error("The window sent what cannot be read: \(error.message)")
                send(.closed(WireClose(error)))

                return
            }
        }

        // The transport ended without a word from the window. Inside a frame, the
        // window went in the middle of writing, as an app that crashes does.
        guard connection.reader.isBetweenFrames else {
            log.error("The connection to the window was cut in the middle of a frame")

            return
        }

        log.notice("The connection to the window ended")
    }

    /// Carries out what one frame asks for.
    ///
    /// - Returns: Whether the connection goes on.
    private func take(_ frame: WireFrame) throws(WireError) -> Bool {
        let request = try WindowRequest.decode(frame)

        guard connection.hasWindowHello else {
            guard case .hello(let window) = request else {
                throw .helloExpected
            }

            return greet(window)
        }

        switch request {
        case .hello:
            throw .helloRepeated

        case .start(let start):
            session.start(
                executable: start.executable,
                environment: start.environment,
                name: start.name,
                directory: start.directory
            )

        case .write(let bytes):
            session.write(bytes[...])

        case .resize(let size):
            session.resize(to: size)

        case .restyle(let colors):
            session.restyle(colors)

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

            return false

        // A frame this build does not know: a newer window said something new.
        case nil:
            break
        }

        return true
    }

    /// Takes the window's `hello`.
    ///
    /// - Returns: Whether the two have a version in common. If not, the window is
    ///   told so, and nothing it asked for is carried out.
    private func greet(_ window: WireHello) -> Bool {
        connection.hasWindowHello = true

        guard let version = hello.agreedVersion(with: window) else {
            let close = WireClose.versionMismatch(session: hello, window: window)

            log.error("The window speaks another version of the protocol: \(close.message)")
            send(.closed(close))

            return false
        }

        log.notice("The window speaks protocol \(window.minVersion) to \(window.version) with \(window.emulator), and version \(version) is spoken")

        return true
    }

    /// The window has shown this many bytes of what it was sent. One that says it
    /// has shown more has shown what it was sent.
    private func giveBack(_ bytes: Int) {
        let shown = min(bytes, connection.unshown)

        connection.unshown -= shown
        session.giveBack(shown)
    }
}
