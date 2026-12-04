//
//  SessionClient+Connection.swift
//  Hangar
//

// The connection of a client that may be there before it: how the client is handed
// one, and how it is told that its session is gone or never came to be.

extension SessionClient {
    /// Hands the client its connection. What it was told meanwhile goes out, in
    /// order, behind its `hello`.
    ///
    /// A client that was closed or lost meanwhile, or has a connection, closes this
    /// one at once: the tab is gone, and a session that was started for it finds
    /// that it has no window and no shell, and ends.
    ///
    /// - Parameter helloTimeout: How long the session has to say `hello`. One that
    ///   took the connection and says nothing in that time is lost, as one that
    ///   cannot be spoken to. Without a time, the client waits for as long as the
    ///   connection lasts.
    func connect(_ transport: any WireTransport, helloTimeout: Duration? = nil) {
        guard !isClosed, self.transport == nil, state.loss == nil else {
            transport.close()

            return
        }

        self.transport = transport

        // The listener holds the transport, the stream's other end and what the two
        // know about the connection, and never this client: one that is dropped ends them.
        let listener = SessionClientListener(transport: transport, hello: hello, outputs: continuation, state: state)

        for bytes in waiting {
            transport.send(bytes)
        }

        waiting = []

        Task {
            await listener.run()
        }

        if let helloTimeout {
            loseUnlessGreeted(within: helloTimeout)
        }
    }

    /// The session is gone, or never came to be, for this reason, and nobody above
    /// let go of it: `outputs` ends, and `loss` says why. The first loss is the one
    /// that counts. On a client that was closed it does nothing.
    func lose(_ loss: SessionLoss) {
        guard !isClosed else {
            return
        }

        // Recorded first: whoever reads the end of the outputs finds it.
        _ = state.connectionEnded(with: loss)

        waiting = []

        // With a connection, its end is the end of the outputs, which the listener
        // sees to. Without one, nobody else ends them.
        guard let transport else {
            continuation.finish()

            return
        }

        transport.close()
    }

    /// Loses the session as one that cannot be spoken to, should it not have said
    /// `hello` in time: a process that is stopped takes a connection and says nothing.
    private func loseUnlessGreeted(within time: Duration) {
        Task { [weak self, state] in
            do {
                try await Task.sleep(for: time)
            } catch {
                return
            }

            guard !state.hasSessionHello else {
                return
            }

            self?.lose(.protocolError)
        }
    }

    /// This app told the session to end, by its process and not through the
    /// protocol. The session then ends the connection, which is what was asked for:
    /// the log says so as a notice, where an end nobody here asked for is an error.
    func sessionWasToldToEnd() {
        state.sessionWasToldToEnd()
    }
}
