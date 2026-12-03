//
//  SessionServer.swift
//  Hangar
//

/// The session's end of the session protocol: it reads what a window sends and calls
/// the session side with it, and writes what the session side has for the window.
///
/// ```
/// window ──► transport ──► requests ──► RelaySession
///    ▲                                      │ outputs
///    └────────── transport ◄── frames ◄─────┘
/// ```
///
/// An actor, because both directions run at once and neither may wait for the other:
/// credit has to reach the session while output is on its way out. Nothing here blocks.
/// The requests are carried out one at a time, in the order they were read, so the
/// session is called from one place, as it asks to be.
///
/// It serves one connection, and holds the session for as long as that lasts.
actor SessionServer {
    private let session: RelaySession
    private let transport: any WireTransport

    /// What this side says of itself.
    private let hello: WireHello

    private var reader = WireFrameReader()

    /// Whether the window has said `hello`, which it has to before anything else.
    private var hasWindowHello = false

    /// How many bytes of output were sent to the window and not given back by it yet.
    /// What a window gives back beyond that, it was never sent.
    private var unshown = 0

    init(session: RelaySession, transport: any WireTransport, hello: WireHello = .current) {
        self.session = session
        self.transport = transport
        self.hello = hello
    }

    /// Serves the connection until it ends: the window lets go, the transport ends, or
    /// the window sends what cannot be read. Call it once.
    func run() async {
        send(.hello(hello))

        await withTaskGroup(of: Void.self) { group in
            group.addTask {
                await self.forwardOutputs()
            }

            await readRequests()
            connectionEnded()
        }

        transport.close()
    }

    /// The connection is over, however it ended. The window is gone, so the session
    /// is let go of: its outputs end, and with them the task that forwards them. Once
    /// nothing holds the session, a shell that still runs ends with it.
    ///
    /// A session that outlives its window (issue 57) detaches here and waits for the
    /// next one, and gives back `unshown` for the window that never did.
    private func connectionEnded() {
        session.close()
    }

    // MARK: To the window

    private func forwardOutputs() async {
        for await output in session.outputs {
            forward(output)
        }
    }

    /// Sends one output, all of its frames at once, and settles what of it the window
    /// will not give back.
    private func forward(_ output: RelayOutput) {
        send(.output(output))

        guard case .shellPrinted(let bytes, let read) = output else {
            return
        }

        // The window gives back the bytes it gets. The rest of what the shell printed
        // for them never travels, so nobody else gives it back: a question that was
        // answered here, and everything while the tab has no terminal. It can be less
        // than nothing, when bytes that were held back for an earlier output go out.
        unshown += bytes.count

        if read != bytes.count {
            session.giveBack(read - bytes.count)
        }
    }

    private func send(_ event: SessionEvent) {
        transport.send(WireFrame.encoded(event.frames))
    }

    // MARK: From the window

    /// Reads until the window lets go, the transport ends, also in the middle of a
    /// frame, or something cannot be read. The window is told the last, and why.
    private func readRequests() async {
        for await chunk in transport.received {
            do throws(WireError) {
                for frame in try reader.read(chunk) {
                    guard try take(frame) else {
                        return
                    }
                }
            } catch {
                send(.closed(WireClose(error)))

                return
            }
        }
    }

    /// Carries out what one frame asks for.
    ///
    /// - Returns: Whether the connection goes on.
    private func take(_ frame: WireFrame) throws(WireError) -> Bool {
        let request = try WindowRequest.decode(frame)

        guard hasWindowHello else {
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
        hasWindowHello = true

        guard hello.agreedVersion(with: window) != nil else {
            send(.closed(.versionMismatch(session: hello, window: window)))

            return false
        }

        return true
    }

    /// The window has shown this many bytes of what it was sent.
    private func giveBack(_ bytes: Int) {
        let shown = min(bytes, unshown)

        unshown -= shown
        session.giveBack(shown)
    }
}
