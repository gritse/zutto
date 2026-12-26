//
//  TabDoubt.swift
//  ZuttoEngine
//

/// What may not have arrived in one tab, by the attach it was typed into. A tab can
/// have two attaches in doubt at once: one that was let go of with its screen, whose
/// machine is still asked how it ended, and the one the tab was opened again with.
/// What each of them says comes in either order, and neither takes the other's
/// place: a message of an earlier attach whose verdict comes late does not replace
/// the message of a later one, and is not lost either.
nonisolated struct TabDoubt: Equatable, Sendable {
    /// The message in doubt of each attach that has one.
    private var messages: [Int: String] = [:]

    /// Whether keys are in doubt.
    private var hasKeys = false

    /// What an attach said may not have arrived.
    init(_ input: DoubtfulInput, ofAttach attach: Int) {
        add(input, ofAttach: attach)
    }

    /// One more thing that may not have arrived. An attach has one message in doubt
    /// at most, its last.
    mutating func add(_ input: DoubtfulInput, ofAttach attach: Int) {
        switch input {
        case .keys:
            hasKeys = true

        case .message(let text):
            messages[attach] = text
        }
    }

    /// What a screen is told. A message is what is told when keys are in doubt too,
    /// as it has the text to put back. The messages of two attaches are told as one
    /// text, in the order they were sent, each beginning a line: both are in doubt,
    /// and the interface has one text.
    var input: DoubtfulInput {
        guard !messages.isEmpty else {
            return .keys
        }

        return .message(messages.keys.sorted().compactMap { messages[$0] }.joined(separator: "\n"))
    }
}
