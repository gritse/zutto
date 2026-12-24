//
//  EngineServices.swift
//  ZuttoEngine
//

internal import Foundation
internal import ZuttoSSH

/// What the engine reaches the outside through: each a protocol with the phone's own
/// behind it, or a fake. Nothing has a default, so that no test keeps a file, reads
/// the keychain or connects by accident.
struct EngineServices {
    /// Where the two files are.
    var files: any KeptFiling

    /// Where the key and the installation's id are.
    var keychain: any KeychainKeeping

    /// What makes this phone's key and logs in with it.
    var keys: any PhoneKeyMaking

    /// What makes a connection to a machine.
    var ssh: any SSHConnecting

    /// How long each step of a login may take.
    var limits: SSHLimits

    /// Makes the id of a new machine, and the installation's.
    var makeID: () -> UUID

    /// The moment a new key is made, whose day it is named after.
    var today: () -> Date

    /// Where the phone is, which says what day that is.
    var timeZone: TimeZone

    /// What this phone is called, which a new key is named after too.
    var deviceName: String
}

extension EngineServices {
    /// For a test that connects for real, on a Mac: the network and a folder of the
    /// test's own, with the keychain and the keys in memory. The phone's own services
    /// are made for iOS alone (`ZuttoStore+Live.swift`).
    static func real(keeping folder: URL, limits: SSHLimits = SSHLimits()) -> EngineServices {
        EngineServices(
            files: KeptFolder(folder: folder),
            keychain: FakeKeychain(),
            keys: MemoryKeys(),
            ssh: SSHConnector(),
            limits: limits,
            makeID: UUID.init,
            today: Date.init,
            timeZone: .current,
            deviceName: "a test"
        )
    }
}
