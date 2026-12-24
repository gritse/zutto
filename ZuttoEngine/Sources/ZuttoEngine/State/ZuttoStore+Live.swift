//
//  ZuttoStore+Live.swift
//  ZuttoEngine
//

// The phone's own services, and the store on them. All of it is for iOS alone: on a
// Mac, where the engine's tests run, Application Support's `Zutto` is the Mac app's
// own folder, which nothing here may write into or mark.
#if os(iOS)

internal import Foundation
internal import ZuttoSSH

extension KeptFolder {
    /// The folder in the app's Application Support.
    static var standard: KeptFolder {
        KeptFolder(folder: URL.applicationSupportDirectory.appending(path: "Zutto", directoryHint: .isDirectory))
    }
}

extension EngineServices {
    /// The phone's own: the folder in Application Support, the keychain, the chip and
    /// the network.
    static func live(deviceName: String) -> EngineServices {
        EngineServices(
            files: KeptFolder.standard,
            keychain: SystemKeychain(),
            keys: DeviceKeys(),
            ssh: SSHConnector(),
            limits: SSHLimits(),
            makeID: UUID.init,
            today: Date.init,
            timeZone: .current,
            deviceName: deviceName
        )
    }
}

extension ZuttoStore {
    /// A store on the phone's own files, keychain, chip and network, which the
    /// terminal's target makes the app's one store with. An app never calls it.
    ///
    /// - Parameter deviceName: What this phone is called, which a new key is named after.
    package static func live(deviceName: String) -> ZuttoStore {
        ZuttoStore(services: .live(deviceName: deviceName))
    }
}

#endif
