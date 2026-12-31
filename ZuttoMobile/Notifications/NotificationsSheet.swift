//
//  NotificationsSheet.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine

/// Whether the machines tell this phone when a tab needs the person, and where that stands with
/// each.
struct NotificationsSheet: View {
    @Environment(ZuttoStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let notifications = store.notifications

        NavigationStack {
            Form {
                NotificationsSwitchSection(notifications: notifications)

                if let problem = notifications.problem {
                    NotificationsProblemSection(problem: problem)
                }

                if !notifications.machines.isEmpty {
                    Section("Machines") {
                        ForEach(notifications.machines) { machine in
                            NotifyingMachineRow(machine: machine) { store.testNotifications(from: machine.id) }
                        }
                    }
                }

                #if DEBUG
                if notifications.canChange {
                    Section {
                        NavigationLink("Rules and Log") { RulesAndLogPage() }
                    }
                }
                #endif
            }
            .animation(.default, value: notifications.isOn)
            .navigationTitle("Notifications")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .close) { dismiss() }
                }
            }
        }
        .holdsFailures()
    }
}

#Preview("Four machines") {
    @Previewable @State var store = ZuttoStore.preview(.notifications)

    NotificationsSheet()
        .environment(store)
        .task {
            await store.director?.settle()
            store.turnNotifications(on: true)
        }
}

#Preview("Denied") {
    @Previewable @State var store = ZuttoStore.preview(.notificationsDenied)

    NotificationsSheet()
        .environment(store)
        .task {
            await store.director?.settle()
            store.turnNotifications(on: true)
        }
}

#Preview("Off") {
    NotificationsSheet()
        .environment(ZuttoStore.preview(.notifications))
}
