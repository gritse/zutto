//
//  DescriptorTransport.swift
//  Zutto
//

import Foundation
import Synchronization

/// The session protocol's transport over two file descriptors, one to read from and
/// one to write to: the two halves of a connection over a session's socket, or the
/// standard input and output of a program that carries the protocol, as that program
/// has them and as whoever started it has their other ends.
///
/// ```
/// send ──► queue ──► writer task ──► descriptor ──► peer
/// received ◄── read handler ◄── descriptor ◄────── peer
/// ```
///
/// Nothing here waits on a descriptor, and no thread of ours is held. Both are set not
/// to block. What arrives is read where a watch on the descriptor says there is
/// something to read (`DescriptorWatch`, `DescriptorTransport+Reading.swift`). What
/// is sent is put in a queue (`DescriptorTransport+Sending.swift`) and written by one
/// task, which a watch wakes when a full pipe has room again
/// (`DescriptorTransport+Writing.swift`). What those files use here is not private
/// for that reason alone.
///
/// It owns both descriptors, and closes each once: the one it reads from when reading
/// is over, and the one it writes to in the writer task alone.
///
/// The writer task holds the transport until writing is over, which is when the
/// connection was closed and what waited is written, or when it is lost. So whoever
/// holds a transport closes it: `SessionClient` in `close` and when it goes,
/// `SessionServer` at the end of `run`. One that is dropped without that keeps its
/// descriptors and its task.
///
/// A socket is one descriptor that is read and written. Its transport reads from
/// that one and writes to a duplicate (`init(socket:)`), so that the two directions
/// are closed apart here as with two pipes: the peer reads the end once both are
/// closed, which is after what waited was written.
public nonisolated final class DescriptorTransport: WireTransport {
    /// What waits to be written, and what is known about writing.
    struct Outbox {
        var queue: SendQueue

        /// Whether this end closed the connection: what waits is still written, and
        /// nothing more is taken.
        var isClosing = false

        /// Whether writing is over: the descriptor is closed, or about to be. Nothing
        /// is written from then on, and nothing waits.
        var isOver = false

        /// Who waits for the queue to be empty.
        var waiting: [CheckedContinuation<Void, Never>] = []
    }

    /// What is known about reading, and where it reads to.
    struct Inbox {
        /// Whether reading is over: the descriptor is closed, or about to be.
        var isOver = false

        /// Where one read puts its bytes, before they are handed on.
        var scratch = [UInt8](repeating: 0, count: DescriptorTransport.readSize)

        /// How many bytes it may still read: reading stops once they are read.
        var left: Int
    }

    /// How many bytes one read takes at most.
    static let readSize = 64 << 10

    /// How many reads are made in one call of the handler, before others get a turn.
    static let readsPerCall = 16

    /// How many bytes may wait to be written before more is refused, unless told
    /// otherwise: 16 MiB. A peer that reads never lets that much wait: a paint is a
    /// few megabytes with a long scrollback, and a megabyte of output may be on its
    /// way beside it. One send is taken whatever its size (`SendQueue`), so a paste
    /// of more than this does not lose the session either.
    public static let usualSendLimit = 16 << 20

    public let received: AsyncStream<[UInt8]>

    /// Feeds `received`.
    let incoming: AsyncStream<[UInt8]>.Continuation

    /// The descriptors as numbers, for the system calls. Each is used only while its
    /// direction is not over, under that direction's lock.
    let readDescriptor: Int32
    let writeDescriptor: Int32

    /// The watches on the descriptors: they say when there is something to read
    /// and room to write, and close the descriptors.
    let reader: DescriptorWatch
    let writer: DescriptorWatch

    let inbox: Mutex<Inbox>
    let outbox: Mutex<Outbox>

    /// Wakes the writer task. One wake waits at most: the task looks at everything
    /// that waits each time.
    let wake: AsyncStream<Void>.Continuation

    let log: SessionLog

    /// - Parameters:
    ///   - reading: The descriptor the peer's bytes arrive on. The transport owns it
    ///     from here on.
    ///   - writing: The descriptor this end's bytes go out on. The transport owns it
    ///     from here on.
    ///   - sendLimit: How many bytes may wait to be written before more is refused. A
    ///     send that is refused loses the connection: the peer has stopped reading.
    ///   - readLimit: How many bytes are read at most, in all: once they are, reading
    ///     ends, as at the peer's end, so that what is read and not taken yet can
    ///     grow no further, however long the reader waits. None by default.
    ///   - log: Takes what goes wrong with the connection.
    public init(
        reading: Int32,
        writing: Int32,
        sendLimit: Int = DescriptorTransport.usualSendLimit,
        readLimit: Int = .max,
        log: SessionLog = .none
    ) {
        let (received, incoming) = AsyncStream.makeStream(of: [UInt8].self)
        let (wakes, wake) = AsyncStream.makeStream(of: Void.self, bufferingPolicy: .bufferingNewest(1))

        self.received = received
        self.incoming = incoming
        self.wake = wake
        self.log = log

        readDescriptor = reading
        writeDescriptor = writing
        reader = DescriptorWatch(reading)
        writer = DescriptorWatch(writing)
        outbox = Mutex(Outbox(queue: SendQueue(limit: sendLimit)))
        inbox = Mutex(Inbox(left: max(readLimit, 0)))

        if !DescriptorFlags.setNonBlocking(reading) || !DescriptorFlags.setNonBlocking(writing) {
            log.error("A descriptor of the connection could not be set not to block: \(String(cString: strerror(errno)))")
        }

        // Without this, writing to a peer that is gone ends this process.
        if !DescriptorFlags.setNoSigPipe(writing) {
            log.error("A descriptor of the connection could not be kept from raising SIGPIPE: \(String(cString: strerror(errno)))")
        }

        startReading()

        Task {
            await self.write(whenWoken: wakes)
        }
    }

    /// A transport over one socket, which is read and written.
    ///
    /// The transport owns the descriptor from here on, also when this fails: it is
    /// closed then.
    ///
    /// - Parameter socket: A connected socket, closed when a program is started.
    /// - Returns: `nil` when the descriptor could not be duplicated, which the log says.
    public convenience init?(
        socket: Int32,
        sendLimit: Int = DescriptorTransport.usualSendLimit,
        log: SessionLog = .none
    ) {
        let writing = fcntl(socket, F_DUPFD_CLOEXEC, Self.lowestDuplicate)

        guard writing >= 0 else {
            log.error("A connection's descriptor could not be duplicated: \(String(cString: strerror(errno)))")
            Platform.close(socket)

            return nil
        }

        self.init(reading: socket, writing: writing, sendLimit: sendLimit, log: log)
    }

    /// The lowest number the duplicate of a socket gets: above the standard three,
    /// also when one of those is closed.
    private static let lowestDuplicate: Int32 = 3

    /// Ends the connection from this end. What was sent before is still written, and
    /// then the descriptor is closed, which the peer reads as the end. Nothing more
    /// is received from here on, and `received` ends at once.
    public func close() {
        stopReading()

        outbox.withLock { $0.isClosing = true }
        wake.yield()
    }
}
