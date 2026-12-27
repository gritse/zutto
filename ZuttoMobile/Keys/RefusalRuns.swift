//
//  RefusalRuns.swift
//  Zutto
//

/// The runs of refused keys: a key that is held, or typed on and on, is one, and not a
/// vibration for each.
struct RefusalRuns: Equatable {
    /// How long nothing was refused before the next key begins another run.
    static let pause = Duration.seconds(1)

    /// How many there were.
    private(set) var count = 0

    private var last: ContinuousClock.Instant?

    /// A key was refused.
    mutating func note(at now: ContinuousClock.Instant = .now) {
        if last.map({ now - $0 >= Self.pause }) ?? true {
            count += 1
        }

        last = now
    }
}
