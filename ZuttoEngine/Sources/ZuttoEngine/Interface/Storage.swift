//
//  Storage.swift
//  ZuttoEngine
//

/// Whether the list of machines is kept on this phone.
public nonisolated enum Storage: Hashable, Sendable {
    case ready

    /// As shown for this run; written at the next change that can be.
    case notSaved

    /// The phone does not hand the list out now, and it may be whole: no machine is
    /// shown, and `add`, `change` and `trust` do nothing. It is read again each time
    /// the app is in front, and by `startOver()`, which sets nothing aside for this.
    case notReadableNow

    /// The list is there and is broken, or a newer app's: no machine is shown, and
    /// `add`, `change` and `trust` do nothing until `startOver()`.
    case unreadable(isFromANewerApp: Bool)
}
