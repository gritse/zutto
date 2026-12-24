//
//  Arrivals.swift
//  Zutto
//

internal import Synchronization

/// A program's output between the connection, which puts it in, and the one reader,
/// which takes it out when it asks for more. It says when it is full and when there is
/// room again, so that the connection reads from the machine no faster than the
/// reader reads here: the machine is held back, and this side's memory stays small.
final class Arrivals: Sendable {
    /// From here on the connection stops reading the program's output.
    static let full = 1 << 20

    /// Below this it reads again.
    static let room = 1 << 18

    private enum Taken {
        case chunk([UInt8])
        case end
        case later
    }

    private struct Kept {
        var chunks: [[UInt8]] = []
        var bytes = 0
        var isFinished = false
        var isAskedForRoom = false
        var reader: CheckedContinuation<[UInt8]?, Never>?
        var whenRoom: (@Sendable () -> Void)?
    }

    private let kept = Mutex(Kept())

    /// What is called, on any thread, when a full buffer has room again.
    func whenRoom(_ tell: @escaping @Sendable () -> Void) {
        kept.withLock { $0.whenRoom = tell }
    }

    /// Bytes of the program's output. After the end they are dropped.
    func append(_ chunk: [UInt8]) {
        let reader = kept.withLock { kept -> CheckedContinuation<[UInt8]?, Never>? in
            guard !kept.isFinished, !chunk.isEmpty else {
                return nil
            }

            if let reader = kept.reader {
                kept.reader = nil

                return reader
            }

            kept.chunks.append(chunk)
            kept.bytes += chunk.count

            return nil
        }

        reader?.resume(returning: chunk)
    }

    /// The output ended, or nobody reads it any more. What is kept is still handed
    /// out when the output ended by itself.
    func finish() {
        let reader = kept.withLock { kept -> CheckedContinuation<[UInt8]?, Never>? in
            defer { kept.reader = nil }

            kept.isFinished = true

            return kept.reader
        }

        reader?.resume(returning: nil)
    }

    /// Nobody reads any more: what is kept goes, and what comes is dropped. A
    /// connection that had stopped reading for a full buffer is told that there is
    /// room, as the rest has to be read all the same: the program's status comes
    /// behind it, and a program whose output nobody takes never ends.
    func stop() {
        let tell = kept.withLock { kept -> (@Sendable () -> Void)? in
            defer { kept.isAskedForRoom = false }

            kept.chunks = []
            kept.bytes = 0

            return kept.isAskedForRoom ? kept.whenRoom : nil
        }

        finish()
        tell?()
    }

    /// Whether the connection should stop reading for now. Once it said yes, `whenRoom`
    /// is called when there is room again.
    func isFull() -> Bool {
        kept.withLock { kept in
            guard kept.bytes >= Self.full, !kept.isFinished else {
                return false
            }

            kept.isAskedForRoom = true

            return true
        }
    }

    /// The next chunk, waited for, or `nil` at the end. One reader asks, one chunk at
    /// a time.
    func next() async -> [UInt8]? {
        await withTaskCancellationHandler {
            await withCheckedContinuation { reader in
                let (taken, tell) = kept.withLock { kept -> (Taken, (@Sendable () -> Void)?) in
                    guard !kept.chunks.isEmpty else {
                        if kept.isFinished {
                            return (.end, nil)
                        }

                        kept.reader = reader

                        return (.later, nil)
                    }

                    let chunk = kept.chunks.removeFirst()

                    kept.bytes -= chunk.count

                    guard kept.isAskedForRoom, kept.bytes < Self.room else {
                        return (.chunk(chunk), nil)
                    }

                    kept.isAskedForRoom = false

                    return (.chunk(chunk), kept.whenRoom)
                }

                switch taken {
                case .chunk(let chunk): reader.resume(returning: chunk)
                case .end: reader.resume(returning: nil)
                case .later: break
                }

                tell?()
            }
        } onCancel: {
            stop()
        }
    }
}
