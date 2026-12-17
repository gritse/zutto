//
//  SessionPlace.swift
//  Zutto
//

/// Where a tab's session runs: on this Mac, or on a machine the person listed.
///
/// Whoever has a tab find its session again says which, every time: nothing takes
/// "this Mac" for granted. A machine travels as the machine itself, with its checked
/// destination, and never as a text.
nonisolated enum SessionPlace: Equatable, Sendable {
    case thisMac
    case machine(RemoteMachine)
}
