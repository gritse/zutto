//
//  SSHCommandLine+AgentLists.swift
//  ZuttoTests
//

@testable import Zutto
@testable import ZuttoRelay

// The argument lists `ssh` is started with for a machine's agent, as a test names
// them: by what is carried and the build kind that asks. The app makes them from a
// command's words alone (`SSHCommandLine.agent`).

extension SSHCommandLine {
    /// Carries the catalog's protocol to the machine's agent (`AgentCommand.connect`).
    func connectAgent(of build: SessionBuild) -> [String] {
        agent(.connect(on: kind, of: build))
    }
}
