//
//  HeardMarks.swift
//  Zutto
//

/// Which marks of an agent's events this app had since when (`CatalogEvent.mark`), so that it can
/// say which one it had as the last input was made (`CatalogClient.Heard.input`). It is a value,
/// and the moments are those of the clock that stands still while the Mac sleeps.
///
/// Whoever touched the Mac after something was heard saw it, or could have. Where it is in doubt
/// it says the older mark, or none, and an agent that is told of an older one rather tells a phone
/// than not: what is dropped here is always a newer one, never the oldest that may still count.
nonisolated struct HeardMarks: Equatable, Sendable {
    /// How many are kept: more come only while nobody touches the Mac.
    static let most = 64

    private struct Entry: Equatable, Sendable {
        let mark: String
        let since: Duration
    }

    /// Oldest first.
    private var entries: [Entry] = []

    /// The last one it had.
    var last: String? {
        entries.last?.mark
    }

    /// Takes the mark there is, which came at this moment or before.
    mutating func hear(_ mark: String, at moment: Duration) {
        guard mark != last else {
            return
        }

        entries.append(Entry(mark: mark, since: moment))

        if entries.count > Self.most {
            entries.remove(at: 1)
        }
    }

    /// The last mark the app had at a moment, or `nil` when it had none yet.
    func mark(at moment: Duration) -> String? {
        entries.last { $0.since <= moment }?.mark
    }

    /// Forgets the marks no later input can be about.
    mutating func forget(before input: Duration) {
        if let index = entries.lastIndex(where: { $0.since <= input }) {
            entries.removeFirst(index)
        }
    }
}
