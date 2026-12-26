//
//  MachineFieldRow.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine

/// One field of the form: its name, what is typed, and under both what is wrong with it.
struct MachineFieldRow: View {
    let title: LocalizedStringResource
    let prompt: Text
    @Binding var text: String
    let problem: MachineDraft.Problem?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            LabeledContent {
                TextField(text: $text, prompt: prompt) {
                    Text(title)
                }
                .multilineTextAlignment(.trailing)
                .accessibilityLabel(Text(title))
            } label: {
                Text(title)
            }

            if let explanation = problem?.explanation {
                Text(explanation)
                    .font(.footnote)
                    .foregroundStyle(.red)
            }
        }
    }
}

#Preview {
    @Previewable @State var host = "my mac"

    Form {
        MachineFieldRow(title: "Host", prompt: Text(verbatim: "studio.local"), text: $host, problem: .notAHost)
    }
}
