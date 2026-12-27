//
//  MessageBar.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine

/// The field for a message, in the place of the row of keys: a text field as any, with
/// corrections, swipes and dictation, and the message goes to the program as one paste and a
/// Return. In a shell it corrects nothing, as a command is no prose.
struct MessageBar: View {
    @Environment(ZuttoStore.self) private var store

    let terminal: TabTerminal
    let drafts: MessageDrafts

    @FocusState private var isFocused: Bool

    var body: some View {
        @Bindable var drafts = drafts
        let draft = drafts[terminal.id]
        let isProse = store.tab(terminal.id)?.runsClaudeCode == true

        HStack(alignment: .bottom, spacing: 8) {
            Button { showKeys() } label: {
                Image(systemName: "keyboard")
            }
            .buttonStyle(RowKeyStyle())
            .glassEffect(in: .circle)
            .accessibilityLabel(Text("Show Keys"))

            VStack(alignment: .leading, spacing: 0) {
                if draft.cameBack {
                    Label("This may not have arrived.", systemImage: "exclamationmark.triangle.fill")
                        .font(.footnote)
                        .foregroundStyle(.orange)
                        .padding(.top, 10)
                }

                HStack(alignment: .bottom, spacing: 4) {
                    TextField(text: $drafts[terminal.id].text, prompt: Text(isProse ? "Message Claude" : "Command"), axis: .vertical) {
                        Text("Message")
                    }
                    .lineLimit(1...5)
                    .focused($isFocused)
                    .autocorrectionDisabled(!isProse)
                    .textInputAutocapitalization(isProse ? .sentences : .never)
                    .padding(.vertical, 11)
                    .accessibilityLabel(Text("Message"))

                    Button { send() } label: {
                        Image(systemName: "arrow.up")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 32, height: 32)
                            .background(.tint, in: .circle)
                            .frame(width: 44, height: 44)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .disabled(draft.isBlank || !terminal.takesInput)
                    .opacity(draft.isBlank || !terminal.takesInput ? 0.4 : 1)
                    .accessibilityLabel(Text("Send"))
                }
            }
            .padding(.leading, 16)
            .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 22, style: .continuous))
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .onAppear {
            if draft.wantsKeyboard {
                isFocused = true
                drafts[terminal.id].gotKeyboard()
            }
        }
    }

    /// The keyboard goes from the field to the terminal, and what was written stays.
    private func showKeys() {
        KeyFeedback.play()
        drafts[terminal.id].close()
        terminal.isFocused = true
    }

    /// What is refused stays in the field.
    private func send() {
        guard terminal.send(drafts[terminal.id].text) else {
            return
        }

        KeyFeedback.play()
        drafts[terminal.id].sent()
    }
}

#Preview {
    @Previewable @State var drafts = MessageDrafts()

    MessageBar(terminal: .preview(), drafts: drafts)
        .environment(ZuttoStore.preview())
}
