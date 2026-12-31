//
//  SeenPicker.swift
//  Zutto
//

#if DEBUG

import SwiftUI
import ZuttoEngine

/// Chooses what says that somebody saw what happened. One that is not among the choices is there
/// beside them.
struct SeenPicker: View {
    @Binding var seen: NotificationRules.Seen
    let choices: [NotificationRules.Seen]

    var body: some View {
        RuleMenu(choice: $seen, text: Text(seen.text)) {
            ForEach(choices.contains(seen) ? choices : choices + [seen], id: \.self) {
                Text($0.text).tag($0)
            }
        }
    }
}

#endif
