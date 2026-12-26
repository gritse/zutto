//
//  FailedChanges.swift
//  ZuttoEngine
//

public import Foundation

/// The changes that failed, as one value for one notice.
public nonisolated struct FailedChanges: Hashable, Sendable, Identifiable {
    /// Oldest first; one for each thing the person did, not for each request that was made of it.
    public let changes: [FailedChange]

    /// Its first change's: no two values of a run have the same. The engine makes none without a change.
    public var id: Int {
        changes.first?.id ?? 0
    }

    /// A sentence for it, in the app's language: the one change's, or how many there are.
    public var explanation: LocalizedStringResource {
        if changes.count == 1, let change = changes.first {
            return change.explanation
        }

        guard !changes.isEmpty else {
            return .engine("No change failed.")
        }

        let count = changes.count

        return .engine("\(count) changes were not made.")
    }

    public init(_ changes: [FailedChange]) {
        self.changes = changes
    }
}
