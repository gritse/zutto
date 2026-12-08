//
//  TakenTabView.swift
//  Hangar
//

import SwiftUI

/// What the window shows in place of a catalog's tab whose session another Hangar
/// took: a note, and a button that takes it back. The session runs on meanwhile,
/// shown there.
struct TakenTabView: View {
    let config: Config

    /// Takes the session back: the tab attaches to it again, and the other Hangar's
    /// tab is the one that says it was taken.
    let takeBack: () -> Void

    var body: some View {
        VStack(spacing: 12) {
            Text("This tab is shown in another Hangar now.")
                // The terminal's own text color, toned down, as a detached tab's note.
                .foregroundStyle(Color(nsColor: config.foreground).opacity(0.6))

            Button("Take Back", action: takeBack)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(nsColor: config.background))
    }
}

#Preview {
    TakenTabView(config: Config(), takeBack: {})
        .frame(width: 500, height: 300)
}
