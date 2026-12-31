//
//  RulesAndLogPage.swift
//  Zutto
//

#if DEBUG

import SwiftUI
import ZuttoEngine

/// When this phone is told, for the one who tries the rules out, and what each machine wrote down
/// of why it was told or not. In a Debug build alone: whoever has the app goes by the usual rules.
struct RulesAndLogPage: View {
    @Environment(ZuttoStore.self) private var store

    var body: some View {
        let notifications = store.notifications

        Form {
            Section("When Something Happens") {
                EventRulesLink(title: "A Tab Needs You", event: rules.needsYou, atMac: notifications.rules.atMac)
                EventRulesLink(title: "One Failed", event: rules.failed, atMac: notifications.rules.atMac)
                EventRulesLink(title: "One Finished", event: rules.finished, atMac: notifications.rules.atMac)
            }

            Section("You Are at a Mac") {
                AtMacRows(atMac: rules.atMac)

                RuleRow(
                    title: "Told After You Left",
                    explanation: "A notification that waited for you comes this long after you left. If you are back by then, it goes on waiting. After closing the lid it comes at once."
                ) {
                    SecondsPicker(seconds: rules.settle, choices: SecondsPicker.short)
                }
            }

            Section {
                Button("Back to the Usual") { store.setNotificationRules(.usual) }
                    .disabled(notifications.rules.areUsual)
            }

            let machines = notifications.machines.filter(\.tellsItself)

            if !machines.isEmpty {
                Section {
                    ForEach(machines) { MachineRulesLink(machine: $0) }
                } header: {
                    Text("Machines")
                } footer: {
                    Text("Open one to read why a notification came, or why not.")
                }
            }
        }
        .navigationTitle("Rules and Log")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var rules: Binding<NotificationRules> {
        Binding {
            store.notifications.rules
        } set: {
            store.setNotificationRules($0)
        }
    }
}

#Preview {
    @Previewable @State var store = ZuttoStore.preview(.notifications)

    NavigationStack {
        RulesAndLogPage()
    }
    .environment(store)
    .task {
        await store.director?.settle()
        store.turnNotifications(on: true)
    }
}

#endif
