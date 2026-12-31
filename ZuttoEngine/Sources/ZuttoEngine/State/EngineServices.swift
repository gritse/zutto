//
//  EngineServices.swift
//  ZuttoEngine
//

internal import Foundation
internal import ZuttoClient
internal import ZuttoProtocol
internal import ZuttoSSH

/// What the engine reaches the outside through: each a protocol with the phone's own
/// behind it, or a fake. Nothing has a default, so that no test keeps a file, reads
/// the keychain or connects by accident.
struct EngineServices {
    /// Where the two files are.
    var files: any KeptFiling

    /// Where what the person did not finish is.
    var unfinished: any UnfinishedFiling

    /// Where the key and the installation's id are.
    var keychain: any KeychainKeeping

    /// What makes this phone's key and logs in with it.
    var keys: any PhoneKeyMaking

    /// What makes a connection to a machine.
    var ssh: any SSHConnecting

    /// How long each step of a login may take.
    var limits: SSHLimits

    /// How long what a connection does may take, and how long a link is kept.
    var times: ConnectionTimes

    /// What the engine's waits go by, and the time now.
    var timing: any RetryTiming

    /// The time the system gives the app after it was left.
    var background: any BackgroundTiming

    /// What says that the phone's network changed.
    var network: any NetworkWatching

    /// The server that passes messages of the machines on to this phone.
    var pushServer: any PushServing

    /// Where the machines' agents hand it their messages, which they are told.
    var pushMessages = PushHost.messages

    /// What that server is told this app is.
    var pushApp: PushApp

    /// The system's notifications of this app.
    var notifications: any NotificationAsking

    /// Apple's token for it, which only UIKit asks for.
    var pushTokens: any PushTokenAsking

    /// What makes each attach's client, or `nil` for the real one, on the machines'
    /// connections.
    var tabClients: (any TabClientMaking)?

    /// How long the open tab waits.
    var tabTimes = TabTimes()

    /// How whoever follows a machine's agent tries and when it asks whether the
    /// connection still is there.
    var agentTimes = CatalogHandler.Times.remoteMachine

    /// What logs in with the key the keychain keeps, where that is known before the
    /// keychain is asked, as of a keychain that is played; `nil` for the phone's own.
    var signer: SSHSigner?

    /// Makes the id of a new machine, and the installation's.
    var makeID: () -> UUID

    /// The time by the phone's clock: the day a new key is named after, and when the
    /// server was told of this phone.
    var today: () -> Date

    /// Where the phone is, which says what day that is.
    var timeZone: TimeZone

    /// What this phone is called, which a new key is named after too.
    var deviceName: String

    /// What this app is, as a screen is told.
    var build: AppBuild

    /// The build kind whose agents are reached on the machines: what the app is
    /// says it, and a test that connects for real has a kind of its own.
    var agents: SessionBuild

    /// Whether the machines' agents hear what the app says of itself (`PushClient`): not in a test
    /// that counts what they are asked, or how often something waits.
    var tellsOfItself = true

    /// Whether all of this is made up, for a preview (`ZuttoStore.isMadeUp`).
    var isMadeUp = false

    /// Whether it is the app's demo (`ZuttoStore.isDemo`).
    var isDemo = false
}

extension EngineServices {
    /// For a test that connects for real, on a Mac: the network, the system's time
    /// and a folder of the test's own, with the keychain and the keys in memory, and
    /// a network and a time after leaving that a test plays. On a machine it reaches
    /// the agents of the tests' own kind, never a person's own or a Debug build's, and
    /// those are told of a push server on this Mac, where nothing listens.
    /// The phone's own services are made for iOS alone (`ZuttoStore+Live.swift`).
    static func real(
        keeping folder: URL,
        limits: SSHLimits = SSHLimits(),
        times: ConnectionTimes = ConnectionTimes(),
        background: FakeBackgroundTime = FakeBackgroundTime(),
        network: FakeNetworkWatch = FakeNetworkWatch()
    ) -> EngineServices {
        EngineServices(
            files: KeptFolder(folder: folder),
            unfinished: KeptFolder(folder: folder),
            keychain: FakeKeychain(),
            keys: MemoryKeys(),
            ssh: SSHConnector(),
            limits: limits,
            times: times,
            timing: SystemTiming(),
            background: background,
            network: network,
            pushServer: FakePushServer(),
            pushMessages: URL(string: "https://127.0.0.1:9/v1/push")!,
            pushApp: PushApp(identifier: "a test", environment: .sandbox),
            notifications: NoNotifications(),
            pushTokens: NoNotifications(),
            makeID: UUID.init,
            today: Date.init,
            timeZone: .current,
            deviceName: "a test",
            build: AppBuild(version: "", number: "", reachesDebugAgents: true),
            agents: .tests
        )
    }
}
