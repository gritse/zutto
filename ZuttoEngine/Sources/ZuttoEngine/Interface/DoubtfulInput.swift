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
    ///
    /// The text can be that of two messages, each beginning a line, in the order they were sent: one sent right
    /// before the tab's screen was closed and one sent after it was opened again, when neither is known to have
    /// arrived. The first of them is found out up to seven seconds after its screen was closed, so it can come
    /// after the second was told.
    case message(String)
}
