//
//  FakeAgent.swift
//  Hangar
//

import HangarRelay

/// An agent's socket that answers what a test says, the last answer again and again;
/// with none, no agent is reached.
final class FakeAgent: AgentAsking {
    var hellos: [Result<DaemonHello, DaemonAskError>] = []

    /// How often it was asked.
    private(set) var asked = 0

    init(_ hellos: [Result<DaemonHello, DaemonAskError>] = []) {
        self.hellos = hellos
    }

    func hello() async throws(DaemonAskError) -> DaemonHello {
        asked += 1

        guard let next = hellos.first else {
            throw .notReached(reason: "no agent")
        }

        if hellos.count > 1 {
            hellos.removeFirst()
        }

        return try next.get()
    }
}
