//
//  NoticeTitle.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine

/// What is left of a notice whose button is in the field for a message: its title, in the strip between the bar and
/// the field. VoiceOver reads it with the button.
struct NoticeTitle: View {
    let notice: TerminalNotice

    var body: some View {
        Text(notice.title)
            .font(.headline)
            .lineLimit(1)
            .padding(.horizontal, 14)
            .padding(.vertical, 5)
            .glassEffect(in: .capsule)
            .padding(.vertical, 3)
            .accessibilityHidden(true)
    }
}

#Preview {
    if let notice = TerminalNotice(.shownElsewhere) {
        NoticeTitle(notice: notice)
    }
}
