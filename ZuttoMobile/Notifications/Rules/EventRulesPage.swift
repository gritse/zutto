//
//  EventRulesPage.swift
//  Zutto
//

#if DEBUG

import SwiftUI
import ZuttoEngine

/// The rules for one of the things that happen: how long it has to last, and what becomes of its
/// notification while somebody is at a Mac or has this app open.
struct EventRulesPage: View {
    let title: LocalizedStringResource
    @Binding var event: NotificationRules.Event

    /// When somebody counts as being at a Mac for all three, which one of its own begins as.
    let atMac: NotificationRules.AtMac

    var body: some View {
        Form {
            Section {
                RuleRow(title: "Has to Last", explanation: "Nothing comes for what is over sooner, as when you answer at once. What becomes of the rest is decided only then, by where you are at that moment.") {
                    SecondsPicker(seconds: $event.wait, choices: SecondsPicker.short)
                }

                RuleRow(
                    title: "Waits at Most",
                    explanation: "A notification that waits as you are there comes after this long all the same, counted from when it happened."
                ) {
                    LongestPicker(seconds: $event.longest)
                }
            }

            Section("While You Are at a Mac") {
                RuleRow(
                    title: "Notification",
                    explanation: "What becomes of it while you use a Mac whose Zutto is connected to that machine. “Tab Visible” means in Zutto’s window there."
                ) {
                    MeanwhilePicker(meanwhile: $event.atMac)
                }

                RuleRow(
                    title: "Seen By",
                    explanation: "What says that you know already, so that it never comes. The key or the mouse counts in any app, once it happened. “Both” is one of them with the tab visible."
                ) {
                    SeenPicker(seen: $event.seenAtMac, choices: NotificationRules.Seen.allCases)
                }

                RuleToggle(
                    title: "Rule of Its Own",
                    explanation: "When you count as being at a Mac is set for all three on the page before. This one can have its own.",
                    isOn: hasOwnRule
                )

                if let own = Binding($event.ownAtMac) {
                    AtMacRows(atMac: own, hasNoLimit: true)
                }
            }

            Section("While This App Is Open") {
                RuleRow(
                    title: "Notification",
                    explanation: "What becomes of it while Zutto is in front on this iPhone. One that comes then is a banner without a sound."
                ) {
                    MeanwhilePicker(meanwhile: $event.onPhone)
                }

                RuleRow(title: "Seen By", explanation: "“Tab Visible” means that its tab was on this iPhone’s screen when it happened, or since.") {
                    SeenPicker(seen: $event.seenOnPhone, choices: [.never, .onScreen])
                }
            }
        }
        .animation(.default, value: event.ownAtMac == nil)
        .navigationTitle(Text(title))
        .navigationBarTitleDisplayMode(.inline)
    }

    private var hasOwnRule: Binding<Bool> {
        Binding {
            event.ownAtMac != nil
        } set: {
            event.ownAtMac = $0 ? atMac : nil
        }
    }
}

#Preview {
    @Previewable @State var event = NotificationRules.usual.finished

    NavigationStack {
        EventRulesPage(title: "One Finished", event: $event, atMac: NotificationRules.usual.atMac)
    }
}

#endif
