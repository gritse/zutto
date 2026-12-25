//
//  DoubtfulInput.swift
//  ZuttoEngine
//

/// What was typed or sent just before a tab's connection went, and may not have arrived: its session printed
/// nothing after it, or only so soon after it that the print may have been on its way. If keys and a message are
/// both in doubt, the message is what is told.
public nonisolated enum DoubtfulInput: Hashable, Sendable {
    /// Keys, from the system's keyboard or a screen's own buttons.
    case keys

    /// A message that `TabTerminal.send` handed over, with its text, to put back into the box. It is never sent
    /// again by itself.
    case message(String)
}
