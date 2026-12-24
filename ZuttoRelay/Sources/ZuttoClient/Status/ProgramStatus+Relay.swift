//
//  ProgramStatus+Relay.swift
//  Zutto
//

import ZuttoProtocol

nonisolated extension ProgramStatus {
    /// The status in the records the session side of a relayed tab tells, or `nil` when
    /// no program reports one. It reads them as the records of SwiftTerm are read for a
    /// tab that runs its own shell (`ProgramStatus+SwiftTerm.swift`).
    ///
    /// The record without an id is the program itself. The others are tasks it started,
    /// which count when they are blocked.
    public init?(_ records: [RelayProgramStatus]) {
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

    private static func activity(_ state: RelayProgramStatus.State) -> ProgramActivity {
        switch state {
        case .idle: .idle
        case .working: .working
        case .blocked: .blocked
        case .done: .done
        case .error: .failed
        }
    }
}
