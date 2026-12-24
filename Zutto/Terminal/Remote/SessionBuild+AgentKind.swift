//
//  SessionBuild+AgentKind.swift
//  Zutto
//

import ZuttoProtocol

nonisolated extension SessionBuild {
    /// The kind of a Linux machine's agent this build kind reaches: a Debug Zutto's
    /// is its own, so that trying a build never touches the person's catalog there.
    var agentKind: AgentKind {
        switch self {
        case .release: .usual
        case .debug: .debug
        case .tests: AgentKind(name: "tests") ?? .debug
        }
    }
}
