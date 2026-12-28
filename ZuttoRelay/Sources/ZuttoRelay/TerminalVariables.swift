//
//  TerminalVariables.swift
//  Zutto
//

/// What Zutto's terminal is to a program in it, as the variables a shell is started
/// with: the window's terminal type and colours, and the program's name and version.
/// The window sets them on a shell it starts, and a holder of the catalog on the
/// shell it starts by itself.
public nonisolated enum TerminalVariables {
    /// The terminal type SwiftTerm emulates.
    public static let terminalType = "xterm-256color"

    /// What a program reads to know that the terminal shows every colour.
    public static let colors = "truecolor"

    /// The name a program reads in `TERM_PROGRAM`.
    public static let programName = "Zutto"

    /// The variables, by name, for a version of Zutto.
    public static func entries(version: String) -> [String: String] {
        [
            "TERM": terminalType,
            "COLORTERM": colors,
            "TERM_PROGRAM": programName,
            "TERM_PROGRAM_VERSION": version,
        ]
    }

    /// The variables a shell gets only when its environment does not have them yet, by
    /// name: a value that is there is the person's own and stays, an empty one too.
    ///
    /// `CLAUDE_CODE_FORCE_TERMINAL_IMAGES` has Claude Code show images as pictures. It
    /// goes by the terminal's name to tell whether the terminal draws them, and does
    /// not know Zutto's.
    public static let unlessSet = ["CLAUDE_CODE_FORCE_TERMINAL_IMAGES": "1"]
}
