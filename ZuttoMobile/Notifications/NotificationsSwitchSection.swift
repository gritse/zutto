//
//  NotificationsSwitchSection.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine

/// The switch, what else the person wants to hear of once it is on, and before that what it
/// does and who can read it.
struct NotificationsSwitchSection: View {
    @Environment(ZuttoStore.self) private var store

    let notifications: Notifications

    var body: some View {
        Section {
            Toggle("When a Tab Needs You", isOn: isOn)
                .disabled(!notifications.canChange)

            if notifications.isOn {
                Toggle("Also When One Failed", isOn: tellsFailed)
                Toggle("Also When One Finished", isOn: tellsFinished)
            }
        } footer: {
            if !notifications.isOn {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Get a notification when a program waits for you, also when Zutto is closed.")
                    Text("Your machines encrypt it. Zutto’s server and Apple pass it on and cannot read it.")
                }
            }
        }
    }

    private var isOn: Binding<Bool> {
        Binding {
            notifications.isOn
        } set: {
            store.turnNotifications(on: $0)
        }
    }

    private var tellsFailed: Binding<Bool> {
        Binding {
            notifications.tellsFailed
        } set: {
            store.notify(ofFailed: $0, ofFinished: notifications.tellsFinished)
        }
    }

    private var tellsFinished: Binding<Bool> {
        Binding {
            notifications.tellsFinished
        } set: {
            store.notify(ofFailed: notifications.tellsFailed, ofFinished: $0)
        }
    }
}

#Preview {
    Form {
        NotificationsSwitchSection(notifications: Notifications())
    }
    .environment(ZuttoStore.preview())
}
