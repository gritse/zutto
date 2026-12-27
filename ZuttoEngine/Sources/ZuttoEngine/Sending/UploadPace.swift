//
//  UploadPace.swift
//  ZuttoEngine
//

/// How much of a file is on its way at once. It goes over the connection of the
/// terminal, whose keys wait behind it: on a slow line all of it at once would hold them
/// for as long as the file takes, up to where the machine is thought to be gone.
///
/// Each piece is waited for until the machine answered behind it. What that took is held
/// against the fastest answer, as one from far away is no sign of a slow line.
nonisolated struct UploadPace: Equatable {
    /// How many bytes go next.
    private(set) var size = smallest

    private var fastest: Duration?

    /// A key waits an eighth of a second for it at 1 Mbit/s.
    static let smallest = 16 * 1024
    static let largest = 256 * 1024

    /// The machine answered so long after a piece was handed over. The first time it is
    /// asked with nothing sent, which says how far away it is.
    mutating func took(_ time: Duration) {
        guard let fastest else {
            fastest = time

            return
        }

        self.fastest = min(fastest, time)

        let wait = time - min(fastest, time)

        if wait < .milliseconds(100) {
            size = min(size * 2, Self.largest)
        } else if wait > .milliseconds(400) {
            size = max(size / 2, Self.smallest)
        }
    }
}
