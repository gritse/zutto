//
//  Attention.swift
//  Zutto
//

/// Why a tab asks for attention. The cases are in order of urgency, the least urgent first.
public nonisolated enum Attention: Comparable, Sendable {
    /// Its program finished what it was asked to do.
    case finished

    /// What its program was asked to do ended with an error.
    case failed

    /// Its program cannot go on until the person answers it.
    case needsInput

    /// Whether having the tab in front answers it. A program that finished or failed has
    /// told its news once the person has seen the tab. One that needs input goes on
    /// waiting, so its tab goes on asking until the program moves on.
    public var endsWhenSeen: Bool {
        self != .needsInput
    }

    /// What a program that started doing `activity` asks for, or `nil` when it asks for
    /// nothing.
    public init?(_ activity: ProgramActivity) {
        switch activity {
        case .idle, .working:
            return nil

        case .blocked:
            self = .needsInput

        case .done:
            self = .finished

        case .failed:
            self = .failed
        }
    }
}
