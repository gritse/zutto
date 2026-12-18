//
//  SessionRenewals.swift
//  Zutto Agent
//

/// The sessions from before an update an agent starts again under its own program,
/// one at a time (`CatalogKeeper+Renewing.swift`): the task that does it, and the
/// session it is at.
@MainActor
struct SessionRenewals {
    var task: Task<Void, Never>?

    /// The id of the session whose old holder is being ended and its new one started,
    /// or `nil` between two.
    var current: String?

    /// Stops what is left of it: the session it is at ends as it would, and is not
    /// started again.
    mutating func cancel() {
        task?.cancel()
        task = nil
    }
}
