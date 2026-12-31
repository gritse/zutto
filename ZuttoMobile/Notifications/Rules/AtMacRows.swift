//
//  AtMacRows.swift
//  Zutto
//

#if DEBUG

import SwiftUI
import ZuttoEngine

/// When somebody counts as being at a Mac: for all that happens, or for one thing alone.
struct AtMacRows: View {
    @Binding var atMac: NotificationRules.AtMac

    /// What it is compared with, for the dot at what differs; `nil`: with nothing.
    var usual: NotificationRules.AtMac?

    /// Whether it can be for as long as Zutto is open there, whatever the input.
    var hasNoLimit = false

    var body: some View {
        RuleRow(
            title: "Until No Input For",
            explanation: "You count as being there until no key was pressed and no mouse was moved for this long, in any app. Closing the lid and quitting Zutto end it at once.",
            isChanged: usual.map { $0.idle != atMac.idle } ?? false
        ) {
            SecondsPicker(seconds: idle, choices: SecondsPicker.long, unlimited: hasNoLimit ? "No Limit" : nil)
        }

        RuleToggle(
            title: "Only with Zutto in Front",
            explanation: "You count as being there only while Zutto is the app you work in, and not while its window is behind another.",
            isChanged: usual.map { $0.onlyInFront != atMac.onlyInFront } ?? false,
            isOn: $atMac.onlyInFront
        )
    }

    /// 0 is no limit.
    private var idle: Binding<Int> {
        Binding {
            atMac.idle ?? 0
        } set: {
            atMac.idle = $0 == 0 ? nil : $0
        }
    }
}

#Preview {
    @Previewable @State var atMac = NotificationRules.usual.atMac

    Form {
        AtMacRows(atMac: $atMac, hasNoLimit: true)
    }
}

#endif
