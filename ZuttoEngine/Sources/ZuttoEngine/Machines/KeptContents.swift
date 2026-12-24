//
//  KeptContents.swift
//  ZuttoEngine
//

/// What a kept file is to say, whole.
nonisolated enum KeptContents: Equatable, Sendable {
    case machines([MachineRecord])
    case knownHosts([KnownHost])

    var file: KeptFile {
        switch self {
        case .machines: .machines
        case .knownHosts: .knownHosts
        }
    }
}
