//
//  RootScreen.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine
import ZuttoTerminal

/// The app's first screen: the welcome while there is no machine, the machines otherwise,
/// and why there are none to see when their list cannot be read.
///
/// The sheets are presented from here and from neither of the two: adding the first
/// machine or removing the last one takes one of them away while the sheet is still up,
/// and what presents a sheet takes it along.
struct RootScreen: View {
    @Environment(ZuttoStore.self) private var store
    @Environment(TerminalPictures.self) private var pictures
    @State private var sheet: MachineSheet?

    init(sheet: MachineSheet? = nil) {
        _sheet = State(initialValue: sheet)
    }

    var body: some View {
        ZStack {
            if let notice = StorageNotice(store.storage) {
                StorageScreen(notice: notice) { store.startOver() }
            } else if store.showsWelcome {
                WelcomeScreen {
                    sheet = .add
                }
            } else {
                MachinesScreen(open: { sheet = .open($0) }, edit: { sheet = .edit($0) }, add: { sheet = .add })
            }
        }
        .task(id: store.knowsItsMachines ? store.machines.map(\.id) : nil) {
            await pictures.tidy(in: store)
        }
        .sheet(item: $sheet, onDismiss: { forgetNewMachine() }) { sheet in
            switch sheet {
            case .add: AddMachineSheet()
            case .open(let machine): AddMachineSheet(machine: machine, beginsWithForm: false)
            case .edit(let machine): AddMachineSheet(machine: machine, beginsWithForm: true)
            }
        }
        .modifier(FailureAlert())
    }

    /// A machine that is still only being tried when its sheet goes was not wanted.
    private func forgetNewMachine() {
        if let machine = store.newMachine {
            store.remove(machine.id)
        }
    }
}

#Preview("No machine") {
    RootScreen()
        .environment(ZuttoStore.preview(.firstLaunch))
        .environment(TerminalPictures())
}

#Preview("A list that cannot be read") {
    RootScreen()
        .environment(ZuttoStore.preview(.unreadableList))
        .environment(TerminalPictures())
}

#Preview("Machines") {
    RootScreen()
        .environment(ZuttoStore.preview())
        .environment(TerminalPictures())
}
