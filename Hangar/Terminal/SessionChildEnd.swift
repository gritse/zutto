//
//  SessionChildEnd.swift
//  Hangar
//

/// How a program that carried the session protocol ended.
nonisolated enum SessionChildEnd: Equatable, Sendable {
    /// It exited, with this status.
    case exited(Int32)

    /// A signal of this number ended it.
    case signalled(Int32)
}
