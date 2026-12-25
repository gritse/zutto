//
//  BackgroundTimeHold.swift
//  ZuttoEngine
//

/// What the time the system gave the app that was left is still held for.
nonisolated enum BackgroundTimeHold: Equatable, Sendable {
    /// Nothing: none is held, or it was given back.
    case nothing

    /// The links the app let go of are not closed yet.
    case links

    /// The links are closed, and a machine is still asked how the program of an
    /// attach ended (`TabState.asked`): what is in doubt is known only then.
    case answers
}
