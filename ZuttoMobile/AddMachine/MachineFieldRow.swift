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

    /// Whether the field has the keyboard and what is there is to be typed over, as a port that was filled in: a tap
    /// put the caret before it, where the person cannot delete it.
    var isTypedOver = false

    @State private var selection: TextSelection?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            LabeledContent {
                TextField(text: $text, selection: $selection, prompt: prompt) {
                    Text(title)
                }
                .task(id: isTypedOver) {
                    // One of a text that has another by the time the field is there again would be of no text.
                    guard isTypedOver else {
                        selection = nil

                        return
                    }

                    // Behind the tap, which puts the caret where it was.
                    if (try? await Task.sleep(for: .milliseconds(100))) != nil {
                        selection = TextSelection(range: text.startIndex..<text.endIndex)
                    }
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
