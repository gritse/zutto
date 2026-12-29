//
//  FakeTerminalSessions.swift
//  Zutto
//

/// Stands in for real terminals in previews and tests: it records what it was asked
/// to do and starts no shell.
final class FakeTerminalSessions: TerminalSessionManaging {
    /// One thing the fake was asked to do.
    enum Call: Equatable {
        case start(WorkspaceTab.ID, shell: TabShellKind, directory: String?)
        case rejoin(WorkspaceTab.ID, session: SessionID)
        case attach(WorkspaceTab.ID, socket: String?, on: RemoteMachine)
        case end(WorkspaceTab.ID)
        case endNow(WorkspaceTab.ID, session: SessionID)
        case letGo(WorkspaceTab.ID)
        case move(WorkspaceTab.ID, to: WorkspaceTab.ID)
        case reattach(WorkspaceTab.ID)
        case detach(WorkspaceTab.ID)
        case apply(Config)
        case focus(WorkspaceTab.ID)
        case refuseTyping(WorkspaceTab.ID)
        case takeTyping(WorkspaceTab.ID)
        case clear(WorkspaceTab.ID)
        case showContextMenu(WorkspaceTab.ID)
        case enter(WorkspaceTab.ID, command: String)
        case paste(WorkspaceTab.ID, text: String)
        case type(WorkspaceTab.ID, text: String)
        case showExitMessage(WorkspaceTab.ID, code: Int32?)
        case search(WorkspaceTab.ID, text: String, isCaseSensitive: Bool, SearchDirection)
        case clearSearch(WorkspaceTab.ID)
    }

    var onEvent: (WorkspaceTab.ID, TerminalEvent) -> Void = { _, _ in }

    var onImagesPasted: (WorkspaceTab.ID, ImagePasteTrigger, ImagePasteOrigin) -> Void = { _, _, _ in }

    var onClipboardAsked: (WorkspaceTab.ID, ClipboardAsk) -> Void = { _, _ in }

    var focusedTab: () -> WorkspaceTab.ID? = { nil }

    /// The tabs that pretend to have no terminal view, which take no paste.
    var withoutTerminal: Set<WorkspaceTab.ID> = []

    /// Everything the fake was asked to do, in order. A test that compares the whole
    /// list also says that nothing else happened.
    private(set) var calls: [Call] = []

    /// The tabs whose next connection was to be a Take Back, in order.
    private(set) var takenBack: [WorkspaceTab.ID] = []

    /// What each tab's shell pretends to be running. A tab that is not listed is idle.
    var runningProcesses: [WorkspaceTab.ID: String] = [:]

    /// The program each tab's terminal pretends to have in its foreground. A tab that is
    /// not listed has its shell there.
    var foregroundPrograms: [WorkspaceTab.ID: RunningProgram] = [:]

    /// What has each tab's terminal in its foreground, as `terminalForeground(in:)` says.
    var foregrounds: [WorkspaceTab.ID: TerminalForeground] = [:]

    /// The directory each tab's shell pretends to be in. A tab that is not listed is unknown.
    var directories: [WorkspaceTab.ID: String] = [:]

    /// What a search in any tab pretends to find.
    var searchMatches = SearchMatches(index: 0, total: 0)

    /// The text each tab's terminal pretends to have selected. A tab that is not listed
    /// has no selection.
    var selections: [WorkspaceTab.ID: String] = [:]

    func start(_ tab: WorkspaceTab.ID, shell: TabShellKind, config: Config, directory: String?) {
        calls.append(.start(tab, shell: shell, directory: directory))
    }

    func rejoin(_ tab: WorkspaceTab.ID, session: SessionID, config: Config) {
        calls.append(.rejoin(tab, session: session))
    }

    func attach(_ tab: WorkspaceTab.ID, socket: String?, config: Config, on machine: RemoteMachine) {
        calls.append(.attach(tab, socket: socket, on: machine))
    }

    func end(_ tab: WorkspaceTab.ID) {
        calls.append(.end(tab))
    }

    func takeBack(_ tab: WorkspaceTab.ID) {
        takenBack.append(tab)
    }

    func endNow(_ tab: WorkspaceTab.ID, session: SessionID) {
        calls.append(.endNow(tab, session: session))
    }

    func letGo(_ tab: WorkspaceTab.ID) {
        calls.append(.letGo(tab))
    }


    /// Records the move, and hands what the tab's shell pretends to its new id. As with
    /// real sessions, nothing moves when the tab has no session running, or the new id
    /// has one already.
    func move(_ tab: WorkspaceTab.ID, to newTab: WorkspaceTab.ID) {
        let running = running

        calls.append(.move(tab, to: newTab))

        guard running.contains(tab), !running.contains(newTab) else {
            return
        }

        runningProcesses[newTab] = runningProcesses.removeValue(forKey: tab)
        foregroundPrograms[newTab] = foregroundPrograms.removeValue(forKey: tab)
        directories[newTab] = directories.removeValue(forKey: tab)
        selections[newTab] = selections.removeValue(forKey: tab)
    }

    func reattach(_ tab: WorkspaceTab.ID) {
        calls.append(.reattach(tab))
    }

    func detach(_ tab: WorkspaceTab.ID) {
        calls.append(.detach(tab))
    }

    func apply(_ config: Config) {
        calls.append(.apply(config))
    }

    func focus(_ tab: WorkspaceTab.ID) {
        calls.append(.focus(tab))
    }

    func refuseTyping(in tab: WorkspaceTab.ID) {
        calls.append(.refuseTyping(tab))
    }

    func takeTyping(in tab: WorkspaceTab.ID) {
        calls.append(.takeTyping(tab))
    }

    func clear(_ tab: WorkspaceTab.ID) {
        calls.append(.clear(tab))
    }

    func showContextMenu(of tab: WorkspaceTab.ID) {
        calls.append(.showContextMenu(tab))
    }

    func enter(_ command: String, in tab: WorkspaceTab.ID) {
        calls.append(.enter(tab, command: command))
    }

    func paste(_ text: String, in tab: WorkspaceTab.ID) -> Bool {
        calls.append(.paste(tab, text: text))

        return !withoutTerminal.contains(tab)
    }

    func type(_ text: String, in tab: WorkspaceTab.ID) {
        calls.append(.type(tab, text: text))
    }

    func search(
        for text: String,
        isCaseSensitive: Bool,
        _ direction: SearchDirection,
        in tab: WorkspaceTab.ID
    ) -> SearchMatches {
        calls.append(.search(tab, text: text, isCaseSensitive: isCaseSensitive, direction))

        return searchMatches
    }

    func clearSearch(in tab: WorkspaceTab.ID) {
        calls.append(.clearSearch(tab))
    }

    func selectedText(in tab: WorkspaceTab.ID) -> String? {
        selections[tab]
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

    func terminalForeground(in tab: WorkspaceTab.ID) -> TerminalForeground? {
        foregrounds[tab]
    }

    func currentDirectory(in tab: WorkspaceTab.ID) -> String? {
        directories[tab]
    }

    func terminal(for tab: WorkspaceTab.ID) -> (any TabTerminal)? {
        nil
    }
}
