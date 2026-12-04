//
//  SendQueue.swift
//  Hangar
//

/// The bytes that wait to be written to a file descriptor, in the pieces they were
/// sent in. It takes more only while less than its limit waits: once that much does,
/// what is sent is refused, and whoever sends decides what follows from that.
///
/// The limit is on what waits already, and not on what is sent. One send is taken
/// whole whatever its size: a paste goes out in one send and can be larger than any
/// limit, and a peer that reads takes it all the same. A peer that does not read is
/// what the limit is for, and with it the queue stops at the limit and one send more.
///
/// A value. The transport keeps it under its lock.
nonisolated struct SendQueue {
    /// How many bytes may wait before more is refused.
    let limit: Int

    /// How many bytes wait.
    private(set) var count = 0

    /// What was sent, piece by piece. The pieces before `first` were written and
    /// are empty, until they are dropped a good many at a time: taking the first
    /// piece off a long array each time would move all the others.
    private var pieces: [[UInt8]] = []

    /// The first piece that was not written whole.
    private var first = 0

    /// How many bytes of that piece were written.
    private var written = 0

    /// How many written pieces are kept at most before they are dropped.
    private static let keptPieces = 64

    init(limit: Int) {
        self.limit = limit
    }

    var isEmpty: Bool {
        count == 0
    }

    /// What is written next: the rest of the first piece that waits, or `nil` when
    /// nothing does.
    var head: ArraySlice<UInt8>? {
        guard first < pieces.count else {
            return nil
        }

        return pieces[first][written...]
    }

    /// Takes bytes to write after everything that waits, all of them or none.
    ///
    /// - Returns: Whether they were taken. They are not when the limit waits already.
    mutating func append(_ bytes: [UInt8]) -> Bool {
        guard !bytes.isEmpty else {
            return true
        }

        guard count < limit else {
            return false
        }

        pieces.append(bytes)
        count += bytes.count

        return true
    }

    /// This many bytes were written, from the head on. More than waits is all of it.
    mutating func consume(_ bytes: Int) {
        var rest = min(bytes, count)

        count -= rest

        while rest > 0 {
            let left = pieces[first].count - written

            guard rest >= left else {
                written += rest

                break
            }

            rest -= left
            pieces[first] = []
            first += 1
            written = 0
        }

        dropWrittenPieces()
    }

    /// Lets go of the pieces that were written, once all were or a good many are.
    private mutating func dropWrittenPieces() {
        guard first < pieces.count else {
            pieces.removeAll(keepingCapacity: true)
            first = 0

            return
        }

        guard first >= Self.keptPieces else {
            return
        }

        pieces.removeFirst(first)
        first = 0
    }
}
