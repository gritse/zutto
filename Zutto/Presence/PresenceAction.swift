//
//  PresenceAction.swift
//  Zutto
//

/// What the window hears of who is at this Mac.
nonisolated enum PresenceAction: Equatable, Sendable {
    /// Somebody is there, said again and again for as long as they are, or nobody is any more,
    /// said once; `nil` while it is not known, right after a sleep.
    /// The last input was `sinceInput` ago, or `nil` when that is not known.
    case found(isSomebodyThere: Bool?, sinceInput: Duration?)
}
