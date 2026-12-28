//
//  TerminalNoticeView.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine

/// The notice over a terminal, with its button.
struct TerminalNoticeView: View {
    let notice: TerminalNotice
    let terminal: TabTerminal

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
            .noticePart(.title)

            if let text = notice.text {
                Text(text)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .noticePart(.text)
            }

            button
                .noticePart(.button)
        }
        .buttonStyle(.glassProminent)
        .multilineTextAlignment(.center)
        .glassEffect(in: .rect(cornerRadius: 28, style: .continuous))
        .padding(.horizontal, 24)
        .padding(.vertical, 8)
    }

    @ViewBuilder private var button: some View {
        switch notice.action {
        case .tryAgain: Button("Try Again") { terminal.tryAgain() }
        case .showHere: Button("Show It Here") { terminal.showHere() }
        case .startAgain: Button("Start Again") { terminal.startAgain() }
        case nil: EmptyView()
        }
    }
}

#Preview {
    if let notice = TerminalNotice(.shownElsewhere) {
        TerminalNoticeView(notice: notice, terminal: .preview(cover: .shownElsewhere))
    }
}
