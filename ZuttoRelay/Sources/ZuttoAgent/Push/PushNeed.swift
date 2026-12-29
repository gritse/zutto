//
//  PushNeed.swift
//  Zutto Agent
//

/// One thing a phone may be told: that a record of the program in a session went into a
/// state, at a moment. The same state that begins again, however soon, is another need,
/// as its moment is another: two questions in a row are two.
nonisolated struct PushNeed: Hashable, Sendable {
    /// A state a phone can ask to be told of, by its name in a record, the most urgent
    /// first: of a session a phone is told one thing at a time, in this order.
    enum State: String, CaseIterable, Sendable {
        case blocked
        case error
        case done

        /// Whether this one is told before the other.
        func comes(before other: State) -> Bool {
            place < other.place
        }

        private var place: Int {
            switch self {
            case .blocked: 0
            case .error: 1
            case .done: 2
            }
        }
    }

    /// The session, by its id in the catalog.
    let session: String

    /// Which of the program's records it is; empty for the program's own.
    let record: String

    let state: State

    /// When the state began, in milliseconds since 1970, by this machine's clock.
    let began: Int
}
