//
//  WorkspaceSheet.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine

/// A workspace's name, colour and icon, changed together once they are saved. While its
/// machine takes no changes they wait here, as saving them would close the sheet and lose
/// them.
struct WorkspaceSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(ZuttoStore.self) private var store

    let workspace: Workspace

    @State private var draft: WorkspaceDraft
    @State private var old: WorkspaceDraft

    init(workspace: Workspace) {
        self.workspace = workspace
        _draft = State(initialValue: WorkspaceDraft(workspace))
        _old = State(initialValue: WorkspaceDraft(workspace))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    WorkspaceLookPreview(draft: $draft, prompt: workspace.label, runsClaudeCode: workspace.runsClaudeCode)
                } footer: {
                    if store.machine(workspace.id.machine)?.trouble != nil {
                        Text("The machine is not connected. You can save once it is again.")
                    }
                }

                Section {
                    WorkspaceColorRow(color: $draft.color)
                } header: {
                    DefaultHeader(title: "Color", isDefault: draft.color == nil) { draft.color = nil }
                }

                Section {
                    WorkspaceIconGrid(chosen: draft.icon, color: draft.color?.color ?? .accentColor) { draft.icon = $0 }
                } header: {
                    DefaultHeader(title: "Icon", isDefault: draft.icon == nil) { draft.icon = nil }
                }
            }
            .navigationTitle("Workspace")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", systemImage: "xmark", role: .cancel) { dismiss() }
                }

                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", systemImage: "checkmark") { save() }
                        .buttonStyle(.glassProminent)
                        .disabled(store.workspace(workspace.id)?.takesChanges != true)
                }
            }
        }
        .interactiveDismissDisabled(draft != old)
        .holdsFailures()
    }

    private func save() {
        if draft.save(over: old, of: workspace.id, in: store) {
            dismiss()
        }
    }
}

#Preview {
    let store = ZuttoStore.preview()

    if let workspace = store.machines[0].workspaces?.first {
        WorkspaceSheet(workspace: workspace)
            .environment(store)
    }
}
