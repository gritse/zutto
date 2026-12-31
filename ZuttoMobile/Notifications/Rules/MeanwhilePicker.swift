//
//  MeanwhilePicker.swift
//  Zutto
//

#if DEBUG

import SwiftUI
import ZuttoEngine

/// Chooses what becomes of a notification while somebody is there.
struct MeanwhilePicker: View {
    @Binding var meanwhile: NotificationRules.Meanwhile

    var body: some View {
        RuleMenu(choice: $meanwhile, text: Text(meanwhile.text)) {
            ForEach(NotificationRules.Meanwhile.allCases, id: \.self) {
                Text($0.text).tag($0)
            }
        }
    }
}

#endif
