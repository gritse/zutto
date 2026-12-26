//
//  TabPage.swift
//  ZuttoEngineDemo
//

import SwiftUI
import ZuttoEngine

/// Everything the engine says of one tab, and what can be changed of it. The tab
/// is looked up by its id, as a navigation path holds it: one that went shows that
/// it is gone.
struct TabPage: View {
    @Environment(ZuttoStore.self) private var store

    let id: WorkspaceTab.ID

    var body: some View {
        if let tab = store.tab(id) {
            List {
                Section("Tab") {
                    fact("Label", tab.label)
                    fact("Name", tab.name ?? "none")
                    fact("Folder", tab.directory ?? "not said")
                    fact("Workspace", store.workspace(tab.workspace)?.label ?? "gone")
                    fact("Machine", store.machine(id.machine)?.name ?? "gone")
                }

                Section {
                    NavigationLink("Terminal", value: Route.terminal(id))
                }

                Section("Changes") {
                    fact("Takes Changes", tab.takesChanges ? "yes" : "no")

                    RenameButton(name: tab.name) {
                        store.rename(id, to: $0)
                    }

                    Button("New Tab Beside It") {
                        store.newTab(in: tab.workspace, startingIn: tab.directory)
                    }

                    Menu {
                        ForEach(store.machine(id.machine)?.workspaces ?? []) { workspace in
                            Button(workspace.label) {
                                store.move([id], before: nil, in: workspace.id)
                            }
                        }
                    } label: {
                        // The whole row opens the menu, as a button's row does.
                        Text("Move to Workspace")
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }

                    Button("Start Again") {
                        store.startAgain(id)
                    }

                    CloseButton(title: "Close Tab…") {
                        store.closingQuestion(for: id)
                    }
                }

                Section("Its Program") {
                    fact("Signal", tab.signal?.words ?? "none")

                    if let since = tab.signalSince {
                        LabeledContent("Since") {
                            Text(since, style: .relative)
                        }
                    }

                    fact("Claude Code", tab.runsClaudeCode ? "yes" : "no")
                    fact("Session", phase(tab.phase))
                    fact("Running", tab.running.words)
                }
            }
            .navigationTitle(tab.label)
        } else {
            Text("This tab is gone.")
                .accessibilityIdentifier("tab gone")
        }
    }

    /// A row that is one element to whoever reads the screen, a test among them.
    private func fact(_ title: String, _ value: String) -> some View {
        LabeledContent(title, value: value)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("fact " + title)
    }

    private func phase(_ phase: WorkspaceTab.Phase) -> String {
        // `WorkspaceTab.Phase` is a closed enum: every case is listed.
        switch phase {
        case .starting: "starting"
        case .running: "running"
        case .ended(let ending): "ended: " + String(localized: ending.explanation)
        }
    }
}
