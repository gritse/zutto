//
//  ProgramStatus+SwiftTerm.swift
//  Hangar
//

import SwiftTerm

nonisolated extension ProgramStatus {
    /// The status in the records SwiftTerm read from the terminal, or `nil` when no
    /// program reports one.
    ///
    /// The record without an id is the program itself. The others are tasks it started,
    /// which count when they are blocked.
    init?(_ records: [TerminalProgramStatus]) {
        guard let program = records.first(where: { $0.id.isEmpty }) else {
            return nil
        }

        let tasks = records.filter { !$0.id.isEmpty }

        self.init(
            program: program.app,
            activity: Self.activity(program.state),
            tasks: tasks.map { Self.activity($0.state) }
        )
    }

    private static func activity(_ state: TerminalProgramStatusState) -> ProgramActivity {
        switch state {
        case .idle: .idle
        case .working: .working
        case .blocked: .blocked
        case .done: .done
        case .error: .failed
        }
    }
}
