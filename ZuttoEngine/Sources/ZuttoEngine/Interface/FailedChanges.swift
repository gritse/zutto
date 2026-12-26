//
//  FailedChanges.swift
//  ZuttoEngine
//

public import Foundation

/// The changes that failed, as one value for one notice.
public nonisolated struct FailedChanges: Hashable, Sendable {
    /// Oldest first; one for each thing the person did, not for each request that was made of it.
    public let changes: [FailedChange]

    /// A sentence for it, in the app's language: the one change's, or how many there are.
    public var explanation: LocalizedStringResource {
        if changes.count == 1, let change = changes.first {
            return change.explanation
        }

        let count = changes.count

        return .engine("\(count) changes were not made.")
    }

    public init(_ changes: [FailedChange]) {
        self.changes = changes
    }
}
