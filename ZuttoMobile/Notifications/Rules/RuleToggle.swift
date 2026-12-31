//
//  RuleToggle.swift
//  Zutto
//

#if DEBUG

import SwiftUI

/// A rule that is on or off.
struct RuleToggle: View {
    let title: LocalizedStringResource
    let explanation: LocalizedStringResource
    var isChanged = false
    @Binding var isOn: Bool

    var body: some View {
        RuleRow(title: title, explanation: explanation, isChanged: isChanged, roomBelow: RuleRowRoom.height) {
            Toggle(isOn: $isOn) {
                Text(title)
            }
            .padding(.vertical, -RuleRowRoom.height)
        }
    }
}

#endif
