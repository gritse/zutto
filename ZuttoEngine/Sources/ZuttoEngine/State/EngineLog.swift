//
//  EngineLog.swift
//  ZuttoEngine
//

internal import os

/// The engine's log, which is the system's. A machine is named in it by its id, and a
/// trouble by its kind: never a host, a user, a key or what a machine said.
nonisolated enum EngineLog {
    static let machines = Logger(subsystem: "com.secfolder.Zutto", category: "Machines")
    static let connections = Logger(subsystem: "com.secfolder.Zutto", category: "Connections")
    static let kept = Logger(subsystem: "com.secfolder.Zutto", category: "Kept")
    static let push = Logger(subsystem: "com.secfolder.Zutto", category: "Push")
    static let tabs = Logger(subsystem: "com.secfolder.Zutto", category: "Tabs")
}
