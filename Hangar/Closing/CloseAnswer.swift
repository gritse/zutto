//
//  CloseAnswer.swift
//  Hangar
//

/// What the person answered to a question before closing.
nonisolated enum CloseAnswer: Equatable, Sendable {
    /// Keep what was asked about.
    case keep

    /// Close it.
    case close

    /// End every session of this Mac, and the sessions older Hangars left too: the
    /// box under the question was ticked.
    case closeWithLeftovers
}
