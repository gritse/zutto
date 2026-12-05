//
//  WorkspacesStore+Preview.swift
//  Hangar
//

extension WorkspacesStore {
    /// A store for previews with one workspace open. It is wired to fakes, so it starts
    /// no shell and reads no file.
    static func preview() -> WorkspacesStore {
        let store = WorkspacesStore(
            sessions: FakeTerminalSessions(),
            configLoader: FixedConfigLoader(),
            layoutStore: InMemoryLayoutStore(),
            layoutSaves: FakeLayoutSaveSchedule(),
            sounds: FakeSoundPlayer(),
            closeQuestions: FakeCloseQuestions(),
            app: FakeAppTermination(),
            ghosttyImporter: FakeGhosttyConfigImporter(),
            claudeSessions: FakeClaudeSessionListing(),
            remoteMachinesLoader: FakeRemoteMachinesLoader(),
            searchDelay: nil
        )

        store.send(.windowAppeared)

        return store
    }
}
