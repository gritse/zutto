//
//  ZuttoStore+Preview.swift
//  ZuttoEngine
//

internal import Foundation
internal import ZuttoProtocol
internal import ZuttoSSH

extension ZuttoStore {
    /// A made-up store for a preview, `#Preview { HomeScreen().environment(ZuttoStore.preview()) }`: the real store
    /// over played machines. Nothing is read, kept or connected, and everything works in it: a new tab, a name, a
    /// move, closing with its question, a machine added and its host key trusted. The first picture is there when
    /// it returns. Each call makes a new one.
    ///
    /// **It is never the real thing, and only a Debug build has it.** In a Release build the scenes are not
    /// compiled in: every scene is then a store with no machine, on nothing. An app's own store is
    /// `ZuttoStore.live`.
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
    ///   - adding: What a machine does that is added in it, to walk from the form to the list.
    public static func preview(
        _ machines: [PreviewMachine],
        storage: Storage = .ready,
        hasUsableKey: Bool = true,
        adding: PreviewOutcome = .connects
    ) -> ZuttoStore {
        #if DEBUG
        PlayedWorld.store(machines, storage: storage, hasUsableKey: hasUsableKey, adding: adding)
        #else
        ZuttoStore(services: .nothing)
        #endif
    }

    /// Makes things happen in a made-up store; `nil` in the real one, so it also says which of the two a store is.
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
            keychain: FakeKeychain(),
            keys: MemoryKeys(),
            ssh: FakeSSHConnector(),
            limits: SSHLimits(),
            times: ConnectionTimes(),
            timing: SystemTiming(),
            background: FakeBackgroundTime(),
            network: FakeNetworkWatch(),
            makeID: UUID.init,
            today: Date.init,
            timeZone: .gmt,
            deviceName: "iPhone",
            build: AppBuild(version: "", number: "", reachesDebugAgents: true),
            agents: .tests
        )
    }
}

#endif
