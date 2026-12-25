//
//  ConnectionStage.swift
//  ZuttoEngine
//

/// How far a connection got. `.connecting` says `.reaching` while the machine is being reached and logged in to, and
/// `.agent` once that is done and Zutto there is being connected to; a trouble can say each.
public nonisolated enum ConnectionStage: Int, Comparable, CaseIterable, Sendable {
    case reaching, hostKey, login, agent

    public static func < (one: ConnectionStage, other: ConnectionStage) -> Bool {
        one.rawValue < other.rawValue
    }
}
