//
//  ProgramStatus+ClaudeCode.swift
//  Zutto
//

nonisolated extension ProgramStatus {
    /// The name Claude Code reports itself under.
    public static let claudeCodeName = "claude-code"

    /// Whether the program says it is Claude Code. That is its own word, which is enough
    /// to show the tab as one that runs Claude Code. It is not enough to run anything:
    /// over `ssh` the report comes from another machine. For that, see
    /// `RunningProgram.isClaudeCodeExecutable`.
    public var reportsAsClaudeCode: Bool {
        program == Self.claudeCodeName
    }
}
