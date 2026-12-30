//
//  ZuttoStore+Preview.swift
//  ZuttoEngine
//

public import Foundation
internal import ZuttoProtocol
internal import ZuttoSSH
internal import os

extension ZuttoStore {
    /// A made-up store for a preview, `#Preview { HomeScreen().environment(ZuttoStore.preview()) }`: the real store
    /// over played machines. Nothing is read, kept or connected, and everything works in it: a new tab, a name, a
    /// move, closing with its question, a machine added and its host key trusted. The first picture is there when
    /// it returns. Each call makes a new one.
    ///
    /// **It is never the real thing, and only a Debug build has its data.** A Release build has the function and none
    /// of the scenes: every one is a store with no machine there, which passes for the real one on a new phone. It
    /// takes a machine and never connects to it, and forgets it when the app ends. So where an app chooses its store,
    /// `.preview(` stands inside `#if DEBUG`; one that is made in a Release build says so in the log as a fault, and
    /// `isMadeUp` is true of it as of any other. An app's own store is `ZuttoStore.live`.
    public static func preview(_ scene: PreviewScene = .everyday) -> ZuttoStore {
        #if DEBUG
        scene.store()
        #else
        preview([])
        #endif
    }

    /// A made-up store put together from values.
    ///
    /// - Parameters:
    ///   - storage: Whether the list of machines is kept on the phone. A list that cannot be read shows no
    ///     machine, whatever is given, until `startOver()`.
    ///   - hasUsableKey: Whether this phone's key can be used; without, `phoneKey` is `.unusable` and no machine
    ///     is asked.
    ///   - adding: What a machine does that is added in it, to walk from the form to the list: as a real one does
    ///     that is added first, it shows its host key and waits for the person's word, where nothing else is said.
    public static func preview(
        _ machines: [PreviewMachine],
        storage: Storage = .ready,
        hasUsableKey: Bool = true,
        adding: PreviewOutcome = .asksForHostKey
    ) -> ZuttoStore {
        #if DEBUG
        PlayedWorld.store(machines, storage: storage, hasUsableKey: hasUsableKey, adding: adding)
        #else
        EngineLog.kept.fault("A made-up store was made in a Release build, which has no made-up data: nothing in it is kept, and it connects to nothing. An app's own store is ZuttoStore.live.")

        return ZuttoStore(services: .nothing)
        #endif
    }

    #if DEBUG
    /// The made-up store of every day, which keeps what the person did not finish in a folder: for a UI test that
    /// starts the app again.
    public static func preview(keepingUnfinishedIn folder: URL) -> ZuttoStore {
        PlayedWorld.store(
            PreviewScene.everydayMachines,
            storage: .ready,
            hasUsableKey: true,
            adding: .asksForHostKey,
            unfinished: KeptFolder(folder: folder)
        )
    }
    #endif

    /// Makes things happen in a made-up store; `nil` in the real one, and in a Release build, which has nothing that
    /// could happen. Which of the two a store is, `isMadeUp` says.
    public var director: PreviewDirector? {
        madeUp
    }
}

#if !DEBUG

extension EngineServices {
    /// Services that reach nothing, for the store a Release build has in place of a made-up one: files and a
    /// keychain in memory, and machines that never answer.
    static var nothing: EngineServices {
        EngineServices(
            files: FakeKeptFiles(),
            unfinished: FakeUnfinishedFiles(),
            keychain: FakeKeychain(),
            keys: MemoryKeys(),
            ssh: FakeSSHConnector(),
            limits: SSHLimits(),
            times: ConnectionTimes(),
            timing: SystemTiming(),
            background: FakeBackgroundTime(),
            network: FakeNetworkWatch(),
            pushServer: FakePushServer(),
            pushApp: PushApp(identifier: "nothing", environment: .sandbox),
            notifications: NoNotifications(),
            pushTokens: NoNotifications(),
            makeID: UUID.init,
            today: Date.init,
            timeZone: .gmt,
            deviceName: "iPhone",
            build: AppBuild(version: "", number: "", reachesDebugAgents: true),
            agents: .tests,
            isMadeUp: true
        )
    }
}

#endif
