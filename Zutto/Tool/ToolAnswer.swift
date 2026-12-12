//
//  ToolAnswer.swift
//  Zutto
//

/// What `zutto` says and the status it exits with: plain text, no colour, every line
/// ending in a newline.
nonisolated struct ToolAnswer: Equatable, Sendable {
    /// Done, or a config without problems.
    static let success: Int32 = 0

    /// What was asked could not be done, or the config has problems.
    static let failure: Int32 = 1

    /// The arguments could not be read.
    static let usage: Int32 = 2

    /// No running Zutto reads the config.
    static let nobodyAnswered: Int32 = 3

    /// What goes to standard output.
    var output = ""

    /// What goes to standard error.
    var error = ""

    var status = success

    /// An answer of lines on standard output.
    static func lines(_ lines: [String], status: Int32 = success) -> ToolAnswer {
        ToolAnswer(output: lines.map { $0 + "\n" }.joined(), status: status)
    }

    /// An answer of one line on standard error.
    static func failed(_ message: String, status: Int32 = failure) -> ToolAnswer {
        ToolAnswer(error: "zutto: " + message + "\n", status: status)
    }
}
