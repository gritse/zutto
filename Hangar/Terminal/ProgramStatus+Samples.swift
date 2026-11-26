//
//  ProgramStatus+Samples.swift
//  Hangar
//

// Ready-made statuses for previews and tests.
//
// Not inside `#if DEBUG`: previews are compiled in release builds too, and one that
// used a sample would not build there.

nonisolated extension ProgramStatus {
    /// What Claude Code reports while it is doing `activity`.
    static func claudeCode(_ activity: ProgramActivity = .idle) -> ProgramStatus {
        ProgramStatus(program: claudeCodeName, activity: activity)
    }
}
