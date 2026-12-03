//
//  DescriptorTransport.swift
//  Hangar
//

import Darwin
import Foundation
import Synchronization

/// The session protocol's transport over two file descriptors, one to read from and
/// one to write to: the standard input and output of a session process, as that
/// process has them and as the app has their other ends.
///
/// ```
/// send ──► queue ──► writer task ──► descriptor ──► peer
/// received ◄── read handler ◄── descriptor ◄────── peer
/// ```
///
/// Nothing here waits on a descriptor, and no thread of ours is held. Both are set not
/// to block. What arrives is read where `FileHandle` says there is something to read
/// (`DescriptorTransport+Reading.swift`). What is sent is put in a queue and written
/// by one task, which `FileHandle` wakes when a full pipe has room again
/// (`DescriptorTransport+Writing.swift`). What those files use here is not private for
/// that reason alone.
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
/// A socket, where one descriptor is read and written (issue 57), needs an
/// initialiser that duplicates it: the two ends are closed apart here.
nonisolated final class DescriptorTransport: WireTransport {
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
    }

    /// How many bytes one read takes at most.
    static let readSize = 64 << 10

    /// How many reads are made in one call of the handler, before others get a turn.
    static let readsPerCall = 16

    /// How many bytes may wait to be written, unless told otherwise: 16 MiB. One paint
    /// goes out in one send, of a few megabytes with a long scrollback, on top of the
    /// megabyte of output that may be on its way. A limit a paint could reach would
    /// lose a session on a Reattach.
    static let usualSendLimit = 16 << 20

    let received: AsyncStream<[UInt8]>

    /// Feeds `received`.
    let incoming: AsyncStream<[UInt8]>.Continuation

    /// The descriptors as numbers, for the system calls. Each is used only while its
    /// direction is not over, under that direction's lock.
    let readDescriptor: Int32
    let writeDescriptor: Int32

    /// The descriptors as `FileHandle` has them: they say when there is something
    /// to read and room to write, and close the descriptors.
    let reader: FileHandle
    let writer: FileHandle

    let inbox = Mutex(Inbox())
    let outbox: Mutex<Outbox>

    /// Wakes the writer task. One wake waits at most: the task looks at everything
    /// that waits each time.
    let wake: AsyncStream<Void>.Continuation

    let log: @Sendable (String) -> Void

    /// - Parameters:
    ///   - reading: The descriptor the peer's bytes arrive on. The transport owns it
    ///     from here on.
    ///   - writing: The descriptor this end's bytes go out on. The transport owns it
    ///     from here on.
    ///   - sendLimit: How many bytes may wait to be written. A send that does not fit
    ///     loses the connection: the peer has stopped reading.
    ///   - log: Takes what goes wrong, in words for a log.
    init(
        reading: Int32,
        writing: Int32,
        sendLimit: Int = DescriptorTransport.usualSendLimit,
        log: @escaping @Sendable (String) -> Void = { _ in }
    ) {
        let (received, incoming) = AsyncStream.makeStream(of: [UInt8].self)
        let (wakes, wake) = AsyncStream.makeStream(of: Void.self, bufferingPolicy: .bufferingNewest(1))

        self.received = received
        self.incoming = incoming
        self.wake = wake
        self.log = log

        readDescriptor = reading
        writeDescriptor = writing
        reader = FileHandle(fileDescriptor: reading, closeOnDealloc: true)
        writer = FileHandle(fileDescriptor: writing, closeOnDealloc: true)
        outbox = Mutex(Outbox(queue: SendQueue(limit: sendLimit)))

        if !DescriptorFlags.setNonBlocking(reading) || !DescriptorFlags.setNonBlocking(writing) {
            log("A descriptor of the connection could not be set not to block: \(String(cString: strerror(errno)))")
        }

        // Without this, writing to a peer that is gone ends this process.
        if !DescriptorFlags.setNoSigPipe(writing) {
            log("A descriptor of the connection could not be kept from raising SIGPIPE: \(String(cString: strerror(errno)))")
        }

        startReading()

        Task {
            await self.write(whenWoken: wakes)
        }
    }

    /// Ends the connection from this end. What was sent before is still written, and
    /// then the descriptor is closed, which the peer reads as the end. Nothing more
    /// is received from here on, and `received` ends at once.
    func close() {
        stopReading()

        outbox.withLock { $0.isClosing = true }
        wake.yield()
    }

    /// Returns once nothing waits to be written any more, or the connection is lost.
    /// A process that is about to exit waits for it, so that its last words leave.
    func drained() async {
        await withCheckedContinuation { continuation in
            let isDrained = outbox.withLock { outbox in
                guard !outbox.queue.isEmpty, !outbox.isOver else {
                    return true
                }

                outbox.waiting.append(continuation)

                return false
            }

            if isDrained {
                continuation.resume()
            }
        }
    }

    /// Gives up what waits to be written: the connection is lost from this end, in
    /// both directions. Nothing more is read, what waits is dropped, and the writer
    /// task closes the descriptor.
    func cut() {
        stopReading()

        outbox.withLock { $0.isOver = true }
        wake.yield()
    }
}
