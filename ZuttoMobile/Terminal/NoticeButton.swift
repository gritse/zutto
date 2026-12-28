//
//  NoticeButton.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine

/// What can be done about a terminal that cannot be used now: in its notice, or in the field for a message where the
/// notice has no room.
struct NoticeButton: View {
    let action: TerminalNotice.Action
    let terminal: TabTerminal

    /// What the notice says and is not seen, for VoiceOver to read first.
    var unseen: [LocalizedStringResource] = []

    var body: some View {
        Button(title) { act() }
            .buttonStyle(.glassProminent)
            .accessibilityLabel(Text(verbatim: Self.spoken(unseen, before: title)))
            // Voice Control goes by the words that are seen.
            .accessibilityInputLabels([Text(title)])
    }

    static func spoken(_ unseen: [LocalizedStringResource], before title: LocalizedStringResource) -> String {
        (unseen + [title])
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
