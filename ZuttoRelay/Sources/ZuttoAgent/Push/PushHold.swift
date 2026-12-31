//
//  PushHold.swift
//  Zutto Agent
//

/// What keeps one message back from one phone: the apps that hold it now, and from when on it is
/// free once the last of them stopped.
///
/// It is kept while the need stands, from its beginning on, so that somebody who leaves while it
/// is still waited for has the while of `CatalogPushRules.settle` to come back in, too.
nonisolated struct PushHold: Equatable, Sendable {
    /// The apps that hold it, with until when each does if it says nothing more.
    private(set) var apps: [String: Int] = [:]

    /// From when on it is free, as no app holds it any more, or `nil` when none ever did.
    private(set) var freed: Int?

    /// When the last of them stopped, for the log.
    private(set) var stopped: Int?

    var isHeld: Bool {
        !apps.isEmpty
    }

    /// The moment it is free if nobody says anything more, or `nil` when nothing ever held it.
    ///
    /// - Parameter settle: How long after the last app stopped holding it.
    func free(settle: Int) -> Int? {
        apps.values.max().map { $0 + settle } ?? freed
    }

    /// Takes that time went by: an app that would hold it until a moment that is over stopped
    /// then, whenever that is looked at.
    mutating func pass(to now: Int, settle: Int) {
        guard let last = apps.values.max() else {
            return
        }

        apps = apps.filter { $0.value > now }

        if apps.isEmpty {
            stopped = last
            freed = last + settle
        }
    }

    /// Takes who holds it now. Those that did and do no more stopped at this moment, as they said
    /// something else, or were told of by their connection.
    ///
    /// - Parameter settle: How long after that it is free, by the app that stopped.
    mutating func take(_ holding: [String: Int], at now: Int, settle: (_ app: String) -> Int) {
        if holding.isEmpty, let longest = apps.keys.map(settle).max() {
            stopped = now
            freed = now + longest
        }

        apps = holding
    }
}
