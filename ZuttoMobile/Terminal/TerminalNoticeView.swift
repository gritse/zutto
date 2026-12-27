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
        VStack(spacing: 16) {
            if notice.isWaiting {
                ProgressView()
                    .controlSize(.large)
            }

            Text(notice.title)
                .font(.headline)

            if let text = notice.text {
                Text(text)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            switch notice.action {
            case .tryAgain: Button("Try Again") { terminal.tryAgain() }
            case .showHere: Button("Show It Here") { terminal.showHere() }
            case .startAgain: Button("Start Again") { terminal.startAgain() }
            case nil: EmptyView()
            }
        }
        .buttonStyle(.glassProminent)
        .multilineTextAlignment(.center)
        .padding(24)
        .frame(maxWidth: 360)
        .glassEffect(in: .rect(cornerRadius: 28, style: .continuous))
        .padding(24)
    }
}

#Preview {
    if let notice = TerminalNotice(.shownElsewhere) {
        TerminalNoticeView(notice: notice, terminal: .preview(cover: .shownElsewhere))
    }
}
