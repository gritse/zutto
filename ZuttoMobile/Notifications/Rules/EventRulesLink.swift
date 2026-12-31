//
//  EventRulesLink.swift
//  Zutto
//

#if DEBUG

import SwiftUI
import ZuttoEngine

/// The way to the rules for one of the things that happen, with how long that has to last.
struct EventRulesLink: View {
    let title: LocalizedStringResource
    @Binding var event: NotificationRules.Event
    let atMac: NotificationRules.AtMac
    let usual: NotificationRules.Event

    var body: some View {
        NavigationLink {
            EventRulesPage(title: title, event: $event, atMac: atMac, usual: usual)
        } label: {
            LabeledContent {
                Text("after \(SecondsPicker.text(event.wait))")
            } label: {
                HStack(spacing: 6) {
                    Text(title)

                    if event != usual {
                        ChangedMark()
                    }
                }
            }
        }
    }
}

#endif
