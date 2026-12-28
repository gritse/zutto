//
//  AddMachineSheet.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine

/// Adding a machine, in two steps: the form, and how connecting to it goes. A new machine
/// is only tried: it is saved once it is connected, and whoever closes the sheet before
/// leaves nothing behind (`RootScreen`).
struct AddMachineSheet: View {
    @Environment(ZuttoStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    /// Whether the sheet is for a new machine, and not for one of the list.
    private let isNew: Bool

    @State private var draft: MachineDraft

    /// The machine that is being tried or edited: the form then changes it and adds no
    /// other.
    @State private var added: Machine.ID?

    /// The machine whose connecting is shown, over the form.
    @State private var path: [Machine.ID] = []

    init(draft: MachineDraft = .newMachine) {
        isNew = true
        _draft = State(initialValue: draft)
    }

    /// For a machine that is in the list: it begins with its form, or with how connecting
    /// to it goes, which has a button for the form where that can help.
    init(machine: Machine, beginsWithForm: Bool) {
        isNew = false
        _draft = State(initialValue: MachineDraft(machine))
        _added = State(initialValue: machine.id)
        _path = State(initialValue: beginsWithForm ? [] : [machine.id])
    }

    var body: some View {
        NavigationStack(path: $path) {
            MachineForm(draft: $draft, problems: problems)
                .navigationTitle(isSaved ? "Edit Machine" : "New Machine")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    MachineFormToolbar(isSaved: isSaved, canSave: problems.isEmpty, cancel: { dismiss() }, save: { save() })
                }
                .navigationDestination(for: Machine.ID.self) { id in
                    ConnectMachinePage(id: id, isNew: isNew, edit: { path = [] }, addAnother: { addAnother() }, finish: { dismiss() })
                }
        }
        .onChange(of: unfinished) { _, unfinished in
            if isNew {
                store.newMachineForm = unfinished
            }
        }
        .interactiveDismissDisabled(!isSaved && draft.hasTypedText)
        .holdsFailures()
    }

    /// Whether the machine is in the list, so that closing the sheet loses nothing.
    private var isSaved: Bool {
        added != nil && store.newMachine?.id != added
    }

    /// What was typed for a machine that is not in the list yet.
    private var unfinished: MachineDraft? {
        isSaved || !draft.hasTypedText ? nil : draft
    }

    /// What will not do yet, by field. Read in `body`, which is drawn again as it changes.
    private var problems: [MachineDraft.Field: MachineDraft.Problem] {
        store.problems(in: draft.named, editing: added)
    }

    /// Begins anew with an empty form.
    private func addAnother() {
        draft = .newMachine
        added = nil
        path = []
    }

    /// Tries the machine, as it is typed now, and goes on to how that goes.
    private func save() {
        if let added {
            guard store.change(added, to: draft.named) else {
                return
            }

            // A form that was sent on unchanged is still a wish to try.
            store.tryAgain(added)
        } else {
            added = store.add(draft.named)
        }

        if let added {
            path = [added]
        }
    }
}

#Preview("Empty") {
    AddMachineSheet()
        .environment(ZuttoStore.preview(.firstLaunch))
}

#Preview("Filled in") {
    AddMachineSheet(draft: .sample)
        .environment(ZuttoStore.preview(.firstLaunch))
}

#Preview("A host that is none") {
    AddMachineSheet(draft: .sampleWithBadHost)
        .environment(ZuttoStore.preview(.firstLaunch))
}

#Preview("A key that cannot be used") {
    AddMachineSheet()
        .environment(ZuttoStore.preview(.keyUnusable))
}
