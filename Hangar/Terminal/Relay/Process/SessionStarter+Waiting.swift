//
//  SessionStarter+Waiting.swift
//  Hangar
//

import Darwin
import Foundation

// Waiting for the one line a session says on the pipe once it listens, for a while
// and no longer.

extension SessionStarter {
    /// What the session said on the pipe, or did not.
    enum Said: Sendable {
        case line(String)

        /// The pipe ended without a line: the session is gone.
        case nothing

        case nothingInTime
    }

    /// Reads the first line the session writes on the pipe, or finds that it wrote
    /// none. Nothing waits on the descriptor: it does not block, and `FileHandle`
    /// says when there is something to read. The descriptor is closed afterwards.
    static func firstLine(from descriptor: Int32, within limit: Duration) async -> Said {
        let (pieces, feed) = AsyncStream.makeStream(of: [UInt8].self)
        let handle = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)

        DescriptorFlags.setNonBlocking(descriptor)

        handle.readabilityHandler = { handle in
            var buffer = [UInt8](repeating: 0, count: 512)
            let count = read(descriptor, &buffer, buffer.count)

            if count > 0 {
                feed.yield(Array(buffer[..<count]))

                return
            }

            if count < 0, errno == EAGAIN || errno == EINTR {
                return
            }

            // The end, or a pipe that cannot be read: nothing more comes.
            handle.readabilityHandler = nil
            feed.finish()
        }

        // Whoever still reads the pieces when the time is up finds their end.
        defer {
            handle.readabilityHandler = nil
            feed.finish()
        }

        let said = await TimeLimit.result(within: limit) {
            await line(in: pieces)
        }

        return said ?? .nothingInTime
    }

    /// The first line in what arrives, without its end, or that the pipe ended
    /// before one was whole.
    private static func line(in pieces: AsyncStream<[UInt8]>) async -> Said {
        var line: [UInt8] = []

        for await bytes in pieces {
            line += bytes

            if let end = line.firstIndex(of: UInt8(ascii: "\n")) {
                return .line(String(decoding: line[..<end], as: UTF8.self))
            }
        }

        return .nothing
    }
}
