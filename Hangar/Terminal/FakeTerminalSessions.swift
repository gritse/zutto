//
//  FakeTerminalSessions.swift
//  Hangar
//

/// Stands in for real terminals in previews and tests: it records what it was asked
/// to do and starts no shell.
final class FakeTerminalSessions: TerminalSessionManaging {
    var onEvent: (WorkspaceTab.ID, TerminalEvent) -> Void = { _, _ in }

    /// The tabs whose sessions are running, in the order they were started.
    private(set) var running: [WorkspaceTab.ID] = []

    private(set) var appliedConfigs: [Config] = []

    /// The tabs whose terminals were given keyboard focus, in order.
    private(set) var focused: [WorkspaceTab.ID] = []

    /// The tabs whose terminals were cleared, in order.
    private(set) var cleared: [WorkspaceTab.ID] = []

    /// What each tab's shell pretends to be running. A tab that is not listed is idle.
    var runningProcesses: [WorkspaceTab.ID: String] = [:]

    /// The directory each tab's shell pretends to be in. A tab that is not listed is unknown.
    var directories: [WorkspaceTab.ID: String] = [:]

    /// The directory each session was asked to start in, for the tabs that were given one.
    private(set) var startDirectories: [WorkspaceTab.ID: String] = [:]

    func start(_ tab: WorkspaceTab.ID, config: Config, directory: String?) {
        running.append(tab)
        startDirectories[tab] = directory
    }

    func end(_ tab: WorkspaceTab.ID) {
        running.removeAll { $0 == tab }
    }

    func apply(_ config: Config) {
        appliedConfigs.append(config)
    }

    func focus(_ tab: WorkspaceTab.ID) {
        focused.append(tab)
    }

    func clear(_ tab: WorkspaceTab.ID) {
        cleared.append(tab)
    }

    func runningProcess(in tab: WorkspaceTab.ID) -> String? {
        runningProcesses[tab]
    }

    func currentDirectory(in tab: WorkspaceTab.ID) -> String? {
        directories[tab]
    }

    func terminal(for tab: WorkspaceTab.ID) -> HangarTerminalView? {
        nil
    }
}
