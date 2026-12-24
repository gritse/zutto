//
//  ConnectionStage.swift
//  ZuttoEngine
//

/// How far a connection got. `.connecting` says `.reaching` so far, and a trouble can
/// say each but `.agent`, which nothing reaches yet.
public nonisolated enum ConnectionStage: Int, Comparable, CaseIterable, Sendable {
    case reaching, hostKey, login, agent

    public static func < (one: ConnectionStage, other: ConnectionStage) -> Bool {
        one.rawValue < other.rawValue
    }
}
