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
    func saved(withDirectories: Bool, withClaudeSessions: Bool = true) -> SavedWorkspace {
        SavedWorkspace(
            id: id,
            number: number == id ? nil : number,
            name: name,
            icon: icon?.symbol,
            color: color?.rawValue,
            tabs: tabs.map { tab in
                SavedTab(
                    number: tab.id.number,
                    name: tab.name,
                    directory: withDirectories ? tab.directory : nil,
                    claude: withClaudeSessions ? tab.claudeSession?.saved : nil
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
    /// Whether a tab is on the relay is not saved: each comes back with a fresh shell,
    /// which runs as the settings say now.
    ///
    /// - Parameters:
    ///   - withDirectories: Whether the tabs get their saved directories back.
    ///   - withClaudeSessions: Whether the tabs get their saved Claude Code sessions back.
    ///   - behindRelay: Whether the settings put a new tab's shell behind the relay. The
    ///     store starts the tabs' sessions while it takes the same action, with the same
    ///     settings, so a tab and its session cannot disagree.
    init(
        saved: SavedWorkspace,
        withDirectories: Bool = true,
        withClaudeSessions: Bool = true,
        behindRelay: Bool = false
    ) {
        let tabs = saved.tabs.map { tab in
            WorkspaceTab(
                id: WorkspaceTab.ID(workspace: saved.id, number: tab.number),
                name: tab.name,
                directory: withDirectories ? tab.directory : nil,
                claudeSession: withClaudeSessions ? tab.claude.map(ClaudeSession.init(saved:)) : nil,
                relay: behindRelay ? TabRelay() : nil
            )
        }

        let selected = tabs.first { $0.id.number == saved.selectedTab } ?? tabs.first

        self.init(
            id: saved.id,
            number: saved.number ?? saved.id,
            name: saved.name,
            icon: saved.icon.flatMap(WorkspaceIconChoice.init(symbol:)),
            color: saved.color.flatMap(WorkspaceColor.init(rawValue:)),
            tabs: tabs,
            selectedTab: selected?.id,
            createdTabCount: max(saved.createdTabCount, tabs.map(\.id.number).max() ?? 0)
        )
    }
}
