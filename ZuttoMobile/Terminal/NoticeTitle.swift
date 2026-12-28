//
//  NoticeTitle.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine

/// What is left of a notice where the strip between the bar and the field, or the keyboard, is too low for it: its
/// title. Its button is in the field then, and VoiceOver reads the title there.
struct NoticeTitle: View {
    let notice: TerminalNotice

    var body: some View {
        HStack(spacing: 8) {
            if notice.isWaiting {
                ProgressView()
                    .controlSize(.small)
            }

            Text(notice.title)
                .font(.headline)
                .lineLimit(1)
        }
        // Inside the glass, as what is hidden around it is not.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: NoticeButton.spoken([notice.text].compactMap(\.self), after: notice.title)))
        .accessibilityHidden(notice.action != nil)
        .padding(.horizontal, 14)
        // Turned, with the keyboard up, the strip is 40 high.
        .padding(.vertical, 4)
        .glassEffect(in: .capsule)
        .padding(.vertical, 2)
    }
}

/// Moves the title of a notice from the middle of the terminal under the tab's name in the bar.
struct UnderName: ViewModifier {
    let place: NamePlace?
    let title: CGFloat
    let width: CGFloat

    func body(content: Content) -> some View {
        content
            .offset(x: NoticePlace.titleShift(by: place?.shift ?? 0, title: title, in: width))
    }
}

#Preview {
    if let notice = TerminalNotice(.shownElsewhere) {
        NoticeTitle(notice: notice)
    }
}
