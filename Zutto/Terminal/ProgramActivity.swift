//
//  ProgramActivity.swift
//  Zutto
//

/// What a program says it is doing, when it reports its status through the terminal.
public nonisolated enum ProgramActivity: Equatable, Sendable {
    /// It waits for the person to give it something to do.
    case idle

    case working

    /// It cannot go on until the person answers it: a permission, a question, a sign-in.
    case blocked

    /// It finished what it was asked to do.
    case done

    /// What it was asked to do ended with an error.
    case failed
}
