//
//  PushRetries.swift
//  Zutto Agent
//

/// When a message that was not taken is tried again: after 5, 15, 30 and 60 seconds, then
/// every two minutes, for ten minutes from the first try. How long the server says to wait
/// comes before that.
nonisolated enum PushRetries {
    static let waits: [Duration] = [.seconds(5), .seconds(15), .seconds(30), .seconds(60)]
    static let lastWait = Duration.seconds(120)

    /// How long after the first try the last one is made.
    static let limit = Duration.seconds(600)

    /// How long to wait for the next try, or `nil` when there is none in the time.
    ///
    /// - Parameters:
    ///   - tries: How many were made.
    ///   - said: How many seconds the server said to wait, if it did.
    ///   - passed: How long ago the first one began.
    static func wait(after tries: Int, said: Int?, passed: Duration) -> Duration? {
        let usual = waits.indices.contains(tries - 1) ? waits[tries - 1] : lastWait

        // A server that says 0 is not asked again in the same moment.
        let wait = said.map { Duration.seconds(max($0, 1)) } ?? usual

        return passed + wait <= limit ? wait : nil
    }
}
