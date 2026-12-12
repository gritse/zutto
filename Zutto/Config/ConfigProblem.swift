//
//  ConfigProblem.swift
//  Zutto
//

/// Something in a config file that Zutto cannot use, on one line of it, as
/// `zutto config check` names it: `line 12: font-sise: no such setting`.
nonisolated struct ConfigProblem: Equatable, Sendable {
    /// The line's number, counted from 1.
    let line: Int

    /// What is wrong, after the line's number.
    let text: String

    /// The problem as one line of the check's answer.
    var description: String {
        "line \(line): \(text)"
    }
}
