//
//  TerminalForeground.swift
//  Zutto
//

/// What has a tab's terminal in its foreground, as the shell's side last said it:
/// the shell at its prompt, or a program, by its process group on the machine the
/// shell runs on. Such an id is only compared, never asked about on this Mac.
nonisolated enum TerminalForeground: Equatable, Sendable {
    case shell
    case program(Int32)
}
