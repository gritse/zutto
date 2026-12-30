//
//  RootScreen.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine
import ZuttoTerminal

/// The app's first screen: the welcome while there is no machine, the machines otherwise,
/// and why there are none to see when their list cannot be read. The demo has its list also
/// without a machine, as the way out of it is there.
///
/// The sheets are presented from here and from neither of the two: adding the first
/// machine or removing the last one takes one of them away while the sheet is still up,
/// and what presents a sheet takes it along.
struct RootScreen: View {
    @Environment(ZuttoStore.self) private var store
    @Environment(TerminalPictures.self) private var pictures
    @Environment(ShownStore.self) private var shown: ShownStore?
    @State private var sheet: MachineSheet?

    /// Whether the sheet that is up, or was last, is for a new machine.
    @State private var isAdding: Bool

    init(sheet: MachineSheet? = nil) {
        _sheet = State(initialValue: sheet)
        _isAdding = State(initialValue: sheet?.isNew == true)
    }

    var body: some View {
        ZStack {
            if let notice = StorageNotice(store.storage) {
                StorageScreen(notice: notice) { store.startOver() }
            } else if store.showsWelcome, !store.isDemo {
                WelcomeScreen(addMachine: { add() }, tryDemo: { shown?.tryDemo() }, about: { sheet = .about })
            } else {
                MachinesScreen(open: { sheet = .open($0) }, edit: { sheet = .edit($0) }, add: { add() }, notifications: { sheet = .notifications }, about: { sheet = .about })
            }
        }
        .task(id: store.knowsItsMachines ? store.machines.map(\.id) : nil) {
            await pictures.tidy(in: store)
        }
        .modifier(PicturesWhileAway(pictures: pictures))
        .modifier(NewMachineOffer {
            if sheet == nil {
                add()
            }
        })
        .sheet(item: $sheet, onDismiss: { sheetClosed() }) { sheet in
            switch sheet {
            case .add(let draft): AddMachineSheet(draft: draft)
            case .open(let machine): AddMachineSheet(machine: machine, beginsWithForm: false)
            case .edit(let machine): AddMachineSheet(machine: machine, beginsWithForm: true)
            case .notifications: NotificationsSheet()
            case .about: AboutSheet()
            }
        }
        .modifier(FailureAlert())
    }

    private func add() {
        isAdding = true
        sheet = .add(store.newMachineForm ?? .newMachine)
    }

    /// A form that was closed is not wanted, nor is a machine that is still only being tried
    /// then. A form that came while another sheet was up is offered now.
    private func sheetClosed() {
        if isAdding {
            isAdding = false
            store.newMachineForm = nil
        } else if store.newMachineForm != nil {
            add()
        }

        if let machine = store.newMachine {
            store.remove(machine.id)
        }
    }
}

#Preview("No machine") {
    let store = ZuttoStore.preview(.firstLaunch)

    RootScreen()
        .environment(store)
        .environment(TerminalPictures())
        .environment(MessageDrafts(store.messages))
}

#Preview("A list that cannot be read") {
    let store = ZuttoStore.preview(.unreadableList)

    RootScreen()
        .environment(store)
        .environment(TerminalPictures())
        .environment(MessageDrafts(store.messages))
}

#Preview("Machines") {
    let store = ZuttoStore.preview()

    RootScreen()
        .environment(store)
        .environment(TerminalPictures())
        .environment(MessageDrafts(store.messages))
}
