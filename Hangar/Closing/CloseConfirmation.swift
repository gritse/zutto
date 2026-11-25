//
//  CloseConfirmation.swift
//  Hangar
//

/// A question waiting for an answer: close this although something is still running in it?
nonisolated struct CloseConfirmation: Equatable, Sendable {
    let target: CloseTarget

    /// The names of the processes that are still running in the target. Never empty.
    let processNames: [String]
}
