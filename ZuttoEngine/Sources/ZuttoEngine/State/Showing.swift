//
//  Showing.swift
//  ZuttoEngine
//

/// Writes into the store's objects what the state shows, and only what differs from
/// what they say already: so a property tells whoever read it when its value changed,
/// and nobody otherwise. The objects are written nowhere else, but for four things
/// of a terminal that never go through the state, which the tab's handler writes
/// straight into a `TabTerminal`: the inputs that were refused, the grid, who has
/// the keyboard, and `ctrl`.
///
/// For one id it hands out one object in the whole run: a tab, a workspace or a
/// folder that comes back, as after a change its machine refused, gets the object it
/// had, from a table that holds them weakly. A thing that went is out of every list
/// and of the store's lookups in the same pass, and its object keeps what it said
/// last.
///
/// The sums, a workspace's signal, a folder's counts, the store's tabs with news, are
/// written as values too, never worked out when they are read: a reader of one is
/// told when it changed, and does not depend on every tab below it.
final class Showing {
    /// What the objects say now.
    private var shown = Shown()

    /// How many tabs need the person on each machine that is connected, by the same lists.
    var needsYou: [Machine.ID: Int] {
        shown.needsYou
    }

    private var maker = ShownMaker()

    /// The objects of the machines that are listed, and of the one being tried.
    private var machines: [Machine.ID: Machine] = [:]

    private var folders = WeakTable<WorkspaceFolder.ID, WorkspaceFolder>()
    private var workspaces = WeakTable<Workspace.ID, Workspace>()
    private var tabs = WeakTable<WorkspaceTab.ID, WorkspaceTab>()

    /// The terminals of the tabs, each for as long as anyone holds it.
    private(set) var terminals = WeakTable<WorkspaceTab.ID, TabTerminal>()

    /// The tab whose terminal goes on saying what it said, whatever the state says
    /// meanwhile; `nil` for none, as in every store but a made-up terminal's, while
    /// what covers that terminal happens once more behind its first real picture.
    var heldTerminal: WorkspaceTab.ID?

    /// The workspaces and the tabs that are in a list now, which the store looks an
    /// id up in.
    private(set) var listedWorkspaces: [Workspace.ID: Workspace] = [:]
    private(set) var listedTabs: [WorkspaceTab.ID: WorkspaceTab] = [:]

    /// The machines whose lists are shown as they were when the lists were held,
    /// and are other ones by now.
    private var held: Set<Machine.ID> = []

    func show(_ state: MobileState, in store: ZuttoStore) {
        var (next, made) = maker.make(state, isDemo: store.isDemo)
        var letsGo = false

        // While the lists are held, each machine's list keeps what it had, where it
        // had it; let go, every list that was kept so is written as it is.
        if state.holdsLists {
            hold(&next, made: made)
        } else if !held.isEmpty {
            made.formUnion(held)
            held = []
            letsGo = true
        }

        if next.storage != shown.storage {
            store.storage = next.storage
        }

        if next.phoneKey != shown.phoneKey {
            store.phoneKey = next.phoneKey
        }

        if next.notifications != shown.notifications {
            store.notifications = next.notifications
        }

        if next.notificationTarget != shown.notificationTarget {
            store.notificationTarget = next.notificationTarget
        }

        if next.failed != shown.failed {
            store.failed = next.failed
        }

        var cameOrWent = false

        // Only a machine whose part was made anew can say anything else than before.
        for id in next.order + [next.tried].compactMap(\.self) where made.contains(id) || machines[id] == nil {
            guard let machine = next.machines[id] else {
                continue
            }

            let old = shown.machines[id]
            let object: Machine

            if let known = machines[id] {
                object = known
                write(machine, into: object, whichSays: old)
            } else {
                object = Machine(id: id, showing: machine)
                machines[id] = object
            }

            if machine.list != old?.list || object.items == nil && machine.list != nil {
                cameOrWent = write(machine.list, into: object, whichSays: old?.list) || cameOrWent
            }
        }

        if next.order != shown.order {
            store.machines = next.order.compactMap { machines[$0] }
        }

        if next.tried != shown.tried {
            store.newMachine = next.tried.flatMap { machines[$0] }
        }

        for id in shown.order + [shown.tried].compactMap(\.self) where next.machines[id] == nil {
            machines[id] = nil
            cameOrWent = forget(shown.machines[id]?.list) || cameOrWent
        }

        if next.counts != shown.counts {
            store.counts = next.counts
        }

        // A tab that came while the lists were held is news only once it is listed.
        if next.news != shown.news || letsGo {
            let news = next.news.compactMap { listedTabs[$0] }

            if news != store.tabsWithNews {
                store.tabsWithNews = news
            }
        }

        // Whoever looked an id up is told that something came or went.
        if cameOrWent {
            store.listChanges += 1
        }

        shown = next

        for terminal in terminals.objects where terminal.id != heldTerminal {
            write(TerminalShown(of: terminal.id, in: state), into: terminal)
        }
    }

    /// Keeps the lists as they are shown: a machine whose list changed keeps what
    /// its list had, in its places, with what each thing says now
    /// (`ListShown.holding`), and one of which nothing changed since keeps what is
    /// shown of it.
    private func hold(_ next: inout Shown, made: Set<Machine.ID>) {
        for id in next.order {
            guard let old = shown.machines[id]?.list, let now = next.machines[id]?.list else {
                held.remove(id)

                continue
            }

            if made.contains(id) {
                let kept = now.holding(old)

                next.machines[id]?.list = kept

                if kept == now {
                    held.remove(id)
                } else {
                    held.insert(id)
                }
            } else if held.contains(id) {
                next.machines[id]?.list = old
            }
        }

        held.formIntersection(next.order)
    }

    // MARK: The end of a held list

    // "To the end" is said by a person who sees a list: under a hold that is behind
    // the last thing shown there, and so before whatever came behind it meanwhile,
    // which is not shown yet. Asked of the machine as "the end", the thing would land
    // behind what the person never saw.

    /// The tab that a tab moved to the end of a workspace is to stand before, while
    /// its machine's list is held and is another by now; `nil` for the end as the
    /// machine has it. A tab that another Zutto split meanwhile ends behind its last
    /// pane, as no tab is put between two panes.
    ///
    /// - Parameter state: What the machine has now.
    func endShown(of workspace: Workspace.ID, without moving: [WorkspaceTab.ID], in state: MobileState) -> WorkspaceTab.ID? {
        guard held.contains(workspace.machine),
              let seen = shown.machines[workspace.machine]?.list?.shownWorkspaces[workspace]?.tabs,
              let tabs = state.list(of: workspace.machine)?.shownWorkspaces[workspace]?.tabs else {
            return nil
        }

        return Self.firstBehind(seen + seen.flatMap(state.panes(besides:)), in: tabs, without: moving)
    }

    /// The same for a workspace or a folder moved to the end of a place of a
    /// machine's list.
    func endShown(of place: ListPlace, without moving: [ListItem.ID], in state: MobileState) -> ListItem.ID? {
        guard held.contains(place.machine), let old = shown.machines[place.machine]?.list, let now = state.list(of: place.machine) else {
            return nil
        }

        let seen: [ListItem.ID]?
        let items: [ListItem.ID]?

        switch place {
        case .topLevel:
            seen = old.items
            items = now.items

        case .folder(let folder):
            seen = old.folders[folder]?.items
            items = now.folders[folder]?.items
        }

        guard let seen, let items else {
            return nil
        }

        return Self.firstBehind(seen, in: items, without: moving)
    }

    /// What stands behind everything that was seen of a list, of what stays where it
    /// is: `nil` when nothing does. The last place counts that has something seen in
    /// the list as it is now, not where the last thing seen is by now: another Zutto
    /// may have moved that one up, before others that were seen. When nothing that
    /// was seen is there any more, everything came since, and it is the first of all.
    nonisolated static func firstBehind<ID: Equatable>(_ seen: [ID], in now: [ID], without moving: [ID]) -> ID? {
        let stays = now.filter { !moving.contains($0) }

        guard let index = stays.lastIndex(where: seen.contains) else {
            return stays.first
        }

        return stays[(index + 1)...].first
    }

    // MARK: A terminal

    /// The terminal of a tab: the one there is while anyone holds it, or a fresh one
    /// that says what the state says now. Making one tells nobody. Whoever keeps
    /// neither the object nor a surface that shows it gets a fresh one each time,
    /// without what is kept in the object alone: `ctrl`, the wish for the keyboard,
    /// the count of what was refused.
    func terminal(for id: WorkspaceTab.ID, of state: MobileState, in store: ZuttoStore) -> TabTerminal {
        terminals.object(of: id) {
            TabTerminal(id: id, showing: TerminalShown(of: id, in: state), in: store)
        }
    }

    private func write(_ next: TerminalShown, into object: TabTerminal) {
        if next.cover != object.cover {
            object.cover = next.cover
        }

        if next.hasPicture != object.hasPicture {
            object.hasPicture = next.hasPicture
        }

        if next.takesInput != object.takesInput {
            object.takesInput = next.takesInput
        }

        if next.doubtful != object.doubt {
            object.doubt = next.doubtful
        }
    }

    // MARK: A machine

    private func write(_ next: MachineShown, into object: Machine, whichSays old: MachineShown?) {
        if next.name != old?.name {
            object.name = next.name
        }

        if next.host != old?.host {
            object.host = next.host
        }

        if next.port != old?.port {
            object.port = next.port
        }

        if next.user != old?.user {
            object.user = next.user
        }

        if next.system != old?.system {
            object.system = next.system
        }

        if next.standing != old?.standing {
            object.standing = next.standing
        }

        if next.hostKey != old?.hostKey {
            object.hostKey = next.hostKey
        }

        if next.hostKeyQuestion != old?.hostKeyQuestion {
            object.hostKeyQuestion = next.hostKeyQuestion
        }

        if next.changedHostKey != old?.changedHostKey {
            object.changedHostKey = next.changedHostKey
        }

        if next.agentVersion != old?.agentVersion {
            object.agentVersion = next.agentVersion
        }

        if next.endsAtLogout != old?.endsAtLogout {
            object.endsAtLogout = next.endsAtLogout
        }

        if next.sameAs != old?.sameAs {
            object.sameAs = next.sameAs
        }

        if next.connection != old?.connection {
            object.connectionShown = next.connection
        }

        if next.takesChanges != old?.takesChanges {
            object.takesChanges = next.takesChanges
        }

        if next.isListFromBefore != old?.isListFromBefore {
            object.isListFromBefore = next.isListFromBefore
        }
    }

    // MARK: A machine's list

    /// Writes a machine's list into its objects: the tabs first, then the workspaces
    /// that hold them, the folders that hold those, and the machine.
    ///
    /// - Returns: Whether a workspace or a tab came or went.
    private func write(_ next: ListShown?, into machine: Machine, whichSays old: ListShown?) -> Bool {
        guard let next else {
            // What a machine showed is dropped only with what was known of it.
            machine.items = nil
            machine.workspaces = nil
            machine.counts = TabCounts(tabs: 0)

            return forget(old)
        }

        var cameOrWent = false

        for (id, tab) in next.tabs where tab != old?.tabs[id] {
            let before = old?.tabs[id]
            let object = tabs.object(of: id) { WorkspaceTab(id: id, showing: tab) }

            // One that comes back says what it said last, which is what it is compared with.
            write(tab, into: object, whichSays: before ?? TabShown(object))

            if before == nil {
                listedTabs[id] = object
                cameOrWent = true
            }
        }

        for (id, workspace) in next.shownWorkspaces where workspace != old?.shownWorkspaces[id] {
            let before = old?.shownWorkspaces[id]
            let object = workspaces.object(of: id) { Workspace(id: id, showing: workspace) }

            write(workspace, into: object, whichSays: before ?? WorkspaceShown(object))

            if before == nil {
                listedWorkspaces[id] = object
                cameOrWent = true
            }
        }

        // A folder is held by the list it is in alone, and may move from one list to another in this pass:
        // every folder that stays is held here meanwhile, so that none goes between the two.
        let staying = next.folders.keys.compactMap { folders[$0] }

        defer {
            withExtendedLifetime(staying) {}
        }

        // A folder's items are folders too: each folder's object is there before any is filled.
        let changed = next.folders.filter { $0.value != old?.folders[$0.key] }
        var filled: [(WorkspaceFolder, FolderShown, FolderShown)] = []

        for (id, folder) in changed {
            let object = folders.object(of: id) { WorkspaceFolder(id: id, showing: folder) }

            filled.append((object, folder, old?.folders[id] ?? FolderShown(object)))
        }

        for (object, folder, before) in filled {
            write(folder, into: object, whichSays: before)
        }

        if next.items != old?.items || machine.items == nil {
            machine.items = next.items.compactMap(item)
        }

        if next.workspaces != old?.workspaces || machine.workspaces == nil {
            machine.workspaces = next.workspaces.compactMap { listedWorkspaces[$0] }
        }

        if next.counts != machine.counts {
            machine.counts = next.counts
        }

        // What went is out of the lookups in the same pass. Its object is as it was.
        for id in (old?.tabs ?? [:]).keys where next.tabs[id] == nil {
            listedTabs[id] = nil
            cameOrWent = true
        }

        for id in (old?.shownWorkspaces ?? [:]).keys where next.shownWorkspaces[id] == nil {
            listedWorkspaces[id] = nil
            cameOrWent = true
        }

        return cameOrWent
    }

    /// Takes what a machine listed out of the lookups, as the machine went or what
    /// was known of it was dropped.
    ///
    /// - Returns: Whether anything went.
    private func forget(_ list: ListShown?) -> Bool {
        guard let list, !(list.tabs.isEmpty && list.shownWorkspaces.isEmpty) else {
            return false
        }

        for id in list.tabs.keys {
            listedTabs[id] = nil
        }

        for id in list.shownWorkspaces.keys {
            listedWorkspaces[id] = nil
        }

        return true
    }

    /// The row of an id, of the objects there are.
    private func item(_ id: ListItem.ID) -> ListItem? {
        switch id {
        case .workspace(let id): workspaces[id].map(ListItem.workspace)
        case .folder(let id): folders[id].map(ListItem.folder)
        }
    }

    private func write(_ next: TabShown, into object: WorkspaceTab, whichSays old: TabShown) {
        if next.workspace != old.workspace {
            object.workspace = next.workspace
        }

        if next.label != old.label {
            object.label = next.label
        }

        if next.name != old.name {
            object.name = next.name
        }

        if next.directory != old.directory {
            object.directory = next.directory
        }

        if next.signal != old.signal {
            object.signal = next.signal
        }

        if next.signalSince != old.signalSince {
            object.signalSince = next.signalSince
        }

        if next.runsClaudeCode != old.runsClaudeCode {
            object.runsClaudeCode = next.runsClaudeCode
        }

        if next.phase != old.phase {
            object.phase = next.phase
        }

        if next.running != old.running {
            object.running = next.running
        }

        if next.takesChanges != old.takesChanges {
            object.takesChanges = next.takesChanges
        }
    }

    private func write(_ next: WorkspaceShown, into object: Workspace, whichSays old: WorkspaceShown) {
        if next.label != old.label {
            object.label = next.label
        }

        if next.name != old.name {
            object.name = next.name
        }

        if next.icon != old.icon {
            object.icon = next.icon
        }

        if next.color != old.color {
            object.color = next.color
        }

        if next.tabs != old.tabs {
            object.tabs = next.tabs.compactMap { tabs[$0] }
        }

        if next.signal != old.signal {
            object.signal = next.signal
        }

        if next.counts != old.counts {
            object.counts = next.counts
        }

        if next.runsClaudeCode != old.runsClaudeCode {
            object.runsClaudeCode = next.runsClaudeCode
        }

        if next.takesChanges != old.takesChanges {
            object.takesChanges = next.takesChanges
        }
    }

    private func write(_ next: FolderShown, into object: WorkspaceFolder, whichSays old: FolderShown) {
        if next.name != old.name {
            object.name = next.name
        }

        if next.items != old.items {
            object.items = next.items.compactMap(item)
        }

        if next.signal != old.signal {
            object.signal = next.signal
        }

        if next.counts != old.counts {
            object.counts = next.counts
        }

        if next.takesChanges != old.takesChanges {
            object.takesChanges = next.takesChanges
        }
    }
}

// What an object says, as the value it is compared with when it comes back.

extension TabShown {
    init(_ tab: WorkspaceTab) {
        self.init(
            workspace: tab.workspace, label: tab.label, name: tab.name, directory: tab.directory, signal: tab.signal,
            signalSince: tab.signalSince, runsClaudeCode: tab.runsClaudeCode, phase: tab.phase, running: tab.running,
            takesChanges: tab.takesChanges
        )
    }
}

extension WorkspaceShown {
    init(_ workspace: Workspace) {
        self.init(
            label: workspace.label, name: workspace.name, icon: workspace.icon, color: workspace.color, tabs: workspace.tabs.map(\.id),
            signal: workspace.signal, counts: workspace.counts, runsClaudeCode: workspace.runsClaudeCode,
            takesChanges: workspace.takesChanges
        )
    }
}

extension FolderShown {
    init(_ folder: WorkspaceFolder) {
        self.init(name: folder.name, items: folder.items.map(\.id), signal: folder.signal, counts: folder.counts, takesChanges: folder.takesChanges)
    }
}
