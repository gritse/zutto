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

    /// Whether the sheet that goes is closed for a notification: the person did not say that
    /// they do not want what they typed.
    @State private var isClosedForNotification = false

    /// How the list begins, and how often a notification had it begin anew.
    @State private var start = ListStart.lastTab
    @State private var beginnings = 0

    /// Whether the person is told that the tab they came for was closed.
    @State private var tabWasClosed = false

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
                // Made anew it takes along whatever the person had open over it.
                MachinesScreen(
                    start: start,
                    open: { sheet = .open($0) },
                    edit: { sheet = .edit($0) },
                    add: { add() },
                    notifications: { sheet = .notifications },
                    about: { sheet = .about },
                    tabWasClosed: { tabWasClosed = true }
                )
                .id(beginnings)
            }
        }
        // The list that comes back once there is a machine again is another one, and what a
        // notification led to long ago is not opened in it.
        .onChange(of: showsList) {
            if !showsList {
                start = .list
            }
        }
        .onChange(of: store.notificationTarget, initial: true) {
            show(store.notificationTarget)
        }
        .task(id: store.knowsItsMachines ? store.machines.map(\.id) : nil) {
            await pictures.tidy(in: store)
        }
        .modifier(PicturesWhileAway(pictures: pictures))
        .modifier(NewMachineOffer {
            if sheet == nil, store.notificationTarget == nil, start == .lastTab {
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
        .modifier(ClosedTabAlert(tabWasClosed: $tabWasClosed))
        .modifier(FailureAlert())
    }

    /// Whether the list is there, and neither the welcome nor why there is no list.
    private var showsList: Bool {
        StorageNotice(store.storage) == nil && (!store.showsWelcome || store.isDemo)
    }

    /// Shows what the notification that was tapped leads to, in place of whatever is open.
    private func show(_ target: NotificationTarget?) {
        switch target {
        case nil, .awaited: return
        case .tab(let tab): start = .tab(tab)
        case .closedTab, .list, .notifications: start = .list
        }

        let next: MachineSheet? = target == .notifications ? .notifications : nil

        beginnings += 1
        // Another tap may come while the sheet that the first one closed is on its way out.
        isClosedForNotification = isClosedForNotification || sheet != nil && sheet?.id != next?.id
        sheet = next
        tabWasClosed = target == .closedTab
        store.showedNotificationTarget()
    }

    private func add() {
        isAdding = true
        sheet = .add(store.newMachineForm ?? .newMachine)
    }

    /// A form that was closed is not wanted, nor is a machine that is still only being tried
    /// then. A form that came while another sheet was up is offered now. One that was closed for
    /// a notification is kept, and is offered with "Add Machine" and at the next start.
    private func sheetClosed() {
        let isWanted = isClosedForNotification

        isClosedForNotification = false

        if isAdding {
            isAdding = false

            if !isWanted {
                store.newMachineForm = nil
            }
        } else if !isWanted, store.newMachineForm != nil {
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
