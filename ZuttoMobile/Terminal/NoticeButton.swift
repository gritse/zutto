//
//  NoticeButton.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine

/// What can be done about a terminal that cannot be used now: in its notice, or in the field for a message where the
/// notice has no room.
struct NoticeButton: View {
    enum Place {
        case notice

        /// Where Send is, or in a line of its own under the message.
        case field, lineOfField
    }

    let action: TerminalNotice.Action
    let terminal: TabTerminal
    var place = Place.notice

    /// What the notice says and is not seen, for VoiceOver to read first.
    var unseen: [LocalizedStringResource] = []

    /// Whether a tap was meant for it.
    var takesTap: () -> Bool = { true }

    var body: some View {
        button
            .accessibilityLabel(Text(verbatim: Self.spoken(unseen, before: title)))
            // Voice Control goes by the words that are seen.
            .accessibilityInputLabels([Text(title)])
    }

    @ViewBuilder private var button: some View {
        switch place {
        case .notice:
            Button(title) { act() }
                .buttonStyle(.glassProminent)

        case .field, .lineOfField:
            // The system's button is higher than Send, and would touch the field's edge.
            Button { act() } label: {
                Text(title)
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 14)
                    // The line of the largest text is high enough by itself, and turned there is no room for more.
                    .padding(.vertical, 2)
                    .frame(maxWidth: place == .lineOfField ? .infinity : nil, minHeight: SendButton.height)
                    .glassEffect(.regular.tint(.accentColor).interactive(), in: .capsule)
                    .padding(SendButton.inset)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
        }
    }

    static func spoken(_ unseen: [LocalizedStringResource], before title: LocalizedStringResource) -> String {
        (unseen + [title])
            .map { String(localized: $0) }
            .joined(separator: ", ")
    }

    /// A title that is seen alone, with the rest of its notice.
    static func spoken(_ unseen: [LocalizedStringResource], after title: LocalizedStringResource) -> String {
        ([title] + unseen)
            .map { String(localized: $0) }
            .joined(separator: ", ")
    }

    private var title: LocalizedStringResource {
        switch action {
        case .tryAgain: "Try Again"
        case .showHere: "Show It Here"
        case .startAgain: "Start Again"
        }
    }

    private func act() {
        guard takesTap() else {
            return
        }

        switch action {
        case .tryAgain: terminal.tryAgain()
        case .showHere: terminal.showHere()
        case .startAgain: terminal.startAgain()
        }
    }
}

#Preview {
    NoticeButton(action: .startAgain, terminal: .preview(cover: .shownElsewhere))
}
