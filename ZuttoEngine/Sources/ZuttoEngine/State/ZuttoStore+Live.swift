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
    /// The phone's own: the folder in Application Support, the keychain, the chip,
    /// the network and the system's time, for the app its bundle says it is.
    static func live(deviceName: String, background: any BackgroundTiming) -> EngineServices {
        let build = AppBuild(bundle: .main)
        let profile = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision")
        let isSimulator = ProcessInfo.processInfo.environment["SIMULATOR_UDID"] != nil

        return EngineServices(
            files: KeptFolder.standard,
            unfinished: KeptFolder.standard,
            keychain: SystemKeychain(sharedGroup: Bundle.main.object(forInfoDictionaryKey: "ZuttoPushGroup") as? String),
            keys: DeviceKeys(),
            ssh: SSHConnector(),
            limits: SSHLimits(),
            times: ConnectionTimes(),
            timing: SystemTiming(),
            background: background,
            network: SystemNetworkWatch(),
            pushServer: PushServer(),
            pushApp: PushApp(
                identifier: Bundle.main.bundleIdentifier ?? "",
                environment: PushEnvironment(profile: profile.flatMap { try? Data(contentsOf: $0) }, isSimulator: isSimulator)
            ),
            notifications: NoNotifications(),
            makeID: UUID.init,
            today: Date.init,
            timeZone: .current,
            deviceName: deviceName,
            build: build,
            agents: build.agents
        )
    }
}

extension ZuttoStore {
    /// A store on the phone's own files, keychain, chip and network, which the
    /// terminal's target makes the app's one store with. An app never calls it.
    ///
    /// - Parameters:
    ///   - deviceName: What this phone is called, which a new key is named after.
    ///   - background: The time the system gives the app after it was left, which
    ///     only UIKit can ask for.
    package static func live(deviceName: String, background: any BackgroundTiming) -> ZuttoStore {
        ZuttoStore(services: .live(deviceName: deviceName, background: background))
    }
}

#endif
