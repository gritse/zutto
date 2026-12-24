//
//  ProgramStatus.swift
//  Zutto
//

/// What a program reports about itself through the terminal's status protocol, OSC 7501.
/// Claude Code is such a program.
public nonisolated struct ProgramStatus: Equatable, Sendable {
    /// The name the program gives itself, such as `claude-code`, if it gives one.
    var program: String?

    public var activity: ProgramActivity

    public init(program: String?, activity: ProgramActivity) {
        self.program = program
        self.activity = activity
    }

    /// The status of a program that reports the tasks it started beside itself, as Claude
    /// Code does for its background agents.
    ///
    /// A task that is blocked needs the person as much as the program does, whatever the
    /// program itself is doing: it may be done, or at work on something else. So one
    /// blocked task makes the whole program blocked. Tasks that go on change nothing.
    public init(program: String?, activity: ProgramActivity, tasks: [ProgramActivity]) {
        self.init(program: program, activity: tasks.contains(.blocked) ? .blocked : activity)
    }
}
