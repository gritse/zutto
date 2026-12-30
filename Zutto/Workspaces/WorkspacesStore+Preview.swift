//
//  WorkspacesStore+Preview.swift
//  Zutto
//

extension WorkspacesStore {
    /// A store for previews with one workspace open, in the old in-app view
    /// (`background-sessions = false`). It is wired to fakes, so it starts no shell,
    /// reads no file and connects to nothing.
    ///
    /// - Parameter machines: The machines the person lists. With some, the window
    ///   also has a workspace on the first that is in use.
    static func preview(machines: [RemoteMachine] = []) -> WorkspacesStore {
        let remotes = FakeRemoteMachinesLoader()

        remotes.list = RemoteMachineList(machines: machines)

        let store = WorkspacesStore(
            sessions: FakeTerminalSessions(),
            configLoader: FixedConfigLoader(config: Config(values: ["background-sessions": ["false"]])),
            layoutStore: InMemoryLayoutStore(),
            layoutSaves: FakeLayoutSaveSchedule(),
            recentDirectories: InMemoryRecentDirectoriesStore(),
            presence: FakeUserPresence(),
            sounds: FakeSoundPlayer(),
            closeQuestions: FakeCloseQuestions(),
            app: FakeAppTermination(),
            ghosttyImporter: FakeGhosttyConfigImporter(),
            claudeSkillInstaller: FakeClaudeSkillInstaller(),
            zuttoHome: nil,
            claudeSessions: FakeClaudeSessionListing(),
            remoteMachinesLoader: remotes,
            remoteConnections: FakeRemoteConnections(),
            daemon: FakeDaemonWatcher(),
            daemonCleanup: FakeDaemonCleanup(),
            agent: FakeAgentChannel(),
            remoteAgents: { _ in FakeAgentChannel() },
            updates: FakeAppUpdates(),
            searchDelay: nil
        )

        // The settings first, as the window reads them, so that the old view is used.
        store.send(.config(.appearanceChanged(isDark: false)))
        store.send(.windowAppeared)

        if let machine = machines.first(where: \.isEnabled) {
            store.send(.machine(.machine(machine.id), .newWorkspace))
        }

        return store
    }
}
