//
//  TabSignal.swift
//  Zutto
//

/// What the dot on a tab says about the program in it. A workspace shows the most urgent
/// signal among its tabs. The cases are in order of urgency, the least urgent first.
public nonisolated enum TabSignal: Comparable, Sendable {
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

    /// The signal of a tab whose program reports this status: why it asks for
    /// attention, or else whether it is at work. `nil` while no program reports one.
    ///
    /// - Parameter outcomeWasSeen: Whether the person had the tab in front of them
    ///   since its program finished or failed: it is idle again then. A program that
    ///   needs input goes on asking.
    public init?(_ status: ProgramStatus?, outcomeWasSeen: Bool) {
        guard let status else {
            return nil
        }

        if let attention = Attention(status.activity), !(attention.endsWhenSeen && outcomeWasSeen) {
            self.init(attention)

            return
        }

        self = status.activity == .working ? .working : .idle
    }
}
