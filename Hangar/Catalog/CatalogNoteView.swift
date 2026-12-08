//
//  CatalogNoteView.swift
//  Hangar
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

    var body: some View {
        let layout = isBar ? AnyLayout(HStackLayout(spacing: 12)) : AnyLayout(VStackLayout(spacing: 12))

        layout {
            Text(note.text)
                // The terminal's own text color, toned down, as a workspace's note is.
                .foregroundStyle(Color(nsColor: config.foreground).opacity(0.6))
                .multilineTextAlignment(isBar ? .leading : .center)
                .frame(maxWidth: isBar ? .infinity : nil, alignment: .leading)

            if note.offersRetry {
                Button("Retry", action: retry)
            }
        }
        .padding(isBar ? 8 : 16)
        .frame(maxWidth: .infinity, maxHeight: isBar ? nil : .infinity)
        .background(Color(nsColor: config.background))
    }
}

#Preview("Connecting") {
    CatalogNoteView(note: .connecting, config: Config(), isBar: false, retry: {})
        .frame(width: 500, height: 300)
}

#Preview("Not reached") {
    CatalogNoteView(note: .unreachable("nobody listens on the agent's socket"), config: Config(), isBar: false, retry: {})
        .frame(width: 500, height: 300)
}

#Preview("Not reached, above a terminal") {
    CatalogNoteView(note: .unreachable("nobody listens on the agent's socket"), config: Config(), isBar: true, retry: {})
        .frame(width: 500)
}
