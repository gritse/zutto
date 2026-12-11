//
//  CatalogNoteView.swift
//  Zutto
//

import SwiftUI

/// What the window says about this Mac's agent while it has no catalog to show or was
/// not reached, with a button to try again when it was not reached: in place of the
/// terminal, on its background, or as a bar above a terminal that goes on.
struct CatalogNoteView: View {
    let note: CatalogNote
    let config: Config

    /// Whether it is a bar above a terminal, not in its place.
    let isBar: Bool

    /// Tries the agent again.
    let retry: () -> Void

    /// The most lines the bar's text takes: the window's minimum height is made from
    /// the bar, and an error wrapped at a narrow width would raise it. The whole text
    /// is in the tooltip.
    static let barLineLimit = 3

    /// The space around the bar's text.
    static let barPadding: CGFloat = 8

    var body: some View {
        let layout = isBar ? AnyLayout(HStackLayout(spacing: 12)) : AnyLayout(VStackLayout(spacing: 12))

        layout {
            Text(note.text)
                // The terminal's own text color, toned down, as a workspace's note is.
                .foregroundStyle(Color(nsColor: config.foreground).opacity(0.6))
                .multilineTextAlignment(isBar ? .leading : .center)
                .lineLimit(isBar ? Self.barLineLimit : nil)
                .help(isBar ? note.text : "")
                .frame(maxWidth: isBar ? .infinity : nil, alignment: .leading)

            if note.offersRetry {
                Button("Retry", action: retry)
            }
        }
        .padding(isBar ? Self.barPadding : 16)
        .frame(maxWidth: .infinity, maxHeight: isBar ? nil : .infinity)
        .background(Color(nsColor: config.background))
    }
}

#Preview("Connecting") {
    CatalogNoteView(note: .connecting, config: Config(), isBar: false, retry: {})
        .frame(width: 500, height: 300)
}

#Preview("Not reached") {
    CatalogNoteView(note: .unreachable(.notListening("No such file or directory")), config: Config(), isBar: false, retry: {})
        .frame(width: 500, height: 300)
}

#Preview("Not reached, above a terminal") {
    CatalogNoteView(note: .unreachable(.connectionEnded), config: Config(), isBar: true, retry: {})
        .frame(width: 500)
}
