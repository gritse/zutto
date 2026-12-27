//
//  MessageBar.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine

/// What a message is written in, in the place of the row of keys: a field as any, with
/// corrections, swipes and dictation, and the message goes to the program as one paste and a
/// Return, its pictures and files before it. In a shell it corrects nothing, as a command is
/// no prose.
struct MessageBar: View {
    @Environment(ZuttoStore.self) private var store

    let terminal: TabTerminal
    let drafts: MessageDrafts

    /// Whether the page goes into a card. The field stays, unseen, and has no keyboard then: it
    /// would lie over the cards.
    let isLeaving: Bool

    @State private var field: MessageFieldHandle

    @State private var isAdding = false

    /// Whether the keyboard was up when the sheet came. After it the field has it.
    @State private var hadKeyboard = false

    init(terminal: TabTerminal, drafts: MessageDrafts, isLeaving: Bool = false, field: MessageFieldHandle = MessageFieldHandle()) {
        self.terminal = terminal
        self.drafts = drafts
        self.isLeaving = isLeaving
        _field = State(initialValue: field)
    }

    private var draft: MessageDraft {
        drafts[terminal.id]
    }

    private var isSending: Bool {
        terminal.sending?.isUnderWay == true
    }

    /// The place of the file that is on its way.
    private var onItsWay: Int? {
        if case .uploading(let file, _, _) = terminal.sending {
            file
        } else {
            nil
        }
    }

    var body: some View {
        HStack(alignment: .bottom, spacing: 8) {
            Button { showKeys() } label: {
                Image(systemName: "keyboard")
            }
            .buttonStyle(RowKeyStyle())
            .glassEffect(in: .circle)
            .accessibilityLabel(Text("Show Keys"))

            VStack(alignment: .leading, spacing: 0) {
                if !draft.attachments.isEmpty {
                    AttachmentStrip(attachments: draft.attachments, onItsWay: onItsWay, isSending: isSending) { id in
                        drafts.remove(id, from: terminal.id)
                    }
                }

                if let note = draft.note {
                    Label { Text(note.text) } icon: {
                        Image(systemName: note.isWarning ? "exclamationmark.triangle.fill" : "return")
                    }
                    .font(.footnote)
                    .foregroundStyle(note.isWarning ? AnyShapeStyle(.orange) : AnyShapeStyle(.secondary))
                    .padding(.top, 10)
                    .padding(.horizontal, 14)
                }

                line
            }
            .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 22, style: .continuous))
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .onChange(of: draft.wantsKeyboard, initial: true) {
            if draft.wantsKeyboard {
                field.takeKeyboard()
            }
        }
        .onChange(of: isLeaving) {
            field.keepKeyboardAway(isLeaving)
        }
        .sheet(isPresented: $isAdding) {
            if hadKeyboard {
                field.takeKeyboard()
            }
        } content: {
            AddToMessageSheet(room: draft.room) { sources in
                drafts.attach(sources, to: terminal.id)
            }
        }
    }

    private var line: some View {
        let isProse = store.tab(terminal.id)?.runsClaudeCode == true

        return HStack(alignment: .bottom, spacing: 0) {
            Button { addFiles() } label: {
                Image(systemName: "plus")
            }
            .buttonStyle(RowKeyStyle())
            .disabled(isSending || draft.room <= 0)
            .accessibilityLabel(Text("Add to Message"))

            MessageLine(text: text, isProse: isProse, isLocked: draft.isLocked, handle: field) { gotKeyboard() }
                .padding(.vertical, 11)

            SendButton(sending: terminal.sending, isEnabled: draft.canBeSent && terminal.takesInput) {
                send()
            } stop: {
                if drafts.stop(terminal) {
                    KeyFeedback.play()
                }
            }
        }
    }

    private var text: Binding<String> {
        Binding {
            draft.text
        } set: {
            drafts[terminal.id].write($0)
        }
    }

    /// The terminal has no more claim to the keyboard: it would come back to it after a sheet,
    /// as if the person had tapped there.
    private func gotKeyboard() {
        drafts[terminal.id].gotKeyboard()
        terminal.isFocused = false
    }

    private func addFiles() {
        KeyFeedback.play()
        hadKeyboard = field.hasKeyboard || terminal.isFocused

        if terminal.isFocused {
            terminal.isFocused = false
        }

        isAdding = true
    }

    /// The keyboard goes from the field to the terminal, and what was written stays.
    private func showKeys() {
        KeyFeedback.play()
        drafts[terminal.id].close()
        terminal.isFocused = true
    }

    private func send() {
        if drafts.send(from: field, to: terminal) {
            KeyFeedback.play()
        }
    }
}

#Preview {
    @Previewable @State var drafts = MessageDrafts()

    MessageBar(terminal: .preview(), drafts: drafts)
        .environment(ZuttoStore.preview())
}
