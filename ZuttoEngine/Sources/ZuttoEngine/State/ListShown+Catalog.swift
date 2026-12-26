//
//  ListShown+Catalog.swift
//  ZuttoEngine
//

internal import Foundation
internal import ZuttoClient
internal import ZuttoProtocol

// What a machine's list shows, made from what its agent told. The phone says the same
// as the Mac for the same tab: the labels, the signals and the order are worked out
// as the Mac's window works them out for a machine in its list, with the Mac's
// settings as they come (`workspace-title = tab`, no numbered tabs).

nonisolated extension ListShown {
    /// What the list of a machine shows, or `nil` until its agent ever told its
    /// catalog: "nothing yet" is not "empty".
    ///
    /// What a machine tells is another machine's text, and the shared library keeps
    /// it as it comes. A list has each thing once, and only what it reaches from its
    /// top: of what is told twice under one id the first counts; a workspace or a
    /// folder in a folder that is not there, or in itself, is in no list; a session is
    /// a tab only in a workspace that is listed; there are no more of each kind than a
    /// catalog takes, and no text is longer than an agent keeps it (`CatalogLimits`).
    /// An agent tells nothing else, so this changes nothing of what a Zutto shows.
    ///
    /// - Parameters:
    ///   - catalog: What the shared library's part of the state has of the machine.
    ///   - machine: The machine's id, which every id in the list names.
    ///   - name: What the machine is called, which a tab is called after until its
    ///     agent said where its shell is.
    ///   - directories: The folder each session's shell was last said to be in by
    ///     what the agent tells of what runs there (`MobileState.directories`).
    ///   - seen: The outcome the person saw of each session's program
    ///     (`MobileState.seen`).
    ///   - takesChanges: Whether a change can be asked of the machine now, which
    ///     each of its workspaces and tabs says.
    init?(
        _ catalog: MachineCatalog,
        of machine: Machine.ID,
        called name: String,
        directories: [String: String] = [:],
        seen: [String: SeenOutcome] = [:],
        takesChanges: Bool = false
    ) {
        guard let view = catalog.view else {
            return nil
        }

        self.catalog = view.id

        var workspacesSeen: Set<String> = []
        var foldersSeen: Set<String> = []

        let once = view.items.filter { item in
            switch item {
            case .workspace(let workspace):
                workspacesSeen.count < CatalogLimits.workspaces && workspacesSeen.insert(workspace.id).inserted

            case .folder(let folder):
                foldersSeen.count < CatalogLimits.folders && foldersSeen.insert(folder.id).inserted
            }
        }

        // Each folder is once among them and has one parent, so the way down from the top ends.
        let siblings = Dictionary(grouping: once, by: \.parent)

        func reached(in parent: String?) -> [CatalogWorkspace] {
            (siblings[parent] ?? []).flatMap { item -> [CatalogWorkspace] in
                switch item {
                case .workspace(let workspace): [workspace]
                case .folder(let folder): reached(in: folder.id)
                }
            }
        }

        let listed = reached(in: nil)
        let listedIDs = Set(listed.map(\.id))

        // A session whose id is no UUID is no tab, as on the Mac, whose window
        // could name no socket by it; and one in no workspace is none either.
        var sessionsSeen: Set<String> = []

        let sessions = view.sessions.filter { session in
            guard let workspace = session.workspace, listedIDs.contains(workspace), UUID(uuidString: session.id) != nil else {
                return false
            }

            return sessionsSeen.count < CatalogLimits.sessions && sessionsSeen.insert(session.id).inserted
        }

        let known = Dictionary(grouping: sessions, by: \.workspace)

        for session in sessions {
            let id = WorkspaceTab.ID(machine: machine, session: session.id)

            var tab = TabShown(session, in: catalog, of: machine, called: name, lastIn: directories[session.id], seen: seen[session.id])

            tab.takesChanges = takesChanges
            tabs[id] = tab
            order.append(id)
        }

        for workspace in listed {
            let id = Workspace.ID(machine: machine, workspace: workspace.id)
            let inIt = (known[workspace.id] ?? []).map { WorkspaceTab.ID(machine: machine, session: $0.id) }
            let shown = inIt.compactMap { tabs[$0] }
            let named = workspace.name.map { Self.bounded($0, bytes: CatalogLimits.textBytes) }

            // Until the person names it, a workspace is called after its first tab, and
            // "Workspace N" without one.
            shownWorkspaces[id] = WorkspaceShown(
                label: Self.text(named) ?? shown.first?.label ?? Self.numbered(workspace.number),
                name: named,
                icon: workspace.icon.flatMap(WorkspaceIconChoice.init(symbol:))?.symbol,
                color: workspace.color.flatMap(ZuttoClient.WorkspaceColor.init(rawValue:)).map { WorkspaceColor($0) },
                tabs: inIt,
                signal: shown.compactMap(\.signal).max(),
                counts: TabCounts(of: shown.map(\.signal)),
                runsClaudeCode: shown.contains(where: \.runsClaudeCode),
                takesChanges: takesChanges
            )
        }

        // What is in a folder, and the workspaces in it at any depth, in the list's order.
        func fill(_ parent: String?) -> (items: [ListItem.ID], workspaces: [Workspace.ID]) {
            var items: [ListItem.ID] = []
            var listed: [Workspace.ID] = []

            for item in siblings[parent] ?? [] {
                switch item {
                case .workspace(let workspace):
                    let id = Workspace.ID(machine: machine, workspace: workspace.id)

                    items.append(.workspace(id))
                    listed.append(id)

                case .folder(let folder):
                    let id = WorkspaceFolder.ID(machine: machine, folder: folder.id)
                    let inside = fill(folder.id)
                    let shown = inside.workspaces.compactMap { shownWorkspaces[$0] }

                    folders[id] = FolderShown(
                        name: Self.bounded(folder.name, bytes: CatalogLimits.textBytes),
                        items: inside.items,
                        signal: shown.compactMap(\.signal).max(),
                        counts: shown.reduce(TabCounts(tabs: 0)) { $0 + $1.counts },
                        takesChanges: takesChanges
                    )

                    items.append(.folder(id))
                    listed += inside.workspaces
                }
            }

            return (items, listed)
        }

        (items, workspaces) = fill(nil)

        let signals = order.map { tabs[$0]?.signal }

        counts = TabCounts(of: signals)

        news = zip(order, signals).compactMap { tab, signal in
            signal.flatMap { $0.isNews ? TabNews(tab: tab, signal: $0) : nil }
        }
    }

    /// A text that says something, or `nil` for none and for an empty one.
    fileprivate static func text(_ text: String?) -> String? {
        guard let text, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return nil
        }

        return text
    }

    /// A text as an agent keeps it (`CatalogLimits.kept`): without control characters
    /// and cut to so many bytes. What an agent tells is so already, which its bytes
    /// say without a text being made anew.
    fileprivate static func bounded(_ text: String, bytes limit: Int) -> String {
        isAsKept(text, bytes: limit) ? text : CatalogLimits.kept(text, bytes: limit)
    }

    /// Whether a text is as an agent keeps it already.
    private static func isAsKept(_ text: String, bytes limit: Int) -> Bool {
        text.utf8.count <= limit && !text.utf8.contains { $0 < 0x20 || $0 == 0x7F }
    }

    /// What a program reported as an agent keeps it: no more records than it keeps,
    /// their texts bounded, and of the times those of the states this app knows,
    /// each after 1970. What an agent tells is so already.
    static func bounded(_ records: [CatalogProgramStatus]) -> [CatalogProgramStatus] {
        let areAsKept = records.count <= CatalogLimits.statusRecords && records.allSatisfy { record in
            isAsKept(record.id, bytes: CatalogLimits.statusIDBytes)
                && isAsKept(record.state, bytes: CatalogLimits.statusTextBytes)
                && isAsKept(record.app ?? "", bytes: CatalogLimits.statusAppBytes)
                && record.entered?.isEmpty != true
                && (record.entered ?? [:]).allSatisfy { RelayProgramStatus.State(rawValue: $0.key) != nil && $0.value > 0 }
        }

        return areAsKept ? records : CatalogLimits.kept(records)
    }

    /// What a workspace without a name and without tabs is called.
    private static func numbered(_ number: Int) -> String {
        String(format: String(localized: .engine("Workspace %lld")), number)
    }
}

nonisolated extension TabShown {
    /// What a tab shows of its session, as the machine's agent told it.
    ///
    /// - Parameters:
    ///   - last: The folder its shell was last said to be in by what the agent
    ///     tells of what runs there.
    ///   - seen: The outcome of its program that the person saw.
    init(
        _ session: CatalogSession,
        in catalog: MachineCatalog,
        of machine: Machine.ID,
        called name: String,
        lastIn last: String? = nil,
        seen: SeenOutcome? = nil
    ) {
        // Bounded as an agent keeps them, which changes nothing of what an agent tells.
        let records = ListShown.bounded(catalog.statuses[session.id] ?? [])
        let status = ProgramStatus(records)
        let facts = catalog.facts[session.id].map(CatalogLimits.kept)
        let named = session.name.map { ListShown.bounded($0, bytes: CatalogLimits.textBytes) }
        let title = catalog.titles[session.id].map { ListShown.bounded($0, bytes: CatalogLimits.titleBytes) }

        // The agent says where the shell is now. When it cannot, the tab goes on
        // showing where it last said, as on the Mac; before it said anything, where
        // the catalog last kept it.
        let directory = [facts?.directory, last, session.directory].compactMap { $0 }.first { !$0.isEmpty && $0.utf8.count <= CatalogLimits.directoryBytes }

        workspace = Workspace.ID(machine: machine, workspace: session.workspace ?? "")
        self.name = named
        self.directory = directory

        // Its name, else its terminal's title, else its folder, and its machine's
        // name until the agent said one: never a position, and never empty.
        label = ListShown.text(named)
            ?? ListShown.text(title)
            ?? ListShown.text(directory.map { ListShown.bounded($0, bytes: CatalogLimits.directoryBytes) })
            ?? name

        // Seen is the same outcome of the same moment: one that began anew is news.
        signal = TabSignal(status, outcomeWasSeen: seen != nil && seen == SeenOutcome(records))
        signalSince = signal.flatMap { Self.since($0, in: records) }
        runsClaudeCode = status?.reportsAsClaudeCode == true

        // Only a session that is said to have ended has: a state a later agent may
        // have and this app does not know is one that runs, as on the Mac.
        if session.state == .ended {
            phase = .ended(WorkspaceTab.Ending(session.endReason))
            running = .nothing
        } else {
            phase = catalog.isStarting(session.id) ? .starting : .running
            running = WorkspaceTab.Running(facts)
        }
    }

    /// Since when the record that gives the signal says what the signal says. The
    /// records are read as the status is: those whose state this app knows, the
    /// first without an id the program's own, the others the tasks it started. A tab
    /// that needs the person does so for the program or for a task: it says the
    /// earliest moment the agent said of those that are blocked. Any other signal is
    /// the program's own. `nil` where the agent said no time.
    private static func since(_ signal: TabSignal, in records: [CatalogProgramStatus]) -> Date? {
        let known = records.filter { RelayProgramStatus.State(rawValue: $0.state) != nil }

        guard let program = known.first(where: \.id.isEmpty) else {
            return nil
        }

        let blocked = RelayProgramStatus.State.blocked.rawValue

        let moments = signal == .needsYou
            ? ([program] + known.filter { !$0.id.isEmpty }).filter { $0.state == blocked }.compactMap { $0.entered?[blocked] }
            : [program.entered?[program.state]].compactMap { $0 }

        return moments.min().map { Date(timeIntervalSince1970: Double($0) / 1000) }
    }
}

nonisolated extension TabSignal {
    /// What a tab's dot says of the status its program reports, as the Mac's does:
    /// a program that finished or failed is idle again once the person saw it, in
    /// the tab's terminal.
    init?(_ status: ProgramStatus?, outcomeWasSeen: Bool) {
        guard let signal = ZuttoClient.TabSignal(status, outcomeWasSeen: outcomeWasSeen) else {
            return nil
        }

        switch signal {
        case .idle: self = .idle
        case .finished: self = .finished
        case .working: self = .working
        case .failed: self = .failed
        case .needsInput: self = .needsYou
        }
    }
}

nonisolated extension WorkspaceTab.Running {
    /// What runs in a session, by what its agent saw from outside; not known where
    /// it did not look or could not tell.
    init(_ facts: CatalogFacts?) {
        switch facts?.atPrompt {
        case true?:
            self = .prompt

        case false?:
            let name = facts?.executable.map { ($0 as NSString).lastPathComponent } ?? ""

            self = name.isEmpty ? .unknown : .program(name)

        case nil:
            self = .unknown
        }
    }
}

nonisolated extension WorkspaceTab.Ending {
    /// Why a session ended, by the word its agent keeps with it.
    init(_ reason: CatalogEndReason?) {
        switch reason {
        case .exited?: self = .shellEnded
        case .lost?: self = .lost
        case .asked?: self = .asked
        case .renewing?: self = .renewing
        default: self = .unknown
        }
    }
}
