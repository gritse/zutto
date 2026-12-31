//
//  WindowView.swift
//  Zutto
//

import SwiftUI

/// The content of the app's window: a sidebar of workspaces and the selected workspace beside it.
struct WindowView: View {
    @Bindable private var store: WorkspacesStore

    @Environment(\.controlActiveState) private var controlActiveState

    /// Not the window's `colorScheme`, which the theme decides.
    @State private var systemAppearance = SystemAppearance()

    init(store: WorkspacesStore) {
        self.store = store
    }

    var body: some View {
        NavigationSplitView(columnVisibility: $store.isSidebarHidden.sidebarVisibility) {
            WorkspaceSidebar(store: store)
                // Without a toolbar the window's title bar stays slim, and ⌘B toggles the sidebar.
                .toolbar(removing: store.config.showsToolbar ? nil : .sidebarToggle)
                .sidebarStaysThroughWindowResizes()
                // Outside of `toolbar(removing:)`, which drops the widths set inside of it,
                // also when it removes nothing. The "+" in the toolbar fits from about 180
                // points, and with its arrow from `WorkspaceSidebar.widthForArrow`.
                .navigationSplitViewColumnWidth(min: 190, ideal: 240, max: 320)
        } detail: {
            if let note = store.catalogNote, store.catalogNoteFillsTheWindow {
                CatalogNoteView(note: note, config: store.config, isBar: false) {
                    store.send(.catalog(.retry(.thisMac)))
                }
            } else if let workspace = store.selectedWorkspace {
                VStack(spacing: 0) {
                    if let note = store.catalogNote {
                        CatalogNoteView(note: note, config: store.config, isBar: true) {
                            store.send(.catalog(.retry(.thisMac)))
                        }
                    }

                    WorkspaceView(
                        workspace: workspace,
                        panes: store.shownPanes,
                        note: store.areaNote,
                        terminal: { store.terminal(for: $0) },
                        config: store.config,
                        tabStrip: store.tabStrip,
                        mergeTargets: store.tabStripMergeTargets,
                        searchText: { $store[searchTextOf: $0] },
                        send: { store.send(.tabs($0, in: workspace.id)) },
                        resize: { store.send(.splitResized(split: $0.split, path: $0.path, ratio: $1)) },
                        resizeEnded: { store.send(.splitResizeEnded) }
                    )
                }
            } else {
                ContentUnavailableView("No Workspace Selected", systemImage: "sidebar.left")
            }
        }
        // SwiftUI gives the window this appearance, and takes back any other it is given.
        .preferredColorScheme(store.config.colorScheme(isMacDark: systemAppearance.isDark))
        .toolbarBackgroundVisibility(store.config.titlebarStyle.backgroundVisibility, for: .windowToolbar)
        .modifier(
            GhosttyImportAlerts(
                isOffered: $store.isOfferingGhosttyImport,
                summary: $store.ghosttyImportSummary,
                failure: $store.ghosttyImportFailure
            ) {
                store.send(.ghosttyImport(.accepted))
            }
        )
        .modifier(
            ClaudeSkillAlerts(
                isOffered: $store.isOfferingClaudeSkill,
                isClaudeMissing: $store.isClaudeMissing,
                isTabNotOpened: $store.isClaudeTabNotOpened,
                skillFolder: store.claudeSkillFolder,
                failure: $store.claudeSkillFailure,
                accept: { store.send(.claudeSkill(.accepted)) },
                openAnyway: { store.send(.claudeSkill(.openedAnyway)) }
            )
        )
        .modifier(ConfigFailureAlert(failure: $store.configOpenFailure))
        .modifier(RemotesQuestionAlert(question: $store.ownRemotesQuestion) { store.send(.remotes(.changeConfirmed)) })
        .modifier(ConfigFailureAlert(title: "remotes.json was not changed", failure: $store.remotesWriteFailure))
        .modifier(AgentUpdateAlert(notice: $store.agentUpdateNotice, version: Bundle.main.marketingVersion, releasePage: ReleasePage.ofThisApp.url))
        .modifier(DirectoryChooser(isPresented: $store.isChoosingDirectory) { store.send(.recentDirectories(.picked(path: $0))) })
        .sheet(item: $store.clipboardSheet) { item in
            ClipboardSheet(item: item) { answer in
                store.send(.clipboard(.answered(item.tab, number: item.number, answer)))
            }
        }
        .sheet(item: $store.newFolderSheet) { _ in
            NewFolderSheet(
                placeholder: WorkspaceFolder.defaultName,
                create: { store.send(.newFolderNamed($0)) },
                cancel: { store.send(.newFolderCancelled) }
            )
        }
        .sheet(item: $store.claudeImportSheet) { item in
            ClaudeImportSheet(
                claudeImport: item.claudeImport,
                setTicked: { store.send(.claudeImport(.setTicked($0, $1))) },
                confirm: { store.send(.claudeImport(.confirmed)) },
                cancel: { store.send(.claudeImport(.cancelled)) }
            )
        }
        .onWindowShouldClose {
            // Read before the request: the window does not wait for what comes of it.
            let mayClose = store.state.closing.windowMayClose

            store.send(.closing(.windowCloseRequested))

            return mayClose
        }
        .titlebarDoubleClickFollowsSystemSettings()
        .windowSize(
            store.windowGridToApply,
            config: store.config,
            isSidebarHidden: store.isSidebarHidden,
            showsTabStrip: store.tabStrip != nil
        ) {
            store.send(.windowSized)
        }
        .onAppear {
            // The settings come first, so the first terminal starts with them.
            store.send(.config(.appearanceChanged(isDark: systemAppearance.isDark)))
            store.send(.windowAppeared)
        }
        .onChange(of: systemAppearance.isDark) { _, isDark in
            store.send(.config(.appearanceChanged(isDark: isDark)))
        }
        .onChange(of: controlActiveState, initial: true) { _, controlActiveState in
            store.send(.windowActivityChanged(isActive: controlActiveState.isWindowActive))
        }
        .modifier(SettingsWindowOpener(store: store))
        .onWindowKeyChange { isKey in
            store.send(.windowKeyChanged(isKey: isKey))
        } minimized: { isMinimized in
            store.send(.windowMinimized(isMinimized))
        } covered: { isCovered in
            store.send(.windowCovered(isCovered))
        }
    }
}

#Preview {
    WindowView(store: .preview())
        .frame(width: 800, height: 400)
}
