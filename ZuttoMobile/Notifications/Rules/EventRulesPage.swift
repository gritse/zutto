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

    /// What the dots compare with.
    let usual: NotificationRules.Event

    var body: some View {
        Form {
            Section {
                RuleRow(title: "Has to Last", explanation: "Nothing comes for what is over sooner, as when you answer at once. “Never Comes” does not wait for it: being there as it happens is enough.", isChanged: event.wait != usual.wait) {
                    SecondsPicker(seconds: $event.wait, choices: SecondsPicker.short)
                }

                RuleRow(
                    title: "Waits at Most",
                    explanation: "A notification that waits as you are there comes after this long all the same, counted from when it happened.",
                    isChanged: event.longest != usual.longest
                ) {
                    LongestPicker(seconds: $event.longest)
                }
            }

            Section("While You Are at a Mac") {
                RuleRow(
                    title: "Notification",
                    explanation: "What becomes of it while you use a Mac whose Zutto is connected to that machine. “Tab Visible” means in Zutto’s window there.",
                    isChanged: event.atMac != usual.atMac
                ) {
                    MeanwhilePicker(meanwhile: $event.atMac)
                }

                RuleRow(
                    title: "Seen By",
                    explanation: "What says that you know already, so that it never comes. The key or the mouse counts in any app, once it happened. “Both” is one of them with the tab visible.",
                    isChanged: event.seenAtMac != usual.seenAtMac
                ) {
                    SeenPicker(seen: $event.seenAtMac, choices: NotificationRules.Seen.allCases)
                }

                RuleToggle(
                    title: "Rule of Its Own",
                    explanation: "When you count as being at a Mac is set for all three on the page before. This one can have its own.",
                    isChanged: event.ownAtMac != usual.ownAtMac,
                    isOn: hasOwnRule
                )

                if event.ownAtMac != nil {
                    AtMacRows(atMac: ownAtMac, hasNoLimit: true)
                }
            }

            Section("While This App Is Open") {
                RuleRow(
                    title: "Notification",
                    explanation: "What becomes of it while Zutto is in front on this iPhone. One that comes then is a banner without a sound. What counts as seen, below, does not come at all.",
                    isChanged: event.onPhone != usual.onPhone
                ) {
                    MeanwhilePicker(meanwhile: $event.onPhone)
                }

                RuleRow(title: "Seen By", explanation: "What says that you know already, so that it never comes, answered or not. “Tab Visible” means that its tab was on this iPhone’s screen for a second, when it happened or since.", isChanged: event.seenOnPhone != usual.seenOnPhone) {
                    SeenPicker(seen: $event.seenOnPhone, choices: [.never, .onScreen])
                }
            }
        }
        .animation(.default, value: event.ownAtMac == nil)
        .navigationTitle(Text(title))
        .navigationBarTitleDisplayMode(.inline)
    }

    /// Also while there is none: the rows are drawn once more as they go, and an optional's own
    /// binding ends the app then.
    private var ownAtMac: Binding<NotificationRules.AtMac> {
        Binding {
            event.ownAtMac ?? atMac
        } set: {
            if event.ownAtMac != nil {
                event.ownAtMac = $0
            }
        }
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
        EventRulesPage(title: "One Finished", event: $event, atMac: NotificationRules.usual.atMac, usual: NotificationRules.usual.finished)
    }
}

#endif
