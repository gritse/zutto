//
//  MachinesScreen.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine
import ZuttoTerminal

/// The machines, each a section with its workspaces and folders. Several workspaces can
/// be selected, of any machines that are connected, and closed at once. Filtered, it has
/// the tabs that want something of the person in their place.
struct MachinesScreen: View {
    @Environment(ZuttoStore.self) private var store
    @Environment(TerminalPictures.self) private var pictures
    @Environment(MessageDrafts.self) private var drafts

    /// What it begins with. Whoever wants another beginning makes the screen anew (`id`).
    private let start: ListStart

    let open: (Machine) -> Void
    let edit: (Machine) -> Void
    let add: () -> Void
    let notifications: () -> Void
    let about: () -> Void

    /// Called when the tab a notification led to turns out to be closed.
    private let tabWasClosed: () -> Void

    /// The tab whose terminal is open.
    @State private var path: [WorkspaceTab.ID]

    /// The tab a notification led to.
    @State private var awaited: AwaitedTab

    /// The tab that is shown, for the next run (`TerminalScreen` says it, too).
    @SceneStorage(OpenTab.key) private var openTab = ""

    /// What is collapsed, which outlasts the list: editing and the filter put others in its place.
    @State private var collapsed = CollapsedItems()

    /// The same for the next run.
    @SceneStorage(CollapsedItems.key) private var keptCollapsed = CollapsedItems()

    /// Whether only the tabs are shown that want something of the person, and which others.
    @State private var filter = NewsFilter()

    /// Whether machines are edited and workspaces put in another order.
    @State private var isEditing = false

    /// The system's mode in which rows are ticked.
    @State private var editMode = EditMode.inactive
    @State private var selection = ListSelection()

    /// The machine a new folder is for, and whether its name is asked.
    @State private var folderMachine: Machine.ID?
    @State private var isNamingFolder = false

    @State private var unreached = UnreachedMachines()

    init(
        start: ListStart = .lastTab,
        open: @escaping (Machine) -> Void,
        edit: @escaping (Machine) -> Void,
        add: @escaping () -> Void,
        notifications: @escaping () -> Void,
        about: @escaping () -> Void,
        tabWasClosed: @escaping () -> Void = {}
    ) {
        self.start = start
        self.open = open
        self.edit = edit
        self.add = add
        self.notifications = notifications
        self.about = about
        self.tabWasClosed = tabWasClosed

        var tab: WorkspaceTab.ID?

        if case .tab(let id) = start {
            tab = id
        }

        _path = State(initialValue: tab.map { [$0] } ?? [])
        _awaited = State(initialValue: AwaitedTab(tab))
    }

    var body: some View {
        NavigationStack(path: $path) {
            ZStack {
                if isEditing {
                    EditingList(isReached: { isReached($0) }, edit: edit, add: add)
                } else if filter.isOn {
                    NewsList(filter: filter, openTab: { path = [$0] }, add: add)
                } else {
                    List(selection: $selection[in: folders]) {
                        if store.isDemo {
                            DemoSection()
                                .selectionDisabled()
                        }

                        if store.storage == .notSaved {
                            NotSavedSection()
                                .selectionDisabled()
                        }

                        if store.isDemo, store.machines.isEmpty {
                            DemoIsEmptySection(add: add)
                                .selectionDisabled()
                        }

                        ForEach(store.machines) { machine in
                            MachineSection(
                                machine: machine,
                                isReached: isReached(machine),
                                open: { open(machine) },
                                openTab: { path = [$0] }
                            )
                        }
                    }
                    .environment(\.editMode, $editMode)
                    .environment(\.collapsedItems, $collapsed)
                }
            }
            .navigationTitle(editMode.isEditing ? Text("\(selected.count) Selected") : Text(verbatim: ""))
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: WorkspaceTab.ID.self) { id in
                // Another tab in its place is another screen: it keeps the tab it began with.
                TerminalScreen(id: id, pictures: pictures, drafts: drafts)
                    .id(id)
            }
            .toolbar {
                if isEditing {
                    EditingToolbar(machines: store.machines, makeFolder: { askForFolder(on: $0) }, finish: { setEditing(false) })
                } else if editMode.isEditing {
                    SelectingToolbar(
                        workspaces: selected,
                        isAllSelected: selection.isAll(on: store.machines),
                        toggleAll: { selection.toggleAll(on: store.machines) },
                        finish: { finishSelecting() }
                    )
                } else {
                    MachineListToolbar(
                        machines: store.machines,
                        filter: $filter,
                        canSelect: !ListSelection.selectable(on: store.machines).isEmpty && !filter.isOn,
                        select: { select() },
                        edit: { setEditing(true) },
                        add: add,
                        notifications: notifications,
                        about: about,
                        makeWorkspace: { makeWorkspace(on: $0) },
                        makeFolder: { askForFolder(on: $0) }
                    )
                }
            }
        }
        .renameAlert(title: "New Folder", name: "", prompt: ZuttoStore.newFolderName, button: "Create", isPresented: $isNamingFolder) { name in
            makeFolder(named: name)
        }
        .onChange(of: awaitedCover, initial: true) {
            if awaited.look(at: awaitedCover?.cover, isOpen: awaitedCover?.isOpen == true) {
                tabWasClosed()
            }
        }
        .onAppear {
            if store.keepsUnfinished {
                collapsed = keptCollapsed
            }

            openLastTab()
        }
        .onChange(of: collapsed) {
            if store.keepsUnfinished {
                keptCollapsed = collapsed
            }
        }
        .onChange(of: path.isEmpty) {
            if path.isEmpty {
                openTab = ""
            }
        }
        .onChange(of: standings, initial: true) {
            unreached.note(standings)
        }
        .task(id: path) {
            // Back from a terminal, whose tab or others may have been closed.
            if path.isEmpty {
                await pictures.tidy(in: store)
            }
        }
    }

    /// What covers the tab that is awaited, and whether it is open.
    private struct AwaitedCover: Equatable {
        let cover: TerminalCover?
        let isOpen: Bool
    }

    private var awaitedCover: AwaitedCover? {
        awaited.id.map { AwaitedCover(cover: store.terminal(for: $0).cover, isOpen: path == [$0]) }
    }

    /// Opens the tab that was shown when the app ended, if it is in its machine's list, and
    /// nothing else is to be opened.
    private func openLastTab() {
        guard start == .lastTab, store.notificationTarget == nil, store.keepsUnfinished, path.isEmpty, let tab = WorkspaceTab.ID(rawValue: openTab), store.tab(tab) != nil else {
            openTab = path.first?.rawValue ?? ""

            return
        }

        var transaction = Transaction()

        transaction.disablesAnimations = true

        withTransaction(transaction) {
            path = [tab]
        }
    }

    /// Whether a machine's list is how it is now, or only being caught up with.
    private func isReached(_ machine: Machine) -> Bool {
        !unreached.contains(machine.id) && !machine.isListFromBefore
    }

    private var standings: [Machine.ID: Standing] {
        Dictionary(uniqueKeysWithValues: store.machines.map { ($0.id, $0.standing) })
    }

    private var folders: [ListItem.ID: Set<ListItem.ID>] {
        store.machines.flatMap { $0.items ?? [] }.folderContents
    }

    private var selected: [Workspace] {
        selection.workspaces(on: store.machines)
    }

    /// Makes a workspace and opens its terminal. What went wrong is said by the
    /// failure's own notice.
    private func makeWorkspace(on machine: Machine) {
        if let tab = store.newWorkspace(on: machine.id) {
            path = [tab]
        }
    }

    private func askForFolder(on machine: Machine) {
        folderMachine = machine.id
        isNamingFolder = true
    }

    private func makeFolder(named typed: String) {
        guard let folderMachine else {
            return
        }

        withAnimation {
            _ = store.makeFolder(on: folderMachine, named: typed)
        }
    }

    private func setEditing(_ edits: Bool) {
        withAnimation {
            isEditing = edits
        }
    }

    private func select() {
        withAnimation {
            editMode = .active
        }
    }

    private func finishSelecting() {
        withAnimation {
            editMode = .inactive
            selection = ListSelection()
        }
    }
}

#Preview {
    let store = ZuttoStore.preview()

    MachinesScreen(open: { _ in }, edit: { _ in }, add: {}, notifications: {}, about: {})
        .environment(store)
        .environment(TerminalPictures())
        .environment(MessageDrafts(store.messages))
}

#Preview("Machines in trouble") {
    let store = ZuttoStore.preview(.troubles)

    MachinesScreen(open: { _ in }, edit: { _ in }, add: {}, notifications: {}, about: {})
        .environment(store)
        .environment(TerminalPictures())
        .environment(MessageDrafts(store.messages))
}
