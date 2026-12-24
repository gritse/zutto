//
//  Bench.swift
//  ZuttoEngineTests
//

import Foundation
@testable import ZuttoEngine
import ZuttoSSH

/// Everything a store reaches the outside through, played: files and a keychain in
/// memory, keys without a chip, machines that answer as the test says, ids that count
/// up and a day that stands still.
@MainActor
final class Bench {
    let files: FakeKeptFiles
    let keychain: FakeKeychain
    let keys = MemoryKeys()
    let ssh: FakeSSHConnector

    /// How many ids were made.
    private(set) var ids = 0

    init(
        files: [KeptFile: Data] = [:],
        keychain: [KeychainItem: Data] = [:],
        ssh: FakeSSHConnector = FakeSSHConnector()
    ) {
        self.files = FakeKeptFiles(files)
        self.keychain = FakeKeychain(keychain)
        self.ssh = ssh
    }

    var services: EngineServices {
        EngineServices(
            files: files,
            keychain: keychain,
            keys: keys,
            ssh: ssh,
            limits: SSHLimits(),
            makeID: { [self] in
                ids += 1

                return Self.id(ids)
            },
            today: { Date(timeIntervalSince1970: 1_798_070_400) },
            timeZone: .gmt,
            deviceName: "Test iPhone"
        )
    }

    /// A store on this bench, with the app in front, once the keychain answered: it
    /// read what is kept, and made a key and the installation's id when the keychain
    /// has none, whose id is then the first one made.
    func store() async -> ZuttoStore {
        let store = madeStore()

        store.becameActive()
        await store.whenTheKeychainIsQuiet()

        return store
    }

    /// A store as it is right after it was made: the files are read, the keychain was
    /// not asked yet, and the app was not in front.
    func madeStore() -> ZuttoStore {
        ZuttoStore(services: services)
    }

    /// The id that is made as the one of this number.
    nonisolated static func id(_ number: Int) -> UUID {
        UUID(uuidString: "00000000-0000-4000-8000-" + String(format: "%012d", number))!
    }

    nonisolated static func machineID(_ number: Int) -> Machine.ID {
        Machine.ID(rawValue: id(number).uuidString)
    }
}
