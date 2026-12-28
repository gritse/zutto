//
//  TerminalNoticeView.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine

/// The notice over a terminal, with its button.
struct TerminalNoticeView: View {
    /// The room between the notice and what is around it.
    static let margin = CGSize(width: 24, height: 8)

    let notice: TerminalNotice
    let terminal: TabTerminal

    /// Hears how high the title and the button are.
    var measured: (NoticeLayout.Part, CGFloat) -> Void = { _, _ in }

    /// The parts that `NoticeLayout` had no room for.
    @State private var unseen: Set<NoticeLayout.Part> = []

    var body: some View {
        NoticeLayout {
            VStack(spacing: 16) {
                if notice.isWaiting {
                    ProgressView()
                        .controlSize(.large)
                }

                Text(notice.title)
                    .font(.headline)
            }
            .onGeometryChange(for: CGFloat.self, of: \.size.height) { measured(.title, $0) }
            .modifier(words(.title))

            if let text = notice.text {
                Text(text)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .modifier(words(.text))
            }

            if let action = notice.action {
                NoticeButton(action: action, terminal: terminal, unseen: unseenWords)
                    .onGeometryChange(for: CGFloat.self, of: \.size.height) { measured(.button, $0) }
                    .noticePart(.button)
            }
        }
        .multilineTextAlignment(.center)
        .glassEffect(in: .rect(cornerRadius: 28, style: .continuous))
        .padding(.horizontal, Self.margin.width)
        .padding(.vertical, Self.margin.height)
    }

    private var unseenWords: [LocalizedStringResource] {
        [unseen.contains(.title) ? notice.title : nil, unseen.contains(.text) ? notice.text : nil].compactMap(\.self)
    }

    private func words(_ part: NoticeLayout.Part) -> NoticeWords {
        NoticeWords(part: part, isUnseen: unseen.contains(part)) { isUnseen in
            if isUnseen {
                unseen.insert(part)
            } else {
                unseen.remove(part)
            }
        }
    }
}

/// Words of a notice, which are put far outside the screen where there is no room for them.
private struct NoticeWords: ViewModifier {
    let part: NoticeLayout.Part
    let isUnseen: Bool
    let changed: (Bool) -> Void

    func body(content: Content) -> some View {
        content
            .accessibilityHidden(isUnseen)
            .onGeometryChange(for: Bool.self) { $0.frame(in: .global).minX < NoticeLayout.outside / 2 } action: { changed($0) }
            .noticePart(part)
    }
}

#Preview {
    if let notice = TerminalNotice(.shownElsewhere) {
        TerminalNoticeView(notice: notice, terminal: .preview(cover: .shownElsewhere))
    }
}
