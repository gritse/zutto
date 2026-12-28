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
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.verticalSizeClass) private var height

    let terminal: TabTerminal
    let drafts: MessageDrafts

    /// Whether the page goes into a card. The field stays, unseen, and has no keyboard then: it
    /// would lie over the cards.
    let isLeaving: Bool

    /// Whether another tab is on its way into this one's place. The field keeps the keyboard, for that one, and takes
    /// no letters.
    let isLeft: Bool

    /// The notice over the terminal, where the field leaves not even its button room: that takes Send's place, as
    /// nothing can be sent then.
    let notice: TerminalNotice?

    @State private var field: MessageFieldHandle

    @State private var sendPlace = SendPlace()
    @State private var refusals = RefusalRuns()

    @State private var isAdding = false

    /// Whether the keyboard was up when the sheet came. After it the field has it.
    @State private var hadKeyboard = false

    init(
        terminal: TabTerminal,
        drafts: MessageDrafts,
        isLeaving: Bool = false,
        isLeft: Bool = false,
        notice: TerminalNotice? = nil,
        field: MessageFieldHandle = MessageFieldHandle()
    ) {
        self.terminal = terminal
        self.drafts = drafts
        self.isLeaving = isLeaving
        self.isLeft = isLeft
        self.notice = notice
        _field = State(initialValue: field)
    }

    private var draft: MessageDraft {
        drafts[terminal.id]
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
                    AttachmentStrip(attachments: draft.attachments, onItsWay: onItsWay, isSending: draft.isLocked) { id in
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

                if hasLineForNotice {
                    noticeButton(in: .lineOfField)
                }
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
        .onChange(of: SendPlace.Look(action: notice?.action, takesInput: terminal.takesInput)) { old, new in
            sendPlace.change(from: old, to: new)
        }
        .sensoryFeedback(.error, trigger: refusals.count)
        .onChange(of: isLeft) {
            // A word that is only proposed, and a dictation, end here as they stand.
            if isLeft {
                field.settle { $0 }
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
        let isProse = store.takesMessages(in: terminal.id)

        return HStack(alignment: .bottom, spacing: 0) {
            Button { addFiles() } label: {
                Image(systemName: "plus")
            }
            .buttonStyle(RowKeyStyle(isDimmed: draft.isFull))
            .disabled(draft.isLocked)
            .accessibilityLabel(Text("Add to Message"))
            .accessibilityHint(draft.isFull ? Text(MessageNote.tooMany.text) : Text(verbatim: ""))

            MessageLine(text: text, isProse: isProse, isDemo: store.isDemo, isLocked: draft.isLocked, isLeft: isLeft, handle: field) {
                gotKeyboard()
            } refused: {
                refusals.note()
            }
            .padding(.vertical, 11)

            if notice?.action == nil {
                SendButton(sending: terminal.sending, isEnabled: draft.canBeSent && terminal.takesInput) {
                    send()
                } stop: {
                    if sendPlace.takesTap(), drafts.stop(terminal) {
                        KeyFeedback.play()
                    }
                }
            } else if hasLineForNotice {
                // Send's room is kept: with more of it the text can need fewer lines, the field gets lower than it was
                // without the button's line, and the notice has room for its button again, which makes it higher.
                Color.clear
                    .frame(width: 44, height: 44)
            } else {
                noticeButton(in: .field)
                    .fixedSize()
            }
        }
    }

    /// With the largest text an upright iPhone has no room for the words beside the message.
    private var hasLineForNotice: Bool {
        notice?.action != nil && typeSize.isAccessibilitySize && height != .compact
    }

    @ViewBuilder private func noticeButton(in place: NoticeButton.Place) -> some View {
        if let notice, let action = notice.action {
            NoticeButton(action: action, terminal: terminal, place: place, unseen: [notice.title, notice.text].compactMap(\.self)) {
                sendPlace.takesTap()
            }
        }
    }

    private var text: Binding<String> {
        Binding {
            draft.text
        } set: {
            drafts.write($0, in: terminal.id)
        }
    }

    /// The terminal has no more claim to the keyboard: it would come back to it after a sheet,
    /// as if the person had tapped there.
    private func gotKeyboard() {
        drafts.gotKeyboard(terminal.id)
        terminal.isFocused = false
    }

    private func addFiles() {
        guard drafts.canAttach(to: terminal.id) else {
            return
        }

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
        drafts.close(terminal.id)
        terminal.isFocused = true
    }

    private func send() {
        if sendPlace.takesTap(), drafts.send(from: field, to: terminal) {
            KeyFeedback.play()
        }
    }
}

#Preview {
    let store = ZuttoStore.preview()

    MessageBar(terminal: store.terminal(for: store.tabsWithNews[0].id), drafts: MessageDrafts(store.messages))
        .environment(store)
}
