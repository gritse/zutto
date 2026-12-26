//
//  PreviewOutcome.swift
//  ZuttoEngine
//

/// What a machine does that the person adds in a made-up store, to walk from the form to the list.
public nonisolated enum PreviewOutcome: Sendable {
    /// It is connected a moment later, with one workspace: its host key counts as one the person trusted before.
    case connects

    /// It is being connected to, and stays so.
    case staysConnecting

    /// It shows its host key, and connects once `trust(_:)` was called with the question: as every real machine does
    /// that is added for the first time.
    case asksForHostKey

    /// It shows its host key, and once that is trusted refuses this phone's key.
    case refusesKey
}
