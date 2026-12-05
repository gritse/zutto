//
//  RemotesNotice.swift
//  Hangar
//

/// What the window tells the person about `remotes.json` when something in it is wrong:
/// the file could not be read at all, or parts of it were left out.
nonisolated struct RemotesNotice: Equatable, Sendable {
    /// Why the file could not be read the last time it was, or `nil` when it was.
    var failure: String?

    /// What was left out of the file, each in words that follow "Ignored in
    /// remotes.json:".
    var ignored: [String] = []
}
