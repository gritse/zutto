//
//  Throttle.swift
//  Hangar
//

/// Lets something happen once per key in a stretch of time. Asking again for the same key
/// before the stretch is over is refused, so a burst of requests ends in one. Other keys
/// are not held back by it.
nonisolated struct Throttle<Key: Hashable> {
    private let interval: Duration

    /// When each key last went ahead.
    private var lastAllowed: [Key: ContinuousClock.Instant] = [:]

    init(interval: Duration) {
        self.interval = interval
    }

    /// Whether the key may go ahead at `now`. When it may, its stretch starts over.
    mutating func allows(_ key: Key, at now: ContinuousClock.Instant = .now) -> Bool {
        if let last = lastAllowed[key], now - last < interval {
            return false
        }

        lastAllowed[key] = now

        return true
    }

    /// Forgets the key, so that it may go ahead at once the next time.
    mutating func forget(_ key: Key) {
        lastAllowed[key] = nil
    }
}
