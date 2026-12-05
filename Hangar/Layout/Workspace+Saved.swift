//
//  Workspace+Saved.swift
//  Hangar
//

// Both directions between a workspace in the state and the one kept between launches.

nonisolated extension Workspace {
    /// The workspace as it is kept between launches. Without directories, the file
    /// holds no directory of a shell and the tabs come back in the home directory. The
    /// config folder of a Claude Code session is kept either way: without it the
    /// session could not be found again. Without sessions, the file holds neither.
    /// The session a tab runs in is kept whatever those two say: it still runs, and
    /// without it nobody would find it again.
    ///
    /// A workspace on another machine is kept with the machine's name, and so is each
    /// of its sessions. No directory and no Claude Code session is kept for its tabs,
    /// whatever they hold: either would be this Mac's, and not the tab's (#18, #20).
    func saved(withDirectories: Bool, withClaudeSessions: Bool = true) -> SavedWorkspace {
        // What a tab on another machine cannot have yet (`WorkspaceHost`).
        let keepsDirectories = machine == nil
        let keepsClaudeSessions = machine == nil

        return SavedWorkspace(
            id: id,
            number: number == id ? nil : number,
            name: name,
            icon: icon?.symbol,
            color: color?.rawValue,
            machine: machine,
            tabs: tabs.map { tab in
                SavedTab(
                    number: tab.id.number,
                    name: tab.name,
                    directory: withDirectories && keepsDirectories ? tab.directory : nil,
                    claude: withClaudeSessions && keepsClaudeSessions ? tab.claudeSession?.saved : nil,
                    session: savedSession(of: tab)
                )
            },
            selectedTab: selectedTab?.number,
            createdTabCount: createdTabCount
        )
    }

    /// A saved workspace as it goes back into the state.
    ///
    /// A selection that points at no tab moves to the first one, and a tab counter that
    /// is behind a number in use is raised to it, so that number is not handed out twice.
    /// An icon or a colour this version does not have comes back as the default.
    ///
    /// A tab that was saved with its session comes back as one that is about to find
    /// that session again, whatever the settings say now: the session runs. Any other
    /// tab comes back with a fresh shell, which runs as the settings say now.
    ///
    /// A workspace that was saved on another machine comes back on it. Its tabs are
    /// behind the relay whatever the settings say, each about to find its session
    /// there, or with a new one to be started there. None has a directory or a Claude
    /// Code session, also when the file holds one.
    ///
    /// - Parameters:
    ///   - withDirectories: Whether the tabs get their saved directories back.
    ///   - withClaudeSessions: Whether the tabs get their saved Claude Code sessions back.
    ///   - behindRelay: Whether the settings put a new tab's shell behind the relay,
    ///     for a tab that was saved without a session. The effect that starts a tab's
    ///     session says which way its shell runs, as the tab has it here.
    init(
        saved: SavedWorkspace,
        withDirectories: Bool = true,
        withClaudeSessions: Bool = true,
        behindRelay: Bool
    ) {
        // What a tab on another machine cannot have yet, and what it always is
        // (`WorkspaceHost`).
        let keepsDirectories = saved.machine == nil
        let keepsClaudeSessions = saved.machine == nil
        let isAlwaysASession = saved.machine != nil

        let tabs = saved.tabs.map { tab in
            WorkspaceTab(
                id: WorkspaceTab.ID(workspace: saved.id, number: tab.number),
                name: tab.name,
                directory: withDirectories && keepsDirectories ? tab.directory : nil,
                claudeSession: withClaudeSessions && keepsClaudeSessions ? tab.claude.map(ClaudeSession.init(saved:)) : nil,
                relay: Self.relay(of: tab, behindRelay: behindRelay || isAlwaysASession, onMachine: saved.machine)
            )
        }

        let selected = tabs.first { $0.id.number == saved.selectedTab } ?? tabs.first

        self.init(
            id: saved.id,
            number: saved.number ?? saved.id,
            name: saved.name,
            icon: saved.icon.flatMap(WorkspaceIconChoice.init(symbol:)),
            color: saved.color.flatMap(WorkspaceColor.init(rawValue:)),
            machine: saved.machine,
            tabs: tabs,
            selectedTab: selected?.id,
            createdTabCount: max(saved.createdTabCount, tabs.map(\.id.number).max() ?? 0)
        )
    }

    /// What a saved tab has for being on the relay: its session to find again, with
    /// what the person had seen of its program, or what a new tab has there, or
    /// nothing.
    ///
    /// - Parameter machine: The machine the tab's workspace is on. A session that
    ///   was saved on another one, or on none, is not the tab's: looked for on the
    ///   workspace's machine it would be found gone, and a session of that name
    ///   started beside the one that runs elsewhere.
    private static func relay(of tab: SavedTab, behindRelay: Bool, onMachine machine: String?) -> TabRelay? {
        if let saved = tab.session, saved.machine == machine, let session = SessionID(saved: saved) {
            let seen = saved.seen.flatMap(ProgramActivity.init(savedOutcome:))

            return TabRelay(session: session, phase: .rejoining, outcomeSeenBefore: seen)
        }

        return behindRelay ? TabRelay() : nil
    }

    /// The session a tab runs in as it is kept, with the machine it is on and what
    /// the person had seen of the program in it, or `nil` for a tab that runs in none.
    private func savedSession(of tab: WorkspaceTab) -> SavedSession? {
        guard var saved = tab.relay?.session?.saved else {
            return nil
        }

        saved.machine = machine
        saved.seen = tab.seenOutcome?.savedOutcome

        return saved
    }
}
