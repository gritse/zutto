//
//  Unreadable.swift
//  ZuttoEngine
//

/// Why a kept file that is there was not read.
nonisolated enum Unreadable: Equatable, Sendable {
    /// The system did not hand it out now. It is read again when the app is in front.
    case closed

    /// It is not what this app wrote.
    case broken

    /// A newer app wrote it.
    case newer
}
