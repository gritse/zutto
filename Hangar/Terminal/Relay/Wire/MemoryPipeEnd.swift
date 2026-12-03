//
//  MemoryPipeEnd.swift
//  Hangar
//

/// One end of a connection inside the app: what one end sends is what the other
/// receives, chunk by chunk, without a file descriptor in between. It is how a window
/// speaks the session protocol to a session that runs in the same process.
///
/// A value: it is the two streams' ends and nothing else, and a copy of it is the same
/// end of the same connection.
///
/// Nothing bounds what is on its way here, on purpose: a stream that holds only so
/// much drops what does not fit, and does not make the sender wait. The protocol
/// bounds it: output by the credit the window gives back, a megabyte and the read that
/// went past it, and a paint by being one per attach. What is typed and pasted was not
/// bounded before either (`LocalProcess.send`).
nonisolated struct MemoryPipeEnd: WireTransport {
    let received: AsyncStream<[UInt8]>

    /// Feeds `received`.
    private let incoming: AsyncStream<[UInt8]>.Continuation

    /// Feeds what the other end receives.
    private let outgoing: AsyncStream<[UInt8]>.Continuation

    private init(
        received: AsyncStream<[UInt8]>,
        incoming: AsyncStream<[UInt8]>.Continuation,
        outgoing: AsyncStream<[UInt8]>.Continuation
    ) {
        self.received = received
        self.incoming = incoming
        self.outgoing = outgoing
    }

    /// The two ends of one connection.
    static func pair() -> (MemoryPipeEnd, MemoryPipeEnd) {
        let (first, toFirst) = AsyncStream.makeStream(of: [UInt8].self)
        let (second, toSecond) = AsyncStream.makeStream(of: [UInt8].self)

        return (
            MemoryPipeEnd(received: first, incoming: toFirst, outgoing: toSecond),
            MemoryPipeEnd(received: second, incoming: toSecond, outgoing: toFirst)
        )
    }

    func send(_ bytes: [UInt8]) {
        guard !bytes.isEmpty else {
            return
        }

        outgoing.yield(bytes)
    }

    /// Ends both directions. The other end still receives what was sent before, and
    /// then its stream ends, as this one's does.
    func close() {
        outgoing.finish()
        incoming.finish()
    }
}
