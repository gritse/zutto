//
//  WireTransport.swift
//  Hangar
//

/// What carries the session protocol's bytes between a window and a session: one end
/// of a connection, as the code on that end sees it. For a session in a process of
/// its own it is a connection over that session's socket, or the standard input and
/// output of a program that passes the bytes on (`DescriptorTransport`). Tests also
/// use a pipe in memory.
///
/// It knows nothing of frames: it hands on bytes, in order.
public nonisolated protocol WireTransport: Sendable {
    /// What the other end sent, in chunks that are cut anywhere. It ends when either
    /// end closed the connection. One reader takes it.
    var received: AsyncStream<[UInt8]> { get }

    /// Hands bytes to the other end, whole and in the order of the calls. It never
    /// waits, so it can be called from the main actor: a transport that writes to a
    /// file descriptor queues, and writes from a task of its own. What is sent after
    /// the end is dropped.
    func send(_ bytes: [UInt8])

    /// Ends the connection from this end. What was sent before still arrives.
    func close()

    /// Returns once nothing that was sent waits to leave this end any more, or the
    /// connection is lost. A process that is about to exit waits for it, so that its
    /// last words leave.
    func drained() async
}
