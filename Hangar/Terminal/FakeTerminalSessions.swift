//
//  FakeTerminalSessions.swift
//  Hangar
//

/// Stands in for real terminals in previews and tests: it records what it was asked
/// to do and starts no shell.
final class FakeTerminalSessions: TerminalSessionManaging {
    /// One thing the fake was asked to do.
    enum Call: Equatable {
        case start(WorkspaceTab.ID, directory: String?)
        case end(WorkspaceTab.ID)
        case apply(Config)
        case focus(WorkspaceTab.ID)
        case clear(WorkspaceTab.ID)
        case enter(WorkspaceTab.ID, command: String)
        case showExitMessage(WorkspaceTab.ID, code: Int32?)
    }

    var onEvent: (WorkspaceTab.ID, TerminalEvent) -> Void = { _, _ in }

    /// Everything the fake was asked to do, in order. A test that compares the whole
    /// list also says that nothing else happened.
    private(set) var calls: [Call] = []

    /// What each tab's shell pretends to be running. A tab that is not listed is idle.
    var runningProcesses: [WorkspaceTab.ID: String] = [:]

    /// The program each tab's terminal pretends to have in its foreground. A tab that is
    /// not listed has its shell there.
    var foregroundPrograms: [WorkspaceTab.ID: RunningProgram] = [:]

    /// The directory each tab's shell pretends to be in. A tab that is not listed is unknown.
    var directories: [WorkspaceTab.ID: String] = [:]

    func start(_ tab: WorkspaceTab.ID, config: Config, directory: String?) {
        calls.append(.start(tab, directory: directory))
    }

    func end(_ tab: WorkspaceTab.ID) {
        calls.append(.end(tab))
    }

    func apply(_ config: Config) {
        calls.append(.apply(config))
    }

    func focus(_ tab: WorkspaceTab.ID) {
        calls.append(.focus(tab))
    }

    func clear(_ tab: WorkspaceTab.ID) {
        calls.append(.clear(tab))
    }

    func enter(_ command: String, in tab: WorkspaceTab.ID) {
        calls.append(.enter(tab, command: command))
    }

    func showExitMessage(in tab: WorkspaceTab.ID, code: Int32?) {
        calls.append(.showExitMessage(tab, code: code))
    }

    func runningProcess(in tab: WorkspaceTab.ID) -> String? {
        runningProcesses[tab]
    }

    func foregroundProgram(in tab: WorkspaceTab.ID) -> RunningProgram? {
        foregroundPrograms[tab]
    }

    func currentDirectory(in tab: WorkspaceTab.ID) -> String? {
        directories[tab]
    }

    func terminal(for tab: WorkspaceTab.ID) -> HangarTerminalView? {
        nil
    }
}
