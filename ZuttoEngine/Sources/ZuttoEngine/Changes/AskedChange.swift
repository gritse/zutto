//
//  AskedChange.swift
//  ZuttoEngine
//

internal import ZuttoProtocol

/// One thing the person did that was asked of a machine's agent and is not settled:
/// the requests it was made of belong together, and fail as one change.
nonisolated struct AskedChange: Equatable, Sendable {
    let what: FailedChange.What

    /// What it was about, as the list called it when it was asked.
    let label: String?

    /// Its requests that the agent has not answered, by their numbers.
    var open: [Int: CatalogRequest]

    /// Its requests that were given up without an answer, in the order they were
    /// asked: whether they were made after all is known once the machine told its
    /// list again.
    var givenUp: [CatalogRequest] = []

    /// Why it failed: the first reason there was, or `nil` while there is none.
    var why: FailedChange.Why?

    /// The workspace that was asked for with it, by its id in the catalog: when the
    /// change fails and left it without a tab, it is closed again.
    var madeWorkspace: String?

    /// Whether nothing of it is awaited any more.
    var isSettled: Bool {
        open.isEmpty && givenUp.isEmpty
    }
}
