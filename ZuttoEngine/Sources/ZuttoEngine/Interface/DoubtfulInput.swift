//
//  DoubtfulInput.swift
//  ZuttoEngine
//

/// What was typed just before a tab's connection went, and may not have arrived: its session printed nothing after it,
/// or only so soon after it that the print may have been on its way. A message that may not have arrived is told by
/// itself, `Messages.inDoubt(in:)`.
public nonisolated enum DoubtfulInput: Hashable, Sendable {
    /// Keys, from the system's keyboard or a screen's own buttons.
    case keys
}
