//
//  MachineSystem.swift
//  ZuttoEngine
//

/// What a machine runs, which decides where its agent is.
public nonisolated enum MachineSystem: Hashable, CaseIterable, Sendable {
    case linux, mac
}
