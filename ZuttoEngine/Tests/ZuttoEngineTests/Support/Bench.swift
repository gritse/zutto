//
//  Bench.swift
//  ZuttoEngineTests
//

import Foundation
import Testing
@testable import ZuttoClient
@testable import ZuttoEngine
import ZuttoProtocol
import ZuttoSSH

/// Everything a store reaches the outside through, played: files and a keychain in
/// memory, keys without a chip, machines that answer as the test says, each with a
/// Zutto whose agent the shared library plays, ids that count up, a day that stands
/// still, time that moves when the test says, the time the system gives an app that
/// was left, and a network that changes when the test says.
@MainActor
final class Bench {
    let files: FakeKeptFiles
    let unfinished = FakeUnfinishedFiles()
    let keychain: FakeKeychain
    let keys = MemoryKeys()
    let ssh: FakeSSHConnector

    /// Zutto on each played machine, by its host.
    let agents = PlayedAgents()

    let timing = FakeRetryTiming()

    /// How long what a connection does may take, which a test may shorten before it
    /// makes a store: an agent's `hello` is waited for by the system's time.
    var times = ConnectionTimes()

    let background = FakeBackgroundTime()
    let network = FakeNetworkWatch()

    /// What tells this phone of its machines: the server, and the system.
    let pushServer = FakePushServer()
    let notifications = FakeNotifications()

    /// Whether the agents hear what the app says of itself.
    var tellsOfItself = false

    /// The time by the phone's clock.
    var today = Date(timeIntervalSince1970: 1_798_070_400)

    /// The terminal's library, played: the shells the open tab was given.
    let terminals = FakeTerminals()

    /// What makes each attach's client, played.
    let tabClients = FakeTabClients()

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
        agents.play(on: ssh)
    }

    var services: EngineServices {
        var services = EngineServices(
            files: files,
            unfinished: unfinished,
            keychain: keychain,
            keys: keys,
            ssh: ssh,
            limits: SSHLimits(),
            times: times,
            timing: timing,
            background: background,
            network: network,
            pushServer: pushServer,
            pushApp: PushApp(identifier: "com.secfolder.Zutto.debug", environment: .sandbox),
            notifications: notifications,
            pushTokens: notifications,
            tabClients: tabClients,
            makeID: { [self] in
                ids += 1

                return Self.id(ids)
            },
            today: { [self] in today },
            timeZone: .gmt,
            deviceName: "Test iPhone",
            build: AppBuild(version: "0.1.9", number: "1", commit: "b37838e9", reachesDebugAgents: true),
            agents: .debug
        )

        services.tellsOfItself = tellsOfItself

        return services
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
    ///
    /// After every action it is asked whether its state and the connections that
    /// carry it out say the same, whatever the test looks at.
    func madeStore() -> ZuttoStore {
        let store = ZuttoStore(services: services)

        notifications.onToken = { [weak store] in
            store?.took(notificationToken: $0)
        }

        store.afterSend = { [weak store] in
            for disagreement in store?.disagreements ?? [] {
                Issue.record("the state and the connections disagree: \(disagreement)")
            }
        }

        return store
    }

    /// The id that is made as the one of this number.
    nonisolated static func id(_ number: Int) -> UUID {
        UUID(uuidString: "00000000-0000-4000-8000-" + String(format: "%012d", number))!
    }

    nonisolated static func machineID(_ number: Int) -> Machine.ID {
        Machine.ID(rawValue: id(number).uuidString)
    }
}
