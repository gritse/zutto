//
//  TerminalPage.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine
import ZuttoTerminal

/// A terminal with what is said over it. Until it is there, the picture it had when it was
/// seen last is in its place. That it is being opened is said only once it takes a while:
/// it is there within a moment as a rule. While it has the keyboard, the row of keys is
/// between the two, or in its place the field for a message, which stays without the
/// keyboard too.
struct TerminalPage: View {
    let terminal: TabTerminal
    let style: TerminalStyle
    let pictures: TerminalPictures
    let drafts: MessageDrafts

    /// Whether the page goes into a card, where there is no room to say anything.
    let isLeaving: Bool

    @State private var takesAWhile = false

    var body: some View {
        VStack(spacing: 0) {
            screen

            if drafts[terminal.id].isOpen {
                // A message of several lines grows over the terminal, which would be drawn
                // anew in another size with each line otherwise.
                Color.clear
                    .frame(height: KeyRow.height)
                    .overlay(alignment: .bottom) {
                        MessageBar(terminal: terminal, drafts: drafts)
                            .id(terminal.id)
                            // As high as it wants to be, and not as the room it is laid over.
                            .fixedSize(horizontal: false, vertical: true)
                    }
            } else if terminal.isFocused {
                KeyRow(terminal: terminal) { drafts[terminal.id].open() }
            }
        }
        .onChange(of: terminal.isFocused) {
            // The person tapped the terminal, to type there.
            if terminal.isFocused {
                drafts[terminal.id].close()
            }
        }
        .sensoryFeedback(trigger: RefusedInputs(of: terminal)) { old, new in
            new.areMore(than: old) ? .error : nil
        }
        .onChange(of: terminal.doubtfulInput, initial: true) { takeBackMessage() }
        .onChange(of: drafts[terminal.id].isEmpty) { takeBackMessage() }
        .onChange(of: terminal.sending, initial: true) { drafts.follow(terminal) }
        .task(id: terminal.id) {
            await pictures.load(terminal.id)
        }
        .task(id: terminal.id) {
            takesAWhile = false

            if (try? await Task.sleep(for: .milliseconds(700))) != nil {
                takesAWhile = true
            }
        }
    }

    /// A message that may not have arrived comes back into the field, once that is empty.
    private func takeBackMessage() {
        if drafts[terminal.id].takeBack(terminal.doubtfulInput) {
            terminal.doubtfulInput = nil
        }
    }

    private var screen: some View {
        let notice = notice

        return TerminalSurface(terminal, style: style, pictures: pictures)
            .overlay {
                if !terminal.hasPicture, let picture = pictures[terminal.id] {
                    TerminalPicture(picture: picture)
                }
            }
            .opacity(notice == nil ? 1 : 0.3)
            .overlay {
                if let notice {
                    TerminalNoticeView(notice: notice, terminal: terminal)
                }
            }
            .overlay(alignment: .top) {
                if terminal.saysKeysAreInDoubt, !isLeaving {
                    KeysInDoubtNote { terminal.doubtfulInput = nil }
                }
            }
    }

    private var notice: TerminalNotice? {
        if isLeaving || (terminal.cover == .opening(isSlow: false) && !takesAWhile) {
            return nil
        }

        return TerminalNotice(terminal.cover)
    }
}

#Preview {
    TerminalPage(terminal: .preview(), style: .standard, pictures: TerminalPictures(), drafts: MessageDrafts(), isLeaving: false)
        .environment(ZuttoStore.preview())
}
