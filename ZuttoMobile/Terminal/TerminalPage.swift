//
//  TerminalPage.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine
import ZuttoTerminal

/// A terminal with what is said over it. Until it is there, the picture it had when it was
/// seen last is in its place. That it is being opened is said only once it takes a while:
/// it is there within a moment as a rule.
struct TerminalPage: View {
    let terminal: TabTerminal
    let style: TerminalStyle
    let pictures: TerminalPictures

    /// Whether the page is on its way into a card or out of one, where nothing is said yet.
    let isMoving: Bool

    @State private var takesAWhile = false

    var body: some View {
        let notice = notice

        TerminalSurface(terminal, style: style, pictures: pictures)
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

    private var notice: TerminalNotice? {
        if isMoving || (terminal.cover == .opening(isSlow: false) && !takesAWhile) {
            return nil
        }

        return TerminalNotice(terminal.cover)
    }
}

#Preview {
    TerminalPage(terminal: .preview(), style: .standard, pictures: TerminalPictures(), isMoving: false)
}
