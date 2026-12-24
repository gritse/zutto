//
//  SessionClient+Connection.swift
//  Zutto
//

import ZuttoProtocol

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
    /// - Parameters:
    ///   - helloTimeout: How long the session has to say `hello`. One that took the
    ///     connection and says nothing in that time is lost. Without a time, the
    ///     client waits for as long as the connection lasts.
    ///   - timeoutLoss: What the session is lost as then. On this Mac a session
    ///     that says nothing cannot be spoken to. Over a link to another machine it
    ///     may only be slow, and is not answering: closing the tab must not end a
    ///     session for that.
    ///   - helloTimedOut: Called when the session is lost for saying no `hello` in
    ///     time, for whoever made the connection and can do something about what
    ///     carried it.
    ///   - silentEnd: Asked when the connection ends without a word, for what the
    ///     tab has lost, with whether the session had said `hello`. Whoever started
    ///     a program to carry the connection knows more than the bytes say: how
    ///     that program ended. It is not asked when the window had let go. Without
    ///     it, the end is taken as the end of a session on this Mac. It is asked on
    ///     the main actor, though the connection is read off it: what it does about
    ///     the end, as putting what carried the connection in doubt, it does where
    ///     everything else that uses the same is.
    public func connect(
        _ transport: any WireTransport,
        helloTimeout: Duration? = nil,
        timeoutLoss: SessionLoss = .protocolError,
        helloTimedOut: (@MainActor @Sendable () -> Void)? = nil,
        silentEnd: (@MainActor @Sendable (_ greeted: Bool) async -> SessionLoss)? = nil
    ) {
        guard !isClosed, self.transport == nil, state.loss == nil else {
            transport.close()

            return
        }

        self.transport = transport

        // The listener holds the transport, the stream's other end and what the two
        // know about the connection, and never this client: one that is dropped ends them.
        let listener = SessionClientListener(
            transport: transport,
            hello: hello,
            outputs: continuation,
            state: state,
            silentEnd: silentEnd
        )

        for bytes in waiting {
            transport.send(bytes)
        }

        waiting = []

        Task {
            await listener.run()
        }

        if let helloTimeout {
            loseUnlessGreeted(within: helloTimeout, as: timeoutLoss, then: helloTimedOut)
        }
    }

    /// The session is gone, or never came to be, for this reason, and nobody above
    /// let go of it: `outputs` ends, and `loss` says why. The first loss is the one
    /// that counts. On a client that was closed it does nothing.
    public func lose(_ loss: SessionLoss) {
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

    /// Loses the session, should it not have said `hello` in time: a process that
    /// is stopped takes a connection and says nothing.
    private func loseUnlessGreeted(within time: Duration, as loss: SessionLoss, then tell: (@MainActor @Sendable () -> Void)?) {
        Task { [weak self, state] in
            do {
                try await Task.sleep(for: time)
            } catch {
                return
            }

            guard !state.hasSessionHello else {
                return
            }

            // Only a client that still waited is told of: one that was closed or
            // lost meanwhile has nothing to say about its connection.
            guard let self, !isClosed, state.loss == nil else {
                return
            }

            lose(loss)
            tell?()
        }
    }

    /// This app told the session to end, by its process and not through the
    /// protocol. The session then ends the connection, which is what was asked for:
    /// the log says so as a notice, where an end nobody here asked for is an error.
    public func sessionWasToldToEnd() {
        state.sessionWasToldToEnd()
    }
}
