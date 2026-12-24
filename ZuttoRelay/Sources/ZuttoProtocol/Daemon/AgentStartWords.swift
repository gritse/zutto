//
//  AgentStartWords.swift
//  Zutto
//

/// What `zutto-session connect` on Linux says when it could not start its agent
/// (`AgentStart`), and how whoever ran it reads why out of what it said.
package nonisolated enum AgentStartWords {
    /// What the agent of a Linux machine is called in what `zutto-session connect`
    /// says of it, after its own name: the program's agent.
    package static let itsAgent = "its agent"

    /// What `connect` says, after its name, before why it could not start its agent.
    package static let notStarted = "\(itsAgent) could not be started"

    /// Why the agent could not be started, of the line `connect` said last: what
    /// follows its name and `notStarted`, or what follows its name, or the line as
    /// it is.
    package static func why(in line: String, name: String) -> String {
        var why = Substring(line)

        for prefix in [name + ": ", notStarted + ": "] where why.hasPrefix(prefix) {
            why = why.dropFirst(prefix.count)
        }

        return String(why)
    }
}
