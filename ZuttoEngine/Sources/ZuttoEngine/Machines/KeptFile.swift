//
//  KeptFile.swift
//  ZuttoEngine
//

/// The files the engine keeps, in one folder that is in no backup.
nonisolated enum KeptFile: String, CaseIterable, Comparable, Sendable {
    case machines = "machines.json"
    case knownHosts = "known-hosts.json"

    var name: String {
        rawValue
    }

    static func < (one: KeptFile, other: KeptFile) -> Bool {
        allCases.firstIndex(of: one)! < allCases.firstIndex(of: other)!
    }
}
