//
//  RelayProgramStatus.swift
//  Zutto
//

import SwiftTerm

/// One record of what programs report about themselves with the status protocol, OSC
/// 7501, as the session side tells it to the window: who reports, and what it is doing.
///
/// A value of the session side's own, and not SwiftTerm's record: that one cannot be
/// made outside SwiftTerm, so it could not be read from a message once the session side
/// is a process of its own (issue 58).
public nonisolated struct RelayProgramStatus: Equatable, Sendable {
    /// What a program says it is doing, by the status protocol's own names, which are
    /// also its names in a message of the session protocol (`WireProgramStatus`).
    /// Written out, so that renaming a case cannot change what travels.
    public enum State: String, Equatable, Sendable {
        case idle = "idle"
        case working = "working"
        case done = "done"
        case blocked = "blocked"
        case error = "error"
    }

    /// Which record it is: empty for the program itself, and a path for a task it
    /// started.
    public var id: String

    public var state: State

    /// The name the program gives itself in this record, if it gives one.
    public var app: String?

    /// When each state of the record last began, in whole milliseconds since 1970 by
    /// the wall clock of the machine the session runs on: only the states the record
    /// has been in, and none where nobody took the time. A session takes the times
    /// for its watchers (`RelayProgramStatus+Entered.swift`); what the terminal read,
    /// a window's stream and a paint have none.
    public var entered: [State: Int]

    public init(id: String, state: State, app: String?, entered: [State: Int] = [:]) {
        self.id = id
        self.state = state
        self.app = app
        self.entered = entered
    }

    /// The record as the headless terminal read it.
    package init(_ record: TerminalProgramStatus) {
        id = record.id
        app = record.app
        entered = [:]

        switch record.state {
        case .idle: state = .idle
        case .working: state = .working
        case .done: state = .done
        case .blocked: state = .blocked
        case .error: state = .error
        }
    }
}
