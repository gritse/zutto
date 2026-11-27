//
//  TabSignal.swift
//  Hangar
//

/// What the dot on a tab says about the program in it. A workspace shows the most urgent
/// signal among its tabs. The cases are in order of urgency, the least urgent first.
nonisolated enum TabSignal: Comparable, Sendable {
    /// Its program waits for the person, and has nothing new to tell.
    case idle

    /// Its program finished what it was asked to do, and the person has not seen that yet.
    case finished

    case working

    /// What its program was asked to do ended with an error the person has not seen yet.
    case failed

    /// Its program cannot go on until the person answers it.
    case needsInput

    /// The signal of a tab that asks for attention.
    init(_ attention: Attention) {
        switch attention {
        case .finished:
            self = .finished

        case .failed:
            self = .failed

        case .needsInput:
            self = .needsInput
        }
    }
}
