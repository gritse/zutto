//
//  ProgramStatus.swift
//  Hangar
//

/// What a program reports about itself through the terminal's status protocol, OSC 7501.
/// Claude Code is such a program.
nonisolated struct ProgramStatus: Equatable, Sendable {
    /// The name Claude Code reports itself under.
    static let claudeCodeName = "claude-code"

    /// The name the program gives itself, such as `claude-code`, if it gives one.
    var program: String?

    var activity: ProgramActivity

    var isClaudeCode: Bool {
        program == Self.claudeCodeName
    }

    init(program: String?, activity: ProgramActivity) {
        self.program = program
        self.activity = activity
    }

    /// The status of a program that reports the tasks it started beside itself, as Claude
    /// Code does for its background agents.
    ///
    /// A task that is blocked needs the person as much as the program does, whatever the
    /// program itself is doing: it may be done, or at work on something else. So one
    /// blocked task makes the whole program blocked. Tasks that go on change nothing.
    init(program: String?, activity: ProgramActivity, tasks: [ProgramActivity]) {
        self.init(program: program, activity: tasks.contains(.blocked) ? .blocked : activity)
    }
}
