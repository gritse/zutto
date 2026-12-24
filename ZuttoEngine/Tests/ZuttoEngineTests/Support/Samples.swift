//
//  Samples.swift
//  ZuttoEngineTests
//

import CryptoKit
@testable import ZuttoEngine
import ZuttoSSH

nonisolated extension MachineDraft {
    /// A draft that can be saved.
    static func sample(_ name: String = "Workshop", host: String = "workshop.example", port: String = "22", user: String = "me", system: MachineSystem = .linux) -> MachineDraft {
        var draft = MachineDraft()

        draft.name = name
        draft.host = host
        draft.port = port
        draft.user = user
        draft.system = system

        return draft
    }
}

nonisolated extension MachineRecord {
    static func sample(_ number: Int = 1, name: String = "Workshop", host: String = "workshop.example", port: Int = 22, user: String = "me", system: MachineSystem = .linux) -> MachineRecord {
        MachineRecord(id: Bench.machineID(number), name: name, host: host, port: port, user: user, system: system)
    }
}

nonisolated extension SSHHostKey {
    /// A host key made anew, of the kind OpenSSH shows first to this app's SSH library
    /// when it has no Ed25519 key: any key's public half reads as a host key.
    static func fresh() -> SSHHostKey {
        SSHHostKey(line: SSHSigner(p256: P256.Signing.PrivateKey()).publicKey)!
    }

    /// The Ed25519 host key of the golden file.
    static let golden = SSHHostKey(line: "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAILvsbI8wVdYlJ61B/r+UMP0QGzUz6A948qMiQ0NN7frv")!
}
